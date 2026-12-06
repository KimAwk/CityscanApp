"""[PHIÊN 20] KIỂM TRA NHÃN TRƯỚC / SAU KHI TRAIN

Cách chạy (trong thư mục ai-service):
    python kiem_tra_nhan.py                            # mặc định: model đang dùng cityscan_model.pt
    python kiem_tra_nhan.py duong_dan/best.pt          # model mới train xong (trước khi thay vào)
    python kiem_tra_nhan.py duong_dan/data.yaml        # nhãn trong dataset (trước khi train)

In ra mỗi nhãn được đổi thành mã loại nào, báo nhãn không thuộc 4 loại và loại còn thiếu.
"""
import sys
from pathlib import Path

from nhan import LOAI, chuan_hoa


def doc_nhan(duong_dan):
    p = Path(duong_dan)
    if not p.exists():
        sys.exit(f'❌ Không thấy file: {p}')
    if p.suffix == '.pt':
        from ultralytics import YOLO
        return list(YOLO(str(p)).names.values())
    import yaml
    data = yaml.safe_load(p.read_text(encoding='utf-8'))
    ten = data.get('names')
    if isinstance(ten, dict):  # names: {0: pothole, 1: road_crack, ...}
        ten = [ten[k] for k in sorted(ten)]
    if not ten:
        sys.exit('❌ File không có mục names')
    return list(ten)


def main():
    duong_dan = sys.argv[1] if len(sys.argv) > 1 else 'cityscan_model.pt'
    nhan = doc_nhan(duong_dan)
    print(f'File: {duong_dan} | {len(nhan)} nhãn\n')
    co = set()
    la = []
    for i, n in enumerate(nhan):
        ma, dung = chuan_hoa(n)
        if dung:
            co.add(ma)
            print(f'  ✅ lớp {i}: {n:<20} -> {ma:<16} ({LOAI[ma]})')
        else:
            la.append(n)
            print(f'  ⚠️  lớp {i}: {n:<20} -> không thuộc 4 loại, hệ thống sẽ bỏ qua')
    thieu = [m for m in LOAI if m not in co]
    print()
    if thieu:
        print('⚠️  Model sẽ CHƯA nhận diện được: ' + ', '.join(f'{LOAI[m]} ({m})' for m in thieu))
        print('   -> báo cáo các loại này vẫn gửi được nhưng luôn chờ kiểm duyệt viên duyệt')
    if la:
        print('⚠️  Nhãn thừa: ' + ', '.join(la) + ' (nên xóa khỏi dataset nếu không dùng)')
    if not thieu and not la:
        print('✅ Đủ 4 loại, nhãn khớp hệ thống. Train xong chép best.pt thành cityscan_model.pt là dùng được.')


if __name__ == '__main__':
    main()
