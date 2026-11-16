"""[PHIÊN 20] NHÃN TRONG FILE TRAIN -> MÃ LOẠI SỰ CỐ CỦA HỆ THỐNG

Nhãn trong data.yaml (Roboflow):  pothole | road_crack | fallen_tree | Land-Subsidence
Chuẩn hóa: viết thường, dấu '-' và khoảng trắng đổi thành '_'
    -> pothole | road_crack | fallen_tree | land_subsidence
= đúng 4 mã loại của backend (backend/src/config/categories.js) và app (mobile/lib/app_constants.dart).

Đặt nhãn kiểu nào cũng được (Land-Subsidence, land subsidence, LAND_SUBSIDENCE...), miễn sau khi
chuẩn hóa ra đúng mã. Nhãn của model cũ (landslide, fallen-tree, crack) cũng được đổi luôn.
Nhãn không thuộc 4 loại (vd 'flood') được giữ nguyên dạng chuẩn hóa, backend sẽ bỏ qua.
"""
import re

# Mã loại -> tên tiếng Việt (giữ đúng thứ tự như backend)
LOAI = {
    'pothole': 'Ổ gà',
    'land_subsidence': 'Sụt lún',
    'fallen_tree': 'Cây đổ',
    'road_crack': 'Nứt đường',
}

# Nhãn cũ / cách viết khác hay gặp -> mã loại (khớp BIET_DANH_NHAN ở backend)
BIET_DANH = {
    'landslide': 'land_subsidence',
    'crack': 'road_crack',
    'subsidence': 'land_subsidence',
    'sinkhole': 'land_subsidence',
    'crack_road': 'road_crack',
    'road_cracks': 'road_crack',
    'potholes': 'pothole',
    'tree': 'fallen_tree',
    'fallen_trees': 'fallen_tree',
}


def chuan_hoa(nhan):
    """'Land-Subsidence' -> 'land_subsidence'. Trả về (mã, có_thuộc_4_loại_không)."""
    ma = re.sub(r'[\s\-]+', '_', str(nhan).strip().lower())
    if ma in LOAI:
        return ma, True
    if ma in BIET_DANH:
        return BIET_DANH[ma], True
    return ma, False
