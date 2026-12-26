import 'package:flutter/material.dart';

// [PHIÊN 11] NỘI DUNG HƯỚNG DẪN SỬ DỤNG
// Gom hết chữ vào 1 file: muốn sửa câu chữ thì sửa ở đây, không phải tìm trong từng màn hình

class MucHuongDan {
  final IconData icon;
  final String tieuDe;
  final String moTa;
  const MucHuongDan(this.icon, this.tieuDe, this.moTa);
}

class HuongDanManHinh {
  final String tieuDe;
  final List<MucHuongDan> cacMuc;
  const HuongDanManHinh(this.tieuDe, this.cacMuc);
}

// ===== 1. GIỚI THIỆU KHI MỞ APP LẦN ĐẦU =====
// [PHIÊN 27] Viết lại cho gọn: mỗi mục 1 câu, bỏ chi tiết kỹ thuật
const String kGioiThieuTieuDe = 'Chào mừng đến với CityScan';
const String kGioiThieuMoDau =
    'Báo nhanh sự cố trên đường và cảnh báo nhau tránh chỗ nguy hiểm.';

const List<MucHuongDan> kGioiThieuTinhNang = [
  MucHuongDan(Icons.add_a_photo, 'Báo cáo sự cố',
      'Chụp ảnh ổ gà, sụt lún, cây đổ, nứt đường và gửi trong vài bước.'),
  MucHuongDan(Icons.auto_awesome, 'AI kiểm tra ảnh',
      'AI nhận ra đúng sự cố thì báo cáo được duyệt ngay, không phải chờ.'),
  MucHuongDan(Icons.verified_user, 'Kiểm duyệt viên duyệt',
      'Báo cáo AI chưa chắc sẽ được kiểm duyệt viên xem trước khi lên bản đồ.'),
  MucHuongDan(Icons.map, 'Bản đồ sự cố',
      'Xem sự cố quanh bạn, màu càng đỏ càng nguy hiểm.'),
  MucHuongDan(Icons.notifications_active, 'Cảnh báo kịp thời',
      'Nhận thông báo khi có sự cố nguy hiểm gần bạn hoặc gần nhà.'),
];

// ===== 2. HƯỚNG DẪN TỪNG TAB (đúng thứ tự tab ở thanh dưới) =====
const List<MucHuongDan> kBuocHuongDan = [
  MucHuongDan(Icons.map, 'Bản đồ',
      'Các sự cố đã duyệt quanh bạn. Bấm vào pin để xem ảnh và xác nhận sự cố còn hay đã hết.'),
  MucHuongDan(Icons.add_a_photo, 'Báo cáo',
      'Chụp ảnh, chọn loại sự cố rồi gửi. Vị trí lấy tự động bằng GPS.'),
  MucHuongDan(Icons.notifications, 'Thông báo',
      'Kết quả duyệt báo cáo của bạn và cảnh báo sự cố nguy hiểm ở gần.'),
  MucHuongDan(Icons.history, 'Lịch sử',
      'Các báo cáo bạn đã gửi và tình trạng của từng báo cáo.'),
  MucHuongDan(Icons.person, 'Tài khoản',
      'Sửa thông tin cá nhân, đặt địa chỉ nhà để nhận cảnh báo quanh nhà.\n\n'
      'Cần xem lại hướng dẫn thì bấm dấu ? ở góc trên mỗi màn hình.'),
];

// ===== 3. MÔ TẢ TỪNG LOẠI VẤN ĐỀ (màn Báo cáo) =====
const Map<String, String> kMoTaLoai = {
  'pothole': 'Ổ gà, hố, mặt đường bong tróc.',
  'land_subsidence': 'Mặt đường bị lún, sụp thành vùng trũng hoặc hố sụt.',
  'fallen_tree': 'Cây, cành lớn gãy đổ ra đường hoặc cây nghiêng sắp đổ.',
  'road_crack': 'Vết nứt trên mặt đường: nứt chân chim, nứt dọc hoặc ngang đường.',
};

