import os
import sys
import threading

from flask import Flask, request, jsonify
from flask_cors import CORS
from PIL import Image, ImageFilter, ImageOps, ImageStat, UnidentifiedImageError
from ultralytics import YOLO

from nhan import LOAI, chuan_hoa  # [PHIÊN 20] nhãn model -> mã loại sự cố

# ===== Cấu hình (đổi được bằng biến môi trường, không cần sửa code) =====
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MODEL_PATH = os.environ.get('MODEL_PATH', 'cityscan_model.pt')
CONF_THRESHOLD = float(os.environ.get('CONF_THRESHOLD', '0.25'))
PORT = int(os.environ.get('AI_PORT', '5000'))

if not os.path.isabs(MODEL_PATH):
    MODEL_PATH = os.path.join(BASE_DIR, MODEL_PATH)

# Thiếu model thì báo rõ cách sửa, thay vì lỗi khó hiểu của thư viện
if not os.path.exists(MODEL_PATH):
    print(f'❌ Không tìm thấy model: {MODEL_PATH}')
    print('   Model (.pt) không nằm trong Git. Lấy file cityscan_model.pt từ thành viên')
    print('   đã train (qua Drive/Zalo) rồi đặt vào thư mục ai-service.')
    sys.exit(1)

# [PHIÊN 14B] Ngưỡng đánh giá chất lượng ảnh, để giải thích cho người dùng vì sao AI không nhận ra sự cố.
# Hiệu chỉnh trên ảnh trong dataset/test: ảnh gốc có độ nét >= 168, ảnh làm mờ (Gaussian 1.5 px)
# phần lớn dưới 110; ảnh làm tối 4 lần có độ sáng <= 43, ảnh thường >= 70
DO_SANG_TOI = 50      # độ sáng trung bình (0 - 255) dưới mức này: ảnh quá tối
DO_SANG_LOA = 215     # trên mức này: ảnh bị lóa / cháy sáng
DO_NET_MO = 100       # độ nét (phương sai ảnh biên Laplacian) dưới mức này: ảnh mờ / rung
CANH_NHO_NHAT = 300   # cạnh ngắn của ảnh dưới mức này (pixel): ảnh quá nhỏ

# Bộ lọc Laplacian: làm nổi đường biên. Ảnh nét có nhiều biên rõ -> phương sai lớn
LOC_BIEN = ImageFilter.Kernel((3, 3), [0, 1, 0, 1, -4, 1, 0, 1, 0], scale=1, offset=128)

app = Flask(__name__)
CORS(app)

model = YOLO(MODEL_PATH)
# Model YOLO không an toàn khi 2 request chạy cùng lúc, nên khóa lại cho chạy lần lượt
model_lock = threading.Lock()

# [PHIÊN 20] Nhãn gốc của model -> mã loại (vd 'Land-Subsidence' -> 'land_subsidence')
NHAN_GOC = list(model.names.values())
MA_THEO_LOP = {i: chuan_hoa(n)[0] for i, n in model.names.items()}
print(f'✅ Model đã sẵn sàng: {os.path.basename(MODEL_PATH)}')
for i, n in model.names.items():
    ma, dung = chuan_hoa(n)
    print(f'   lớp {i}: {n:<20} -> {ma:<16} {LOAI[ma] if dung else "(không thuộc 4 loại, backend bỏ qua)"}')


@app.route('/', methods=['GET'])
def home():
    return jsonify({
        'message': 'AI Service CityScan đang chạy',
        'model': os.path.basename(MODEL_PATH),
        'classes': [MA_THEO_LOP[i] for i in model.names],  # [PHIÊN 20] mã loại đã chuẩn hóa
        'classes_goc': NHAN_GOC,  # nhãn gốc trong file train
        'conf_threshold': CONF_THRESHOLD,
    })


