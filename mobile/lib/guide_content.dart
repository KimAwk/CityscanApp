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
const String kGioiThieuTieuDe = 'Chào mừng đến với CityScan';
const String kGioiThieuMoDau =
    'CityScan giúp người dân phản ánh nhanh các sự cố hạ tầng đô thị '
    'và cảnh báo nhau tránh những đoạn đường nguy hiểm.';

const List<MucHuongDan> kGioiThieuTinhNang = [
  MucHuongDan(Icons.add_a_photo, 'Báo cáo sự cố',
      'Chụp ảnh ổ gà, sụt lún, cây đổ, nứt đường và gửi chỉ trong vài bước.'),
  MucHuongDan(Icons.auto_awesome, 'AI kiểm tra ảnh',
      'AI chạy ngay trên điện thoại nhận diện sự cố trong ảnh, sau đó hệ thống đánh giá mức độ '
      'nguy hiểm. AI nhận ra đúng loại bạn chọn thì tự duyệt báo cáo ngay, không cần chờ.'),
  MucHuongDan(Icons.verified_user, 'Kiểm duyệt viên duyệt',
      'Báo cáo AI chưa chắc chắn được kiểm duyệt viên kiểm tra trước khi hiện lên bản đồ, '
      'tránh thông tin sai.'),
  MucHuongDan(Icons.map, 'Bản đồ sự cố',
      'Xem các sự cố quanh bạn, màu càng đỏ càng nguy hiểm.'),
  MucHuongDan(Icons.notifications_active, 'Cảnh báo kịp thời',
      'Nhận thông báo khi có sự cố nguy hiểm gần bạn hoặc gần nhà.'),
];

// ===== 2. HƯỚNG DẪN TỪNG TAB (đúng thứ tự tab ở thanh dưới) =====
const List<MucHuongDan> kBuocHuongDan = [
  MucHuongDan(Icons.map, 'Bản đồ',
      'Xem các sự cố đã được duyệt quanh bạn. Màu của pin cho biết mức độ: '
      'xanh lá là nhẹ, đỏ là nguy hiểm. Bấm vào pin để xem ảnh, chi tiết và '
      'xác nhận sự cố còn hay đã hết.'),
  MucHuongDan(Icons.add_a_photo, 'Báo cáo',
      'Gặp sự cố trên đường? Chọn loại vấn đề, trả lời 1 câu hỏi ngắn, chụp ảnh '
      'rồi gửi. Vị trí được lấy tự động bằng GPS, bạn có thể chỉnh lại trên bản đồ.'),
  MucHuongDan(Icons.notifications, 'Thông báo',
      'Nơi nhận kết quả duyệt báo cáo của bạn và cảnh báo sự cố nguy hiểm ở gần. '
      'Số đỏ trên biểu tượng là số thông báo chưa đọc.'),
  MucHuongDan(Icons.history, 'Lịch sử',
      'Xem lại các báo cáo bạn đã gửi: đang chờ duyệt, đã duyệt, đã xử lý '
      'hay bị từ chối (kèm lý do).'),
  MucHuongDan(Icons.person, 'Tài khoản',
      'Đặt địa chỉ nhà để nhận cảnh báo sự cố quanh nhà, bật cảnh báo khi di chuyển, '
      'xem lại hướng dẫn và đăng xuất.\n\n'
      'Quên chức năng nào thì bấm biểu tượng ? ở góc trên mỗi màn hình.'),
];