// ===== 4. NÚT ? TRÊN TỪNG MÀN HÌNH =====
const Map<String, HuongDanManHinh> kHuongDanManHinh = {
  'ban_do': HuongDanManHinh('Bản đồ sự cố', [
    MucHuongDan(Icons.palette, 'Màu pin',
        'Xanh lá: Thấp · Vàng: Trung bình · Cam: Cao · Đỏ: Nguy hiểm · Xám: Đã xử lý.'),
    MucHuongDan(Icons.groups, 'Số nhỏ trên pin', 'Số người cùng báo sự cố đó.'),
    MucHuongDan(Icons.bubble_chart, 'Vòng tròn có số',
        'Nhiều sự cố gần nhau được gom lại. Bấm vào để tách ra.'),
    MucHuongDan(Icons.touch_app, 'Bấm vào pin',
        'Xem ảnh, địa chỉ. Bấm "Vẫn còn" hoặc "Đã hết" để cập nhật tình trạng.'),
    MucHuongDan(Icons.filter_alt, 'Nút lọc', 'Chỉ hiện loại sự cố hoặc mức độ bạn chọn.'),
    MucHuongDan(Icons.warning_amber_rounded, 'Thanh cảnh báo đỏ',
        'Hiện khi có sự cố Nguy hiểm trong 2 km quanh bạn. Bấm để xem danh sách.'),
    MucHuongDan(Icons.my_location, 'Vị trí của tôi', 'Đưa bản đồ về chỗ bạn đang đứng.'),
  ]),
  'bao_cao': HuongDanManHinh('Gửi báo cáo', [
    MucHuongDan(Icons.photo_camera, '1. Chụp ảnh',
        'Chụp rõ, đủ sáng, gần sự cố. AI tự nhận diện và điền sẵn loại sự cố.'),
    MucHuongDan(Icons.category, '2. Chọn loại',
        'Kiểm tra loại AI gợi ý, đổi lại nếu chưa đúng. Trả lời 1 câu hỏi ngắn về mức độ.'),
    MucHuongDan(Icons.location_on, '3. Vị trí',
        'Lấy theo GPS. Sự cố ở chỗ khác thì chỉnh trên bản đồ.'),
    MucHuongDan(Icons.send, '4. Mô tả và gửi',
        'AI nhận ra đúng loại bạn chọn thì báo cáo được duyệt ngay. '
        'Nếu không, báo cáo chờ kiểm duyệt viên và bạn cần mô tả rõ sự cố.'),
    MucHuongDan(Icons.gpp_maybe, 'Gửi sai cố ý',
        'Ảnh giả, spam, sai vị trí hoặc chọn sai loại sự cố tính 1 vi phạm. '
        'Đủ 3 vi phạm trong tháng sẽ bị tạm khóa quyền gửi báo cáo.'),
  ]),
  'thong_bao': HuongDanManHinh('Thông báo', [
    MucHuongDan(Icons.check_circle, 'Được duyệt', 'Báo cáo của bạn đã lên bản đồ.'),
    MucHuongDan(Icons.cancel, 'Bị từ chối', 'Có kèm lý do để bạn gửi lại cho đúng.'),
    MucHuongDan(Icons.build_circle, 'Đã xử lý', 'Sự cố bạn báo đã được khắc phục.'),
    MucHuongDan(Icons.warning, 'Nguy hiểm gần bạn / gần nhà',
        'Có sự cố nguy hiểm vừa được duyệt ở gần bạn hoặc gần địa chỉ nhà.'),
  ]),
  'lich_su': HuongDanManHinh('Lịch sử báo cáo', [
    MucHuongDan(Icons.touch_app, 'Bấm vào báo cáo',
        'Xem ảnh AI khoanh sự cố, các mốc duyệt và xử lý, mức độ nguy hiểm.'),
    MucHuongDan(Icons.hourglass_top, 'Chờ duyệt', 'Đang chờ kiểm duyệt viên xem.'),
    MucHuongDan(Icons.check_circle_outline, 'Đã duyệt', 'Đã lên bản đồ, đang chờ khắc phục.'),
    MucHuongDan(Icons.build_circle, 'Đã xử lý', 'Sự cố đã được khắc phục.'),
    MucHuongDan(Icons.cancel, 'Bị từ chối', 'Lý do ghi ngay bên dưới.'),
  ]),
  'tai_khoan': HuongDanManHinh('Tài khoản', [
    MucHuongDan(Icons.edit, 'Thông tin cá nhân',
        'Bấm cây bút để sửa họ tên, tên đăng nhập, ngày sinh, số điện thoại, email, mật khẩu. '
        'Bấm ảnh đại diện để đổi ảnh.'),
    MucHuongDan(Icons.home, 'Địa chỉ nhà',
        'Nhận cảnh báo khi có sự cố mức Cao hoặc Nguy hiểm trong bán kính bạn chọn.'),
    MucHuongDan(Icons.two_wheeler, 'Cảnh báo khi di chuyển',
        'Khi bật, app báo nếu bạn tới gần sự cố Nguy hiểm.'),
  ]),
};