def danh_gia_chat_luong(image):
    """[PHIÊN 14B] Đo độ sáng, độ nét, kích thước ảnh. Trả về các vấn đề phát hiện được."""
    xam = image.convert('L')
    xam.thumbnail((800, 800))  # thu nhỏ: nhanh hơn và ngưỡng không phụ thuộc độ phân giải ảnh gốc
    do_sang = ImageStat.Stat(xam).mean[0]
    do_net = ImageStat.Stat(xam.filter(LOC_BIEN)).var[0]

    van_de = []
    if do_sang < DO_SANG_TOI:
        van_de.append('too_dark')
    elif do_sang > DO_SANG_LOA:
        van_de.append('too_bright')
    # Ảnh tối thì ít biên sẵn rồi, không kết luận mờ để tránh báo sai 2 lỗi
    if 'too_dark' not in van_de and do_net < DO_NET_MO:
        van_de.append('blurry')
    if min(image.size) < CANH_NHO_NHAT:
        van_de.append('too_small')
    return {'brightness': round(do_sang, 1), 'sharpness': round(do_net, 1), 'issues': van_de}


@app.route('/predict', methods=['POST'])
def predict():
    file = request.files.get('image')
    if file is None:
        return jsonify({'error': 'Không có ảnh'}), 400

    # Đọc ảnh thẳng trong bộ nhớ, không ghi ra file tạm
    # (file tạm tên cố định sẽ bị 2 request ghi đè lên nhau)
    try:
        image = Image.open(file.stream)
        # Ảnh chụp điện thoại hay bị xoay qua thông tin EXIF, xoay lại cho đúng chiều
        image = ImageOps.exif_transpose(image).convert('RGB')
    except (UnidentifiedImageError, OSError):
        return jsonify({'error': 'File gửi lên không phải ảnh hợp lệ'}), 400

    width, height = image.size
    image_area = float(width * height)
    chat_luong = danh_gia_chat_luong(image)  # [PHIÊN 14B]

    try:
        with model_lock:
            results = model(image, conf=CONF_THRESHOLD, verbose=False)
    except Exception as e:  # lỗi bất ngờ của model
        return jsonify({'error': f'Lỗi khi chạy model: {e}'}), 500

    detections = []
    for box in results[0].boxes:
        x1, y1, x2, y2 = [float(v) for v in box.xyxy[0].tolist()]
        box_area = max(0.0, x2 - x1) * max(0.0, y2 - y1)
        lop = int(box.cls[0])
        detections.append({
            'label': MA_THEO_LOP[lop],  # [PHIÊN 20] mã loại (pothole, road_crack, ...)
            'label_goc': model.names[lop],  # nhãn gốc trong file train (vd Land-Subsidence)
            'confidence': round(float(box.conf[0]), 3),
            # Khung vật thể theo pixel trên ảnh đã xoay đúng chiều
            'bbox': [round(x1, 1), round(y1, 1), round(x2, 1), round(y2, 1)],
            # Tỉ lệ diện tích khung so với cả ảnh (0..1), dùng để gợi ý mức độ ở Phiên 4
            'area_ratio': round(box_area / image_area, 4),
        })

    # Tin cậy cao nhất lên đầu: backend lấy detections[0] làm loại AI dự đoán
    detections.sort(key=lambda d: d['confidence'], reverse=True)

    # Tổng hợp theo từng loại: số vật thể, tổng diện tích, độ tin cậy cao nhất
    # Diện tích là tổng diện tích các khung (khung có thể chồng nhau) nên chặn trần ở 1
    summary = {}
    for d in detections:
        s = summary.setdefault(d['label'], {'count': 0, 'area_ratio': 0.0, 'max_confidence': 0.0})
        s['count'] += 1
        s['area_ratio'] = min(1.0, s['area_ratio'] + d['area_ratio'])
        s['max_confidence'] = max(s['max_confidence'], d['confidence'])
    for s in summary.values():
        s['area_ratio'] = round(s['area_ratio'], 4)

    return jsonify({
        'detections': detections,
        'count': len(detections),
        'summary': summary,
        'image_size': {'width': width, 'height': height},
        'quality': chat_luong,  # [PHIÊN 14B] độ sáng, độ nét, các vấn đề của ảnh
    })


if __name__ == '__main__':
    # debug=False: chế độ debug tự khởi động lại và nạp model 2 lần, rất chậm
    app.run(host='0.0.0.0', port=PORT, debug=False, threaded=True)
