import os
import sys
import threading

from flask import Flask, request, jsonify
from flask_cors import CORS
from PIL import Image, ImageOps, UnidentifiedImageError
from ultralytics import YOLO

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

app = Flask(__name__)
CORS(app)

model = YOLO(MODEL_PATH)
# Model YOLO không an toàn khi 2 request chạy cùng lúc, nên khóa lại cho chạy lần lượt
model_lock = threading.Lock()
print(f'✅ Model đã sẵn sàng: {os.path.basename(MODEL_PATH)} | các lớp: {list(model.names.values())}')


@app.route('/', methods=['GET'])
def home():
    return jsonify({
        'message': 'AI Service CityScan đang chạy',
        'model': os.path.basename(MODEL_PATH),
        'classes': list(model.names.values()),
        'conf_threshold': CONF_THRESHOLD,
    })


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

    try:
        with model_lock:
            results = model(image, conf=CONF_THRESHOLD, verbose=False)
    except Exception as e:  # lỗi bất ngờ của model
        return jsonify({'error': f'Lỗi khi chạy model: {e}'}), 500

    detections = []
    for box in results[0].boxes:
        x1, y1, x2, y2 = [float(v) for v in box.xyxy[0].tolist()]
        box_area = max(0.0, x2 - x1) * max(0.0, y2 - y1)
        detections.append({
            'label': model.names[int(box.cls[0])],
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
    })


if __name__ == '__main__':
    # debug=False: chế độ debug tự khởi động lại và nạp model 2 lần, rất chậm
    app.run(host='0.0.0.0', port=PORT, debug=False, threaded=True)