// ===== 3. MÔ TẢ TỪNG LOẠI VẤN ĐỀ (màn Báo cáo) =====
// [PHIÊN 14D] 4 loại: ổ gà, sụt lún, cây đổ, nứt đường
const Map<String, String> kMoTaLoai = {
  'pothole': 'Ổ gà, hố trên mặt đường, mặt đường bong tróc gây nguy hiểm cho xe.',
  // [PHIÊN 20] Sụt lún -> Sụt lún
  'land_subsidence': 'Mặt đường bị lún, sụp xuống thành vùng trũng hoặc hố sụt, '
      'làm mất một phần hoặc toàn bộ mặt đường.',
  'fallen_tree': 'Cây hoặc cành lớn gãy đổ ra đường, cây nghiêng sắp đổ, cây vướng dây điện.',
  'road_crack': 'Vết nứt trên mặt đường: nứt chân chim, nứt dài theo dọc hoặc ngang đường, nứt kèm lún. '
      'Hãy mô tả rõ vết nứt ở ô Mô tả nếu báo cáo phải chờ kiểm duyệt viên duyệt.',
};

// ===== 4. NÚT ? TRÊN TỪNG MÀN HÌNH =====
const Map<String, HuongDanManHinh> kHuongDanManHinh = {
  'ban_do': HuongDanManHinh('Bản đồ sự cố', [
    MucHuongDan(Icons.location_on, 'Pin sự cố',
        'Mỗi pin là 1 sự cố đã được duyệt. Biểu tượng bên trong là loại sự cố, màu nền là mức độ.'),
    MucHuongDan(Icons.palette, 'Màu mức độ',
        'Xanh lá: Thấp · Vàng: Trung bình · Cam: Cao · Đỏ: Nguy hiểm · Xám: Đã xử lý. '
        'Bảng chú thích ở góc dưới bên trái.'),
    MucHuongDan(Icons.groups, 'Số nhỏ màu vàng trên pin',
        'Số người cùng báo sự cố đó. Càng nhiều người báo càng đáng tin.'),
    MucHuongDan(Icons.bubble_chart, 'Vòng tròn có số',
        'Nhiều sự cố nằm gần nhau được gom lại. Bấm vào để phóng to và tách ra.'),
    MucHuongDan(Icons.touch_app, 'Bấm vào pin',
        'Xem ảnh, địa chỉ, mô tả. Bấm "Vẫn còn" hoặc "Đã hết" để giúp cập nhật tình trạng.'),
    MucHuongDan(Icons.filter_alt, 'Nút lọc (hình phễu)',
        'Chỉ hiện loại sự cố hoặc mức độ bạn quan tâm.'),
    MucHuongDan(Icons.refresh, 'Nút tải lại', 'Lấy danh sách sự cố mới nhất.'),
    // [PHIÊN 17]
    MucHuongDan(Icons.warning_amber_rounded, 'Cảnh báo gần bạn',
        'Có sự cố mức Nguy hiểm trong 2 km quanh bạn thì trên cùng màn hình hiện thanh viền đỏ '
        '(ở tab nào cũng thấy). Bấm "Xem danh sách" để xem mọi sự cố trong 2 km, bấm 1 dòng để '
        'tới chỗ đó trên bản đồ; bấm X để đóng. Mỗi sự cố chỉ báo 1 lần.'),
    MucHuongDan(Icons.near_me_outlined, 'Tóm tắt khu vực',
        'Mở bản đồ hoặc bấm "Vị trí của tôi": viên nhỏ trên cùng cho biết quanh bạn có bao nhiêu '
        'sự cố, tự ẩn sau vài giây. Bấm vào viên để mở danh sách.'),
    MucHuongDan(Icons.my_location, 'Nút vị trí của tôi (góc dưới phải)',
        'Đưa bản đồ về chỗ bạn đang đứng (chấm xanh dương). Nút + và - để phóng to, thu nhỏ.'),
  ]),
  'bao_cao': HuongDanManHinh('Gửi báo cáo', [
    // [PHIÊN 14B] Gửi theo 5 bước, có thanh % hoàn thành và AI nhận diện ngay khi chọn ảnh
    MucHuongDan(Icons.linear_scale, 'Thanh tiến độ',
        'Gửi phản ánh gồm 5 bước, mỗi bước 20%: Ảnh → AI nhận diện → Loại & mức độ → Vị trí → Gửi. '
        'Bấm vào tên bước trên thanh để nhảy tới phần đó.'),
    MucHuongDan(Icons.photo_camera, '1. Ảnh hiện trường',
        'Bắt buộc. Chụp rõ sự cố, đủ sáng. Không gửi lại ảnh đã gửi trước đó.'),
    MucHuongDan(Icons.auto_awesome, '2. AI nhận diện',
        'Chọn ảnh xong AI (chạy ngay trên điện thoại, không cần gửi ảnh đi) tự nhận diện loại sự cố '
        'và điền sẵn cho bạn, mất vài giây tùy máy. Nếu AI chưa nhận ra, '
        'app báo lý do (ảnh tối, mờ, chụp quá xa...) và mời chụp lại. Vẫn gửi được nhưng phải '
        'xác nhận chịu trách nhiệm nếu ảnh sai. Nếu model AI chưa học vết nứt, app có nút '
        '"Là vết nứt đường" để chọn nhanh, kiểm duyệt viên sẽ duyệt.'),
    MucHuongDan(Icons.category, '3. Loại & mức độ',
        'Bắt buộc. Chạm vào 1 trong 4 ô loại sự cố, ô có chữ "AI gợi ý" là loại AI nhận ra. '
        'Phải thêm ảnh trước mới chọn được loại; trong lúc AI đang xem ảnh thì bước này tạm khóa vài giây. '
        'Đổi sang loại khác loại AI nhận ra thì app sẽ cảnh báo. '
        'Bấm dấu ? để xem mỗi loại gồm những gì. '
        'Trả lời 1 câu hỏi nhanh để hệ thống đánh giá mức độ nguy hiểm.'),
    MucHuongDan(Icons.location_on, '4. Vị trí sự cố',
        '"GPS hiện tại" lấy chỗ bạn đang đứng. "Chọn / Chỉnh trên bản đồ" khi sự cố ở chỗ khác '
        'hoặc GPS chưa chính xác.'),
    MucHuongDan(Icons.send, '5. Mô tả và gửi',
        'Chọn đúng loại AI nhận ra thì mô tả không bắt buộc. AI không nhận ra sự cố hoặc bạn chọn '
        'loại khác loại AI nhận ra thì phải mô tả, ít nhất 10 ký tự. Mỗi người gửi tối đa 5 báo cáo '
        'trong 10 phút để tránh trùng lặp.'),
    MucHuongDan(Icons.smart_toy, 'AI tự duyệt hay chờ duyệt',
        'AI nhận diện đúng loại bạn chọn thì báo cáo được AI tự duyệt ngay sau khi gửi. '
        'Còn lại báo cáo chờ kiểm duyệt viên duyệt, khi đó bước 5 có khung nhắc bạn mô tả rõ sự cố.'),
    MucHuongDan(Icons.gpp_maybe, 'Gửi sai cố ý sẽ bị khóa quyền gửi',
        'Báo cáo bị từ chối vì ảnh giả, spam, sai vị trí hoặc cố chọn sai loại khi AI đã cảnh báo '
        'tính 1 vi phạm. Cố chọn sai loại khi AI đã cảnh báo mà kiểm duyệt viên sửa lại đúng loại AI thấy '
        'thì vẫn tính 1 vi phạm dù sự cố được duyệt. '
        'Đủ 3 vi phạm trong 1 tháng thì tạm khóa quyền gửi báo cáo (vẫn xem bản đồ, nhận cảnh báo); '
        'chưa đủ 3 thì sang tháng mới số vi phạm được đếm lại từ 0. '
        'Trùng sự cố, sự cố đã xử lý, thiếu thông tin không tính vi phạm. Ban quản lý có thể mở khóa.'),
  ]),
  'thong_bao': HuongDanManHinh('Thông báo', [
    MucHuongDan(Icons.check_circle, 'Báo cáo được duyệt',
        'Báo cáo của bạn đã được AI hoặc kiểm duyệt viên xác nhận và hiện trên bản đồ.'),
    MucHuongDan(Icons.cancel, 'Báo cáo bị từ chối',
        'Kèm lý do, VD: ảnh không rõ, ảnh không đúng sự cố.'),
    MucHuongDan(Icons.build_circle, 'Sự cố đã xử lý', 'Sự cố bạn báo đã được khắc phục.'),
    MucHuongDan(Icons.warning, 'Nguy hiểm gần bạn',
        'Có sự cố mức Nguy hiểm vừa được duyệt trong khoảng 2 km quanh vị trí gần nhất của bạn.'),
    MucHuongDan(Icons.home, 'Sự cố gần nhà',
        'Có sự cố mức Cao hoặc Nguy hiểm gần địa chỉ nhà bạn (đặt ở tab Tài khoản).'),
    MucHuongDan(Icons.fiber_new, 'Nền xanh nhạt',
        'Thông báo mới chưa đọc. Kéo danh sách xuống để tải lại.'),
  ]),
  'lich_su': HuongDanManHinh('Lịch sử báo cáo', [
    MucHuongDan(Icons.receipt_long, 'Mỗi thẻ là 1 báo cáo',
        'Gồm ảnh, loại sự cố, thời gian gửi, địa chỉ và mức độ (nếu đã có).'),
    // [PHIÊN 14C]
    MucHuongDan(Icons.touch_app, 'Bấm vào thẻ để xem chi tiết',
        'Ảnh có khung AI khoanh từng vật thể (vd mấy ổ gà), hành trình báo cáo kèm giờ gửi, giờ duyệt, '
        'giờ xử lý, kết quả AI và mức độ nguy hiểm, vị trí trên bản đồ. Bấm vào ảnh để phóng to.'),
    MucHuongDan(Icons.hourglass_top, 'Đang chờ duyệt',
        'AI chưa chắc chắn về ảnh (hoặc bạn chọn loại khác AI), đang chờ kiểm duyệt viên kiểm tra.'),
    MucHuongDan(Icons.check_circle_outline, 'Đã duyệt · đang chờ xử lý',
        'Sự cố đã hiện trên bản đồ, đang chờ được khắc phục.'),
    MucHuongDan(Icons.build_circle, 'Đã xử lý', 'Sự cố đã được khắc phục.'),
    MucHuongDan(Icons.cancel, 'Bị từ chối',
        'Có ghi lý do bên dưới để bạn biết và gửi lại cho đúng.'),
    MucHuongDan(Icons.groups, '"Gộp báo cáo sự cố"',
        'Nhiều người báo cùng 1 chỗ được gộp chung thành 1 sự cố.'),
  ]),
  'tai_khoan': HuongDanManHinh('Tài khoản', [
    MucHuongDan(Icons.person, 'Thông tin cá nhân',
        'Họ tên, tên đăng nhập, số báo cáo đã gửi và được duyệt. Bấm vào ảnh đại diện để đổi ảnh, '
        'bấm biểu tượng bút chì để sửa họ tên.'),
    MucHuongDan(Icons.home, 'Địa chỉ nhà',
        'Đặt địa chỉ nhà để nhận cảnh báo khi có sự cố mức Cao hoặc Nguy hiểm gần nhà. '
        'Chọn bán kính 1, 2 hoặc 5 km.'),
    MucHuongDan(Icons.list_alt, 'Sự cố quanh nhà',
        'Các sự cố mức Cao hoặc Nguy hiểm đang có trong bán kính bạn chọn.'),
    MucHuongDan(Icons.two_wheeler, 'Cảnh báo khi di chuyển',
        'Gạt công tắc để bật hoặc tắt. Khi bật và app đang mở, nếu bạn đến gần (trong 2 km) '
        'sự cố mức Nguy hiểm sẽ hiện thanh cảnh báo đỏ.'),
    MucHuongDan(Icons.school, 'Xem lại hướng dẫn', 'Mở lại phần giới thiệu và hướng dẫn từng mục.'),
    MucHuongDan(Icons.logout, 'Đăng xuất', 'Thoát tài khoản trên máy này.'),
  ]),
};
