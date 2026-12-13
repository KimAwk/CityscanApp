import 'package:flutter/material.dart';

// Tên hiển thị và màu dùng chung cho nhiều màn hình

// [PHIÊN 14D] Chỉ còn 4 loại (bỏ Ngập nước, Khác; thêm Nứt đường). Khớp backend/src/config/categories.js
// [PHIÊN 20] Mã loại = nhãn trong file train sau khi chuẩn hóa (viết thường, '-' -> '_'):
//   pothole | road_crack | fallen_tree | Land-Subsidence -> land_subsidence
// Đổi mã: landslide -> land_subsidence (Sụt lở -> Sụt lún), crack -> road_crack
const Map<String, String> kCategoryNames = {
  'pothole': 'Ổ gà',
  'land_subsidence': 'Sụt lún',
  'fallen_tree': 'Cây đổ',
  'road_crack': 'Nứt đường',
};

// [PHIÊN 14D] Các loại model AI nhận diện được (khớp LOAI_AI ở backend).
// [PHIÊN 22] Không cố định: lấy theo các lớp của model AI chạy trên điện thoại
// (services/ai_tren_may.dart gọi capNhatLoaiAI sau mỗi lần nhận diện). Mặc định coi như model biết cả 4 loại.
final List<String> kAiCategories = [...kCategoryNames.keys];

void capNhatLoaiAI(dynamic ds) {
  if (ds is! List) return;
  final moi = ds.map((e) => '$e').where(kCategoryNames.containsKey).toList();
  if (moi.isEmpty) return;
  kAiCategories
    ..clear()
    ..addAll(moi);
}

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
  'land_subsidence': Icons.landslide, // [PHIÊN 20] sụt lún
  'fallen_tree': Icons.park,
  'road_crack': Icons.texture, // [PHIÊN 14D]
};

// [PHIÊN 21] 4 VAI TRÒ (khớp backend/src/config/roles.js)
//   citizen: Người dân · moderator: Kiểm duyệt viên · field_officer: Nhân viên hiện trường
//   manager: Ban quản lý. Tên cũ 'user' / 'admin' (phiên đăng nhập cũ còn lưu) đổi qua chuanHoaRole
const List<String> kRoleLevels = [
  'citizen',
  'field_officer',
  'moderator',
  'manager',
]; // thấp -> cao

const Map<String, String> kRoleNames = {
  'citizen': 'Người dân',
  'moderator': 'Kiểm duyệt viên',
  'field_officer': 'Nhân viên hiện trường',
  'manager': 'Ban quản lý',
};

const Map<String, Color> kRoleColors = {
  'citizen': Color(0xFF5A6774), // [PHIÊN 15] xám xanh
  'moderator': Color(0xFF1F5FD6), // xanh dương
  'field_officer': Color(0xFFEE8A1E), // cam công trường
  'manager': Color(0xFF0F8A7E), // xanh ngọc
};

const Map<String, IconData> kRoleIcons = {
  'citizen': Icons.person,
  'moderator': Icons.fact_check_rounded,
  'field_officer': Icons.engineering_rounded,
  'manager': Icons.workspace_premium,
};

// Mô tả ngắn từng vai trò (màn quản lý tài khoản, hộp xác nhận đổi quyền)
const Map<String, String> kRoleDescriptions = {
  'citizen': 'gửi báo cáo, xem bản đồ, nhận cảnh báo nguy hiểm',
  'moderator': 'duyệt báo cáo AI chưa chắc, từ chối kèm lý do, nghiệm thu ảnh trước / sau, điều phối việc',
  'field_officer': 'nhận việc theo mức nguy hiểm, ra hiện trường sửa và gửi ảnh nghiệm thu',
  'manager': 'xem Dashboard, quản lý tài khoản và mở khóa vi phạm',
};

String chuanHoaRole(String? role) => switch (role) {
  'user' => 'citizen',
  'admin' => 'moderator',
  null => 'citizen',
  _ => role,
};

// Nhân sự = mọi vai trò trừ Người dân
bool laNhanSu(String? role) => chuanHoaRole(role) != 'citizen';
// Được duyệt / từ chối / nghiệm thu
bool coQuyenDuyet(String? role) => const ['moderator', 'manager'].contains(chuanHoaRole(role));

// [PHIÊN 21] TRẠNG THÁI SỰ CỐ trong luồng Tiếp nhận -> Xử lý -> Nghiệm thu (khớp config/incidentFlow.js)
const Map<String, String> kIncidentStatusNames = {
  'pending_review': 'Chờ duyệt',
  'approved': 'Chờ nhận việc',
  'in_progress': 'Đang xử lý',
  'pending_verification': 'Chờ nghiệm thu',
  'resolved': 'Đã xử lý',
  'rejected': 'Đã từ chối',
  'expired': 'Hết hạn',
};

const Map<String, Color> kIncidentStatusColors = {
  'pending_review': Color(0xFFEE7A1E),
  'approved': Color(0xFF1F5FD6),
  'in_progress': Color(0xFFD79A00),
  'pending_verification': Color(0xFF0F8A7E),
  'resolved': Color(0xFF1E9E62),
  'rejected': Color(0xFFE04848),
  'expired': Color(0xFF8A96A3),
};

const Map<String, IconData> kIncidentStatusIcons = {
  'pending_review': Icons.hourglass_top_rounded,
  'approved': Icons.assignment_outlined,
  'in_progress': Icons.construction_rounded,
  'pending_verification': Icons.fact_check_outlined,
  'resolved': Icons.task_alt_rounded,
  'rejected': Icons.cancel_outlined,
  'expired': Icons.timer_off_outlined,
};

// Hạn xử lý theo mức độ (giờ), tính từ lúc duyệt (khớp backend HAN_XU_LY_GIO)
const Map<String, int> kSlaHours = {'danger': 24, 'high': 72, 'medium': 120, 'low': 168};

// Bán kính cho phép khi chụp ảnh nghiệm thu (mét)
const double kBanKinhNghiemThu = 50;
