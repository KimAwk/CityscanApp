"""[PHIÊN 22] CHUYỂN MODEL YOLO (.pt) SANG FILE .tflite ĐỂ CHẠY TRÊN ĐIỆN THOẠI

AI không còn chạy trên server: app Flutter tự chạy model (mobile/lib/services/ai_tren_may.dart).
Mỗi lần train model mới (Colab ra file best.pt), chạy script này để tạo lại 2 file cho app:

    mobile/assets/models/cityscan_model.tflite   model (~21 MB)
    mobile/assets/models/cityscan_model.json     tên lớp, cỡ ảnh, ngưỡng (app đọc file này)

Cách chạy (trong thư mục ai-service, đã kích hoạt venv):
    pip install "ultralytics>=8.4.200" litert-torch ai-edge-litert ai-edge-quantizer
    python chuyen_tflite.py                   # dùng cityscan_model.pt
    python chuyen_tflite.py duong/dan/best.pt

Các bước:
 1. Model train là YOLO26m-seg (phân vùng). App chỉ cần khung + loại + độ tin cậy, nên chép trọng số
    sang model YOLO26m phát hiện (detect) cùng cấu trúc, bỏ nhánh mặt nạ: kết quả khung giống hệt,
    model nhẹ và nhanh hơn.
 2. Xuất sang LiteRT (.tflite), ảnh vào 1024 x 1024 (đúng cỡ lúc train), lượng tử hóa trọng số INT8
    (w8a32): file nhỏ 4 lần (78 MB -> 21 MB), chạy nhanh hơn ~2,5 lần, độ tin cậy lệch trung bình ~0,02
    so với bản FP32 (đã thử trên ảnh test.jpg và 11 ảnh biến đổi từ nó).
 3. Ghi file .json: tên lớp (đã chuẩn hóa về mã loại của hệ thống), cỡ ảnh, ngưỡng tin cậy / IoU.

Vào / ra của model .tflite (app Dart xử lý đúng như vậy):
    vào : float32 [1, 3, 1024, 1024]  (NCHW, RGB, chia 255, letterbox viền xám 114)
    ra  : float32 [1, 4 + số lớp, 21504]  mỗi cột = cx, cy, w, h (chuẩn hóa 0..1 theo cạnh 1024)
          + điểm từng lớp. App lọc điểm >= 0,25 rồi NMS theo từng lớp (IoU 0,7) như Ultralytics.
"""
import copy
import json
import os
import shutil
import sys

import torch
from ultralytics import YOLO
from ultralytics.nn.tasks import DetectionModel

from nhan import chuan_hoa

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
THU_MUC_APP = os.path.join(BASE_DIR, '..', 'mobile', 'assets', 'models')
TEN_FILE = 'cityscan_model'
IMGSZ = 1024
CONF = 0.25
IOU = 0.7


def sang_model_phat_hien(duong_dan_pt):
    """Model phân vùng (seg) -> model phát hiện (detect) cùng trọng số. Model detect thì giữ nguyên."""
    goc = YOLO(duong_dan_pt)
    if goc.task == 'detect':
        return duong_dan_pt, goc.names
    if goc.task != 'segment':
        sys.exit(f'Model {goc.task} chưa hỗ trợ, cần model detect hoặc segment')

    seg = goc.model.float()
    cau_hinh = copy.deepcopy(seg.yaml)
    lop_cuoi = cau_hinh['head'][-1]
    cau_hinh['head'][-1] = [lop_cuoi[0], lop_cuoi[1], 'Detect', ['nc']]
    det = DetectionModel(cau_hinh, nc=len(seg.names), verbose=False)

    tsd = seg.state_dict()
    dsd = det.state_dict()
    khop = {k: v for k, v in tsd.items() if k in dsd and dsd[k].shape == v.shape}
    thieu = [k for k in dsd if k not in khop]
    if thieu:
        sys.exit(f'Không chép được trọng số sang model detect, thiếu: {thieu[:5]}')
    det.load_state_dict(khop)
    det.names = seg.names
    det.stride = seg.stride
    det.model[-1].end2end = seg.model[-1].end2end
    tham_so = dict(goc.ckpt.get('train_args') or {})
    tham_so['task'] = 'detect'
    det.args = tham_so

    tam = os.path.join(BASE_DIR, f'{TEN_FILE}_detect.pt')
    torch.save({'model': det.half(), 'train_args': tham_so}, tam)

    # Kiểm tra: 2 model phải ra khung giống nhau trên ảnh mẫu
    anh = os.path.join(BASE_DIR, 'test.jpg')
    if os.path.exists(anh):
        a = goc(anh, imgsz=IMGSZ, conf=CONF, verbose=False)[0].boxes
        b = YOLO(tam, task='detect')(anh, imgsz=IMGSZ, conf=CONF, verbose=False)[0].boxes
        if len(a) != len(b) or (len(a) and (a.xyxy - b.xyxy).abs().max() > 1):
            sys.exit('Model detect ra kết quả khác model seg, dừng lại')
        print(f'✅ Model detect cho kết quả giống model seg ({len(a)} vật thể trên test.jpg)')
    return tam, seg.names


def main():
    duong_dan_pt = sys.argv[1] if len(sys.argv) > 1 else os.path.join(BASE_DIR, 'cityscan_model.pt')
    if not os.path.exists(duong_dan_pt):
        sys.exit(f'Không thấy file model: {duong_dan_pt}')

    pt_detect, ten_lop = sang_model_phat_hien(duong_dan_pt)
    ket_qua = YOLO(pt_detect, task='detect').export(format='litert', imgsz=IMGSZ, quantize='w8a32')
    os.makedirs(THU_MUC_APP, exist_ok=True)
    dich = os.path.join(THU_MUC_APP, f'{TEN_FILE}.tflite')
    shutil.move(str(ket_qua), dich)  # file xuất nằm cạnh model .pt, chuyển hẳn vào app

    lop = [ten_lop[i] for i in sorted(ten_lop)]
    thong_tin = {
        'model': f'{TEN_FILE}.tflite',
        'nguon': os.path.basename(duong_dan_pt),
        'imgsz': IMGSZ,
        'conf': CONF,
        'iou': IOU,
        'max_det': 300,
        'labels_goc': lop,                        # nhãn trong file train (vd Land-Subsidence)
        'labels': [chuan_hoa(n)[0] for n in lop],  # mã loại của hệ thống (vd land_subsidence)
    }
    with open(os.path.join(THU_MUC_APP, f'{TEN_FILE}.json'), 'w', encoding='utf-8') as f:
        json.dump(thong_tin, f, ensure_ascii=False, indent=2)

    if pt_detect != duong_dan_pt:
        os.remove(pt_detect)
    print(f'✅ Đã tạo {dich} ({os.path.getsize(dich) / 1e6:.1f} MB) và {TEN_FILE}.json')
    print('   Chạy lại app (flutter run) để dùng model mới.')


if __name__ == '__main__':
    main()
