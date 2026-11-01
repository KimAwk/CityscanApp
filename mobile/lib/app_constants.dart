import 'package:flutter/material.dart';

// Tên hiển thị và màu dùng chung cho nhiều màn hình

const Map<String, String> kCategoryNames = {
  'pothole': 'Ổ gà',
  'flood': 'Ngập nước',
  'landslide': 'Sụt lở',
  'fallen_tree': 'Cây đổ',
  'other': 'Khác',
};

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
  'low': Color(0xFF2E7D32),
  'medium': Color(0xFFF9A825),
  'high': Color(0xFFEF6C00),
  'danger': Color(0xFFC62828),
};

// Mã câu trả lời (Phiên 4) -> chữ hiển thị cho admin
const Map<String, String> kAnswerNames = {
  'le': 'Sát lề',
  'giua_lan': 'Giữa làn xe chạy',
  'mat_ca': 'Ngập tới mắt cá chân',
  'nua_banh': 'Ngập nửa bánh xe máy',
  'yen_xe': 'Ngập tới yên xe trở lên',
  'khong_chan': 'Không chắn đường',
  'mot_phan': 'Chắn một phần đường',
  'chan_het': 'Chắn hết đường',
  'chan_duong': 'Chắn đường',
  'vuong_dien': 'Vướng dây điện',
};

// [PHIÊN 6] Icon theo loại sự cố (hiện trên pin bản đồ và bộ lọc)
const Map<String, IconData> kCategoryIcons = {
  'pothole': Icons.trip_origin,
  'flood': Icons.water,
  'landslide': Icons.landslide,
  'fallen_tree': Icons.park,
  'other': Icons.report,
};

// [PHIÊN 14] 3 quyền tài khoản (khớp backend/src/config/roles.js)
const List<String> kRoleLevels = ['user', 'admin', 'manager']; // thấp -> cao

const Map<String, String> kRoleNames = {
  'user': 'Người dùng',
  'admin': 'Quản trị viên',
  'manager': 'Ban quản lý',
};

const Map<String, Color> kRoleColors = {
  'user': Colors.blueGrey,
  'admin': Colors.orange,
  'manager': Color(0xFF6250D6), // tím
};

const Map<String, IconData> kRoleIcons = {
  'user': Icons.person,
  'admin': Icons.admin_panel_settings,
  'manager': Icons.workspace_premium,
};

// Nhân sự quản trị = Quản trị viên hoặc Ban quản lý (được vào màn quản trị)
bool laNhanSu(String? role) => role == 'admin' || role == 'manager';
