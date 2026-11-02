import 'package:flutter/material.dart';

// Tên hiển thị và màu dùng chung cho nhiều màn hình

// [PHIÊN 14D] Chỉ còn 4 loại (bỏ Ngập nước, Khác; thêm Nứt đường). Khớp backend/src/config/categories.js
const Map<String, String> kCategoryNames = {
  'pothole': 'Ổ gà',
  'landslide': 'Sụt lở',
  'fallen_tree': 'Cây đổ',
  'crack': 'Nứt đường',
};

// [PHIÊN 14D] Các loại model AI đã được huấn luyện nhận diện (khớp LOAI_AI ở backend).
// Nứt đường chưa có trong model: báo cáo nứt đường luôn chờ quản trị viên duyệt
const List<String> kAiCategories = ['pothole', 'landslide', 'fallen_tree'];

// 4 mức độ, từ nhẹ đến nặng (khớp với backend)
const List<String> kSeverityLevels = ['low', 'medium', 'high', 'danger'];

const Map<String, String> kSeverityNames = {
  'low': 'Thấp',
  'medium': 'Trung bình',
  'high': 'Cao',
  'danger': 'Nguy hiểm',
};

// Xanh lá -> vàng -> cam -> đỏ
const Map<String, Color> kSeverityColors = {
  // [PHIÊN 15] Tông màu theo bộ giao diện mới (xanh lá, vàng nghệ, cam, đỏ)
  'low': Color(0xFF1E9E62),
  'medium': Color(0xFFD79A00),
  'high': Color(0xFFEE7A1E),
  'danger': Color(0xFFE04848),
};

// Mã câu trả lời (Phiên 4) -> chữ hiển thị cho admin
const Map<String, String> kAnswerNames = {
  'le': 'Sát lề',
  'giua_lan': 'Giữa làn xe chạy',
  'khong_chan': 'Không chắn đường',
  'mot_phan': 'Chắn một phần đường',
  'chan_het': 'Chắn hết đường',
  'chan_duong': 'Chắn đường',
  'vuong_dien': 'Vướng dây điện',
  'nut_nho': 'Nứt nhỏ, chân chim',
  'nut_rong': 'Nứt dài, rộng',
  'nut_lun': 'Nứt kèm lún, sụp mặt đường',
};

// [PHIÊN 6] Icon theo loại sự cố (hiện trên pin bản đồ và bộ lọc)
const Map<String, IconData> kCategoryIcons = {
  'pothole': Icons.trip_origin,
  'landslide': Icons.landslide,
  'fallen_tree': Icons.park,
  'crack': Icons.texture, // [PHIÊN 14D]
};

// [PHIÊN 14] 3 quyền tài khoản (khớp backend/src/config/roles.js)
const List<String> kRoleLevels = ['user', 'admin', 'manager']; // thấp -> cao

const Map<String, String> kRoleNames = {
  'user': 'Người dùng',
  'admin': 'Quản trị viên',
  'manager': 'Ban quản lý',
};

const Map<String, Color> kRoleColors = {
  'user': Color(0xFF5A6774), // [PHIÊN 15] xám xanh
  'admin': Color(0xFFEE8A1E), // cam
  'manager': Color(0xFF0F8A7E), // xanh ngọc
};

const Map<String, IconData> kRoleIcons = {
  'user': Icons.person,
  'admin': Icons.admin_panel_settings,
  'manager': Icons.workspace_premium,
};

// Nhân sự quản trị = Quản trị viên hoặc Ban quản lý (được vào màn quản trị)
bool laNhanSu(String? role) => role == 'admin' || role == 'manager';
