import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

// [PHIÊN 27] Web không chạy được AI trên máy: dùng bản rỗng để biên dịch được
import '../services/ai_tren_may_web.dart' if (dart.library.io) '../services/ai_tren_may.dart'; // [PHIÊN 22]
import '../services/api_service.dart';
import '../services/address_service.dart';
import '../services/auth_storage.dart'; // [PHIÊN 21] biết đang bị khóa quyền gửi báo cáo không
import 'location_picker_screen.dart';
import '../app_constants.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../guide_content.dart';
import '../services/vi_tri.dart'; // [PHIÊN 23]
import '../widgets/the_xac_minh_email.dart'; // [PHIÊN 24]
import '../widgets/the_kiem_tra_lai.dart'; // [PHIÊN 25]

// [PHIÊN 4] Câu hỏi theo từng loại sự cố
// Mã (bên trái) gửi lên server, PHẢI khớp với MUC_GOC trong backend/src/services/severityService.js
class _CauHoi {
  final String hoi;
  final Map<String, String> luaChon; // mã -> chữ hiển thị
  const _CauHoi(this.hoi, this.luaChon);
}

const Map<String, _CauHoi> _cacCauHoi = {
  'pothole': _CauHoi('Ổ gà nằm ở đâu?', {'le': 'Sát lề', 'giua_lan': 'Giữa làn xe chạy'}),
  'land_subsidence': _CauHoi('Có chắn đường không?', {
    'khong_chan': 'Không chắn',
    'mot_phan': 'Chắn một phần',
    'chan_het': 'Chắn hết đường',
  }),
  'fallen_tree': _CauHoi('Cây đổ thế nào?', {
    'khong_chan': 'Không chắn đường',
    'chan_duong': 'Chắn đường',
    'vuong_dien': 'Vướng dây điện',
  }),
  // [PHIÊN 14D] Nứt đường (khớp THANG_TRA_LOI.road_crack ở backend/src/data/severityReference.js)
  'road_crack': _CauHoi('Vết nứt thế nào?', {
    'nut_nho': 'Nứt nhỏ, chân chim',
    'nut_rong': 'Nứt dài, rộng',
    'nut_lun': 'Nứt kèm lún, sụp',
  }),
};

// [PHIÊN 14B] 5 BƯỚC GỬI PHẢN ÁNH, mỗi bước 20% (khớp backend/src/models/ReportSession.js)
// (mã gửi server, tên ngắn trên thanh tiến độ, tên đầy đủ, icon)
const List<(String, String, String, IconData)> _cacBuoc = [
  ('photo', 'Ảnh', 'Ảnh hiện trường', Icons.photo_camera),
  ('ai', 'AI', 'AI nhận diện ảnh', Icons.auto_awesome),
  ('category', 'Loại', 'Loại & mức độ', Icons.category),
  ('location', 'Vị trí', 'Vị trí sự cố', Icons.location_on),
  ('submitted', 'Gửi', 'Mô tả và gửi', Icons.send),
];

// [PHIÊN 14B] Mô tả BẮT BUỘC (tối thiểu số ký tự này) khi AI không nhận ra sự cố hoặc người dùng
// chọn loại khác loại AI nhận ra. Chọn đúng loại AI nhận ra thì mô tả không bắt buộc
const int _moTaToiThieu = 10;

// [PHIÊN 14B] AI tự duyệt khi loại AI nhận ra trùng loại người dùng chọn và độ tin cậy từ ngưỡng này
// (khớp NGUONG_TU_DUYET ở backend/src/controllers/reportController.js)
const double _nguongTuDuyet = 0.5;

// Tab "Báo cáo" trong màn khung chính: gửi phản ánh
// [PHIÊN 14B] Gửi theo 5 bước, thanh % hoàn thành ở trên cùng; chọn ảnh xong AI nhận diện ngay
//             và điền sẵn loại sự cố; tiến độ được báo lên server để Ban quản lý thống kê
class ReportScreen extends StatefulWidget {
  // [PHIÊN 10] Gửi thành công thì báo cho màn khung để chuyển sang tab Lịch sử
  final VoidCallback? onDaGui;
  const ReportScreen({super.key, this.onDaGui});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> with SingleTickerProviderStateMixin {
  // [PHIÊN 16] Vạch quét chạy lên xuống trên ảnh trong lúc AI đang xem ảnh
  late final AnimationController _quet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  final _descriptionController = TextEditingController();
  String? _selectedCategory; // [PHIÊN 14B] chưa chọn sẵn: người dùng chọn hoặc AI gợi ý
  File? _image;
  double? _latitude;
  double? _longitude;
  String _diaChi = ''; // [PHIÊN 3.5] tên địa chỉ, tự điền từ GPS hoặc bản đồ
  String? _traLoi; // [PHIÊN 4] mã câu trả lời đang chọn
  bool _dangLayViTri = false;
  bool _loading = false;
  String _message = ''; // lỗi khi gửi (server trả về)
  String _loiViTri = ''; // [PHIÊN 16] GPS tắt / chưa cấp quyền: hiện ngay trong bước Vị trí
  String? _buocLoi; // [PHIÊN 16] bước còn thiếu khi bấm Gửi: viền cam + rung nhẹ
  int _lanLoi = 0; // tăng mỗi lần bấm Gửi mà thiếu -> rung lại

  // [PHIÊN 14B] Kết quả AI nhận diện ảnh: null (chưa có ảnh) | dang_xu_ly | detected | no_detection | error
  String? _aiTrangThai;
  String? _aiLoai;
  double? _aiTinCay;
  String _aiThongBao = '';
  bool _loaiTuAI = false; // loại đang chọn là do AI điền (người dùng chưa tự đổi)
  int _lanNhanDien = 0; // chọn ảnh liên tục: chỉ nhận kết quả của ảnh mới nhất
  List<String> _aiLyDo = []; // lý do AI không nhận ra sự cố (để giải thích cho người dùng)
  // [PHIÊN 22] Kết quả AI chạy trên điện thoại cho ảnh đang chọn, gửi kèm báo cáo (null: chưa có / lỗi)
  Map<String, dynamic>? _aiKetQua;

  // [PHIÊN 14B] Cảnh báo vi phạm: báo cáo bị kiểm duyệt viên từ chối đủ 3 lần thì khóa tài khoản
  int? _soLanViPham; // số lần đã bị từ chối (lấy từ hồ sơ khi mở màn hình)
  int _gioiHanViPham = 3;
  bool _daXacNhanAnh = false; // người dùng xác nhận vẫn gửi ảnh AI không nhận ra
  // [PHIÊN 21] Đủ 3 vi phạm thì bị khóa QUYỀN GỬI BÁO CÁO (vẫn xem bản đồ, nhận cảnh báo)
  bool _khoaGui = false;
  String _lyDoKhoaGui = '';
  // [PHIÊN 24] Đăng ký bằng email mà chưa xác minh: email cần xác minh (rỗng = không cần / đã xác minh)
  String _emailChuaXacMinh = '';
  String? _daXacNhanLoai; // loại người dùng xác nhận vẫn chọn dù khác loại AI nhận ra

  // [PHIÊN 14B] Phiên điền phản ánh: mã ngẫu nhiên, báo tiến độ lên server
  String _maPhien = _taoMaPhien();
  Future<String?>? _anhTaiTruoc; // [PHIÊN 28] mã ảnh đã tải lên trước, để bấm Gửi không phải chờ tải ảnh
  String _daBaoLanCuoi = '';

  // Để bấm tên bước trên thanh tiến độ thì cuộn tới phần đó
  final Map<String, GlobalKey> _viTriBuoc = {for (final b in _cacBuoc) b.$1: GlobalKey()};

  static String _taoMaPhien() {
    final r = Random();
    return 'p${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${r.nextInt(1 << 30).toRadixString(36)}';
  }

  @override
  void initState() {
    super.initState();
    // [PHIÊN 3.5] Mở màn hình là tự lấy GPS luôn
    // [PHIÊN 10] Xin quyền thông báo + bật cảnh báo đi đường đã chuyển sang màn khung (home_screen)
    WidgetsBinding.instance.addPostFrameCallback((_) => _getLocation());
    _kiemTraKhoaGui();
    AiTrenMay.khoiDong(); // [PHIÊN 22] nạp sẵn model AI để chụp ảnh xong là nhận diện ngay
  }

  // [PHIÊN 21] Đọc trạng thái khóa quyền gửi: dữ liệu đã lưu trước (hiện ngay), rồi hỏi server
  Future<void> _kiemTraKhoaGui() async {
    void dat(Map<String, dynamic>? u) {
      if (u == null || !mounted) return;
      setState(() {
        _khoaGui = u['report_locked'] == true;
        _lyDoKhoaGui = (u['report_locked_reason'] ?? '').toString();
        _emailChuaXacMinh =
            u['email_verified'] == false ? (u['email'] ?? '').toString() : ''; // [PHIÊN 24]
        if (u['strikes'] != null) _soLanViPham = (u['strikes'] as num).toInt();
        if (u['strike_limit'] != null) _gioiHanViPham = (u['strike_limit'] as num).toInt();
      });
    }

    dat(await AuthStorage.getUser());
    final kq = await ApiService.me();
    if (kq['success'] == true) dat(Map<String, dynamic>.from(kq['user']));
  }

  @override
  void dispose() {
    _quet.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // ================= TIẾN ĐỘ =================

  bool get _canTraLoi => _selectedCategory != null && _cacCauHoi[_selectedCategory] != null;

  bool get _aiXong => const ['detected', 'no_detection', 'error'].contains(_aiTrangThai);

  // [PHIÊN 14B] Loại đang chọn trùng loại AI nhận ra trong ảnh
  bool get _dungLoaiAI =>
      _aiTrangThai == 'detected' && _aiLoai != null && _selectedCategory == _aiLoai;

  // [PHIÊN 14D] Loại đang chọn AI đã được huấn luyện nhận diện chưa (nứt đường: chưa)
  bool get _loaiAIHoTro => _selectedCategory == null || kAiCategories.contains(_selectedCategory);

  // Mô tả chỉ bắt buộc khi AI không nhận ra / AI lỗi / người dùng chọn loại khác loại AI nhận ra
  // / loại AI chưa học (nứt đường)
  bool get _batBuocMoTa => !_dungLoaiAI;

  // Dự kiến AI sẽ tự duyệt sau khi gửi (backend chấm lại đúng ảnh này)
  bool get _seTuDuyet => _dungLoaiAI && (_aiTinCay ?? 0) >= _nguongTuDuyet;

  // Vì sao báo cáo phải chờ kiểm duyệt viên duyệt (null: AI sẽ tự duyệt hoặc chưa đủ thông tin)
  String? get _lyDoChoDuyet {
    if (_image == null || !_aiXong || _selectedCategory == null) return null;
    if (_seTuDuyet) return null;
    if (_aiTrangThai == 'error') return 'AI trên máy chưa xem được ảnh';
    if (_aiLoai != null && _selectedCategory != _aiLoai) {
      return 'bạn chọn "${_ten(_selectedCategory)}", khác loại AI nhận ra "${_ten(_aiLoai)}"';
    }
    if (!_loaiAIHoTro) return 'AI chưa được huấn luyện nhận diện "${_ten(_selectedCategory)}"';
    if (_aiTrangThai == 'no_detection') return 'AI chưa nhận ra sự cố trong ảnh';
    return 'AI chưa đủ chắc chắn (độ tin cậy ${((_aiTinCay ?? 0) * 100).round()}%)';
  }

  // Bước nào đã xong (chưa tính "Gửi": chỉ xong khi server nhận báo cáo)
  bool _xong(String buoc) => switch (buoc) {
    'photo' => _image != null,
    'ai' => _aiXong,
    'category' => _selectedCategory != null && (!_canTraLoi || _traLoi != null),
    'location' => _latitude != null && _longitude != null,
    _ => false,
  };

  List<String> get _cacBuocXong => _cacBuoc.map((b) => b.$1).where(_xong).toList();

  int get _phanTram => _cacBuocXong.length * 100 ~/ _cacBuoc.length;

  // Bước đầu tiên chưa xong (để nhắc người dùng)
  (String, String, String, IconData)? get _buocTiepTheo {
    for (final b in _cacBuoc) {
      if (!_xong(b.$1)) return b;
    }
    return null;
  }

  // Báo tiến độ lên server khi có thay đổi. Chỉ bắt đầu tính 1 lượt gửi khi người dùng
  // đã chọn ảnh hoặc chọn loại (mở màn hình, GPS tự lấy thì chưa tính)
  void _baoTienDo() {
    final buoc = _cacBuocXong;
    if (!buoc.contains('photo') && !buoc.contains('category')) return;
    final chuKy = '${buoc.join(',')}|$_aiTrangThai|$_selectedCategory';
    if (chuKy == _daBaoLanCuoi) return;
    _daBaoLanCuoi = chuKy;
    ApiService.updateReportSession(
      _maPhien,
      steps: buoc,
      aiStatus: _aiXong ? _aiTrangThai : null,
      aiLabel: _aiLoai,
      aiConfidence: _aiTinCay,
      categoryCode: _selectedCategory,
    );
  }

  void _cuonToi(String buoc) {
    final ctx = _viTriBuoc[buoc]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        alignment: 0.05,
        curve: Curves.easeOut,
      );
    }
  }

  // ================= ẢNH + AI =================

  // Lấy ảnh từ camera hoặc thư viện, rồi cho AI nhận diện ngay
  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    // [PHIÊN 22] Giới hạn cạnh dài 2048 px: ảnh gửi lên nhẹ hơn, AI trên máy đọc ảnh nhanh hơn
    final picked = await picker.pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 90);
    if (picked == null || !mounted) return;
    setState(() {
      _image = File(picked.path);
      _message = '';
    });
    if (!giamChuyenDong(context)) _quet.repeat(reverse: true);
    _anhTaiTruoc = ApiService.taiAnhTruoc(picked.path); // [PHIÊN 28] tải ảnh lên luôn trong lúc điền các bước sau
    _baoTienDo();
    _nhanDienAnh(_image!);
  }

  // [PHIÊN 14B] AI xem trước ảnh: trả về loại sự cố, app điền sẵn loại cho người dùng
  // [PHIÊN 22] AI chạy ngay trên điện thoại (services/ai_tren_may.dart), không gửi ảnh lên server
  Future<void> _nhanDienAnh(File anh) async {
    final lan = ++_lanNhanDien;
    setState(() {
      _aiTrangThai = 'dang_xu_ly';
      _aiLoai = null;
      _aiTinCay = null;
      _aiThongBao = '';
      _aiLyDo = [];
      _daXacNhanAnh = false; // ảnh mới thì phải xác nhận lại
      _daXacNhanLoai = null;
      _aiKetQua = null;
    });

    final ketQua = await AiTrenMay.phanTich(anh.path);
    if (!mounted || lan != _lanNhanDien) return;
    _quet.stop();

    final kq = AiTrenMay.xemTruoc(ketQua); // trạng thái + lời báo cho người dùng
    final trangThai = (kq['status'] ?? 'error').toString();
    final loai = kq['label']?.toString();
    setState(() {
      _aiKetQua = ketQua;
      _aiTrangThai = trangThai;
      _aiThongBao = (kq['message'] ?? '').toString();
      _aiLoai = trangThai == 'detected' && kCategoryNames.containsKey(loai) ? loai : null;
      _aiTinCay = (kq['confidence'] as num?)?.toDouble();
      _aiLyDo = ((kq['reasons'] as List?) ?? []).map((e) => e.toString()).toList();
      // Người dùng chưa chọn loại (hoặc loại đang chọn cũng do AI điền) thì điền theo AI
      if (_aiLoai != null && (_selectedCategory == null || _loaiTuAI)) {
        if (_selectedCategory != _aiLoai) _traLoi = null;
        _selectedCategory = _aiLoai;
        _loaiTuAI = true;
      }
    });
    _baoTienDo();
    // [PHIÊN 14B] AI không nhận ra sự cố: hiện thông báo kèm lý do, gợi ý chụp lại
    // [PHIÊN 14D] Đã chọn loại AI chưa học (nứt đường) thì không nhắc chụp lại: AI vốn không nhận ra
    if (trangThai == 'no_detection' && _loaiAIHoTro) _hoiChupLai();
    // [DF_06] AI vẫn thấy sự cố nhưng ảnh bị mờ: báo để người dân chụp lại ảnh rõ hơn
    if (trangThai == 'detected' && kq['blurry'] == true) _baoAnhMo();
  }

  // ================= CẢNH BÁO =================

  String _ten(String? loai) => kCategoryNames[loai] ?? 'sự cố';

  // Khung nhắc luật vi phạm, gắn vào các hộp cảnh báo khi gửi
  // [PHIÊN 21] Chỉ lỗi cố ý mới tính vi phạm; đủ 3 vi phạm thì khóa QUYỀN GỬI BÁO CÁO
  Widget _nhacViPham() => KhungThongBao(
    loai: LoaiThongBao.loi,
    icon: Icons.gpp_maybe_rounded,
    // [PHIÊN 25] Vi phạm tính theo tháng
    tieuDe: 'Đủ $_gioiHanViPham vi phạm trong 1 tháng sẽ bị khóa quyền gửi báo cáo',
    noiDung:
        'Ảnh giả, spam, sai vị trí hoặc chọn sai loại sự cố sẽ tính 1 vi phạm. '
        'Chưa đủ $_gioiHanViPham thì sang tháng mới được đếm lại từ 0.'
        '${_soLanViPham == null ? '' : ' Tháng này bạn có $_soLanViPham/$_gioiHanViPham vi phạm.'}',
  );

  // Hộp cảnh báo chung: trả về true (bấm nút đồng ý), false (bấm nút còn lại), null (bấm ra ngoài)
  // [PHIÊN 16] Dùng hộp thoại chung kiểu biển báo (widgets/thong_bao_app.dart)
  Future<bool?> _hopCanhBao({
    required String tieuDe,
    required String noiDung,
    required String nutDongY,
    required String nutKhac,
    IconData? iconNutKhac,
  }) {
    return hienHopThoai<bool>(
      context,
      loai: LoaiThongBao.canhBao,
      icon: Icons.warning_amber_rounded,
      tieuDe: tieuDe,
      noiDung: noiDung,
      phanThem: _nhacViPham(),
      nut: [
        NutHopThoai(nutKhac, false, chinh: true, icon: iconNutKhac ?? Icons.photo_camera_rounded),
        NutHopThoai(nutDongY, true),
      ],
    );
  }

  // [DF_06] Ảnh mờ nhưng AI vẫn nhận ra sự cố: nhắc chụp lại, vẫn cho dùng ảnh này
  Future<void> _baoAnhMo() async {
    final chon = await hienHopThoai<String>(
      context,
      loai: LoaiThongBao.canhBao,
      icon: Icons.blur_on_rounded,
      tieuDe: 'Ảnh bị mờ',
      noiDung: 'AI vẫn nhận ra ${_ten(_aiLoai).toLowerCase()} nhưng ảnh chưa rõ. '
          'Hãy chụp lại để kiểm duyệt viên dễ xem.',
      tieuDeChiTiet: 'Cách chụp rõ hơn',
      chiTiet: _aiLyDo,
      nut: const [
        NutHopThoai('Chụp lại', 'chup', chinh: true, icon: Icons.photo_camera_rounded),
        NutHopThoai('Vẫn dùng ảnh này', 'giu'),
      ],
    );
    if (mounted && chon == 'chup') _showImageSourceMenu();
  }

  // [PHIÊN 14B] AI không nhận ra sự cố: báo lý do, mời chụp lại; bấm "Vẫn gửi" thì hỏi chắc chắn
  Future<void> _hoiChupLai() async {
    final chon = await hienHopThoai<String>(
      context,
      loai: LoaiThongBao.canhBao,
      icon: Icons.image_search_rounded,
      tieuDe: 'AI chưa nhận ra sự cố trong ảnh',
      noiDung: 'Chụp lại ảnh rõ và gần sự cố hơn để báo cáo được duyệt nhanh.',
      tieuDeChiTiet: 'Có thể do',
      chiTiet: _aiLyDo.isEmpty ? [_aiThongBao] : _aiLyDo,
      nut: [
        const NutHopThoai('Chụp lại', 'chup', chinh: true, icon: Icons.photo_camera_rounded),
        // [PHIÊN 14D] Ảnh vết nứt: AI chưa học loại này, chọn luôn loại Nứt đường
        // [PHIÊN 20] Chỉ hiện khi model đang chạy chưa học nứt đường
        if (!kAiCategories.contains('road_crack'))
          NutHopThoai('Là vết nứt đường', 'nut', icon: kCategoryIcons['road_crack']),
        const NutHopThoai('Vẫn gửi ảnh này', 'gui'),
      ],
    );
    if (!mounted) return;
    if (chon == 'chup') _showImageSourceMenu();
    if (chon == 'gui') await _xacNhanGuiAnh();
    if (chon == 'nut') _chonLoai('road_crack');
  }

  // Hỏi chắc chắn khi vẫn gửi ảnh AI không nhận ra. Trả về true nếu người dùng đồng ý
  Future<bool> _xacNhanGuiAnh() async {
    final dongY = await _hopCanhBao(
      tieuDe: 'Bạn chắc chắn gửi ảnh này?',
      noiDung:
          'AI chưa nhận ra sự cố trong ảnh nên báo cáo sẽ chờ kiểm duyệt viên duyệt và bạn cần '
          'mô tả rõ sự cố. Nếu ảnh gửi sai, báo cáo sẽ bị từ chối.',
      nutDongY: 'Vẫn gửi ảnh này',
      nutKhac: 'Chụp lại',
    );
    if (!mounted) return false;
    if (dongY == true) {
      setState(() => _daXacNhanAnh = true);
      return true;
    }
    if (dongY == false) _showImageSourceMenu();
    return false;
  }

  // [PHIÊN 14B] Người dùng chọn loại khác loại AI nhận ra: cảnh báo có thể chọn sai.
  // Trả về true nếu người dùng xác nhận giữ loại mình chọn
  Future<bool> _canhBaoSaiLoai(String loaiChon) async {
    final tinCay = _aiTinCay == null ? '' : ' (độ tin cậy ${(_aiTinCay! * 100).round()}%)';
    final dongY = await _hopCanhBao(
      tieuDe: 'Có thể bạn chọn sai loại sự cố',
      noiDung:
          'AI nhận ra ảnh là "${_ten(_aiLoai)}"$tinCay nhưng bạn chọn "${_ten(loaiChon)}". '
          'Báo cáo sẽ chờ kiểm duyệt viên duyệt và bạn cần mô tả rõ sự cố. '
          // [PHIÊN 25] Sửa đúng loại rồi duyệt vẫn tính vi phạm
          'Nếu kiểm duyệt viên sửa sang loại khác, bạn bị tính 1 vi phạm '
          'kể cả khi sự cố vẫn được duyệt.',
      nutDongY: 'Vẫn chọn ${_ten(loaiChon)}',
      nutKhac: 'Dùng ${_ten(_aiLoai)}',
      iconNutKhac: kCategoryIcons[_aiLoai] ?? Icons.auto_awesome_rounded,
    );
    if (!mounted) return false;
    if (dongY == true) {
      setState(() => _daXacNhanLoai = loaiChon);
      return true;
    }
    if (dongY == false && _aiLoai != null) _chonLoai(_aiLoai!, tuAI: true);
    return false;
  }

  // Menu chọn nguồn ảnh: 2 ô lớn cạnh nhau
  void _showImageSourceMenu() {
    Widget o(IconData icon, String chu, String phu, ImageSource nguon, {bool chinh = false}) =>
        Expanded(
          child: NhanNhun(
            child: Material(
              color: chinh ? AppColors.nhua : AppColors.nen,
              borderRadius: BorderRadius.circular(AppTheme.boThe),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.boThe),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(nguon);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 30, color: chinh ? AppColors.vang : AppColors.nhua),
                      const SizedBox(height: 14),
                      Text(
                        chu,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: chinh ? Colors.white : AppColors.chu,
                        ),
                      ),
                      Text(
                        phu,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: chinh ? const Color(0xFFB7C2CC) : AppColors.chu2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Thêm ảnh hiện trường',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  o(
                    Icons.photo_camera_rounded,
                    'Chụp ảnh',
                    'Mở máy ảnh',
                    ImageSource.camera,
                    chinh: true,
                  ),
                  const SizedBox(width: 10),
                  o(
                    Icons.photo_library_rounded,
                    'Thư viện',
                    'Chọn ảnh có sẵn',
                    ImageSource.gallery,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _chonLoai(String loai, {bool tuAI = false}) {
    // [PHIÊN 17] AI đang quét: chưa cho chọn loại. [PHIÊN 18] Chưa có ảnh: cũng chưa cho chọn
    if (_aiTrangThai == 'dang_xu_ly' || _image == null) return;
    final doiLoai = _selectedCategory != loai;
    setState(() {
      if (doiLoai) _traLoi = null; // loại khác thì câu hỏi khác, phải chọn lại
      _selectedCategory = loai;
      _loaiTuAI = tuAI;
    });
    _baoTienDo();
    // [PHIÊN 14B] Tự đổi sang loại khác loại AI nhận ra thì cảnh báo ngay
    if (!tuAI && doiLoai && _aiLoai != null && loai != _aiLoai && _daXacNhanLoai != loai) {
      _canhBaoSaiLoai(loai);
    }
  }

  // ================= VỊ TRÍ =================

  // Lấy vị trí GPS, rồi tự đổi ra tên địa chỉ
  Future<void> _getLocation() async {
    setState(() {
      _dangLayViTri = true;
      _loiViTri = '';
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _loiViTri = 'GPS đang tắt. Bật GPS hoặc chọn vị trí trên bản đồ';
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _loiViTri = 'Chưa cấp quyền vị trí. Bạn có thể chọn vị trí trên bản đồ';
        return;
      }

      // [PHIÊN 23] Chờ GPS tối đa 15 giây, quá thì dùng vị trí gần nhất máy đã biết
      final pos = await layViTriHienTai();
      if (pos == null) {
        _loiViTri = 'Chưa bắt được GPS. Ra chỗ thoáng rồi bấm lấy lại, hoặc chọn vị trí trên bản đồ';
        return;
      }
      // Chỉ cho phép "vị trí gần đúng" thì tọa độ lệch cả km: nhắc bật "vị trí chính xác"
      if (await chiChoViTriGanDung()) {
        _loiViTri = 'Bạn đang cho CityScan dùng vị trí gần đúng nên có thể lệch xa. '
            'Vào Cài đặt > Ứng dụng > CityScan > Quyền > Vị trí, bật "Dùng vị trí chính xác"';
      }
      final ten = await AddressService.timTenDiaChi(LatLng(pos.latitude, pos.longitude));
      _latitude = pos.latitude;
      _longitude = pos.longitude;
      _diaChi = ten ?? '';
      // [PHIÊN 7] Gửi vị trí lên server để nhận cảnh báo sự cố nguy hiểm ở gần (không chờ)
      ApiService.updateMyLocation(pos.latitude, pos.longitude);
    } catch (e) {
      _loiViTri = 'Không lấy được GPS. Bạn có thể chọn vị trí trên bản đồ';
    } finally {
      // Cập nhật giao diện 1 lần cho mọi trường hợp ở trên
      if (mounted) {
        setState(() => _dangLayViTri = false);
        _baoTienDo();
      }
    }
  }

  // [PHIÊN 3.5] Mở bản đồ để chọn / chỉnh vị trí
  Future<void> _chonTrenBanDo() async {
    final ketQua = await Navigator.push<ViTriDaChon>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          viTriBanDau: (_latitude != null && _longitude != null)
              ? LatLng(_latitude!, _longitude!)
              : null,
          diaChiBanDau: _diaChi,
        ),
      ),
    );
    if (ketQua == null) return; // bấm back thì giữ nguyên

    setState(() {
      _latitude = ketQua.toaDo.latitude;
      _longitude = ketQua.toaDo.longitude;
      _diaChi = ketQua.diaChi;
      _loiViTri = '';
    });
    _baoTienDo();
  }

  // ================= GỬI =================

  // Mô tả đã đủ chưa (chỉ tính khi mô tả bắt buộc)
  bool get _thieuMoTa => _batBuocMoTa && _descriptionController.text.trim().length < _moTaToiThieu;

  // Bước này đang bị đánh dấu thiếu (sau khi bấm Gửi) và vẫn chưa được bổ sung
  bool _dangLoi(String buoc) =>
      _buocLoi == buoc && (buoc == 'submitted' ? _thieuMoTa : !_xong(buoc));

  // Kiểm tra từng bước, thiếu bước nào thì báo và cuộn tới bước đó.
  // [PHIÊN 14B] Ảnh AI không nhận ra / chọn khác loại AI: phải mô tả và xác nhận cảnh báo
  // [PHIÊN 16] Thiếu bước nào: thanh báo nổi + khung bước đó viền cam và rung nhẹ
  Future<bool> _kiemTra() async {
    String? loi;
    String? buoc;
    if (_image == null) {
      loi = 'Thêm ảnh hiện trường để gửi báo cáo';
      buoc = 'photo';
    } else if (_aiTrangThai == 'dang_xu_ly') {
      loi = 'AI đang nhận diện ảnh, đợi vài giây rồi gửi';
      buoc = 'ai';
    } else if (_selectedCategory == null) {
      loi = 'Chọn loại sự cố';
      buoc = 'category';
    } else if (_canTraLoi && _traLoi == null) {
      loi = 'Trả lời câu hỏi: ${_cacCauHoi[_selectedCategory]!.hoi}';
      buoc = 'category';
    } else if (_latitude == null || _longitude == null) {
      loi = 'Chọn vị trí sự cố';
      buoc = 'location';
    } else if (_thieuMoTa) {
      loi =
          'Mô tả sự cố ít nhất $_moTaToiThieu ký tự vì ${_lyDoChoDuyet ?? 'AI chưa xác nhận ảnh'}';
      buoc = 'submitted';
    }
    if (loi != null) {
      setState(() {
        _message = '';
        _buocLoi = buoc;
        _lanLoi++;
      });
      hienThongBaoNhanh(context, loi, tieuDe: 'Còn thiếu thông tin', loai: LoaiThongBao.canhBao);
      _cuonToi(buoc!);
      return false;
    }
    setState(() {
      _message = '';
      _buocLoi = null;
    });

    // Chưa xác nhận các cảnh báo thì hỏi lại ngay lúc gửi
    // [PHIÊN 14D] Loại AI chưa học (nứt đường) thì AI không nhận ra là bình thường, không hỏi lại
    if (_aiTrangThai == 'no_detection' && !_daXacNhanAnh && _loaiAIHoTro) {
      if (!await _xacNhanGuiAnh()) return false;
    }
    if (_aiLoai != null && _selectedCategory != _aiLoai && _daXacNhanLoai != _selectedCategory) {
      if (!await _canhBaoSaiLoai(_selectedCategory!)) return false;
    }
    return mounted;
  }

  // Gửi phản ánh
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!await _kiemTra()) return;
    final tuDuyet = _seTuDuyet; // ghi lại trước khi xóa form

    setState(() {
      _loading = true;
      _message = '';
    });

    final result = await ApiService.createReport(
      categoryCode: _selectedCategory!,
      description: _descriptionController.text.trim(),
      latitude: _latitude!,
      longitude: _longitude!,
      addressText: _diaChi,
      imagePath: _image!.path,
      answer: _traLoi,
      sessionKey: _maPhien, // [PHIÊN 14B] server đánh dấu phiên này đã gửi (100%)
      aiResult: _aiKetQua, // [PHIÊN 22] kết quả AI chạy trên điện thoại
      imageId: await _anhTaiTruoc, // [PHIÊN 28]
    );
    if (!mounted) return;

    if (result['success'] == true) {
      // [PHIÊN 10] Xóa form để lần sau gửi báo cáo mới, rồi chuyển sang tab Lịch sử
      // [PHIÊN 14B] Bắt đầu phiên mới cho báo cáo sau. Vị trí giữ nguyên
      setState(() {
        _loading = false;
        _message = '';
        _buocLoi = null;
        _image = null;
        _anhTaiTruoc = null;
        _traLoi = null;
        _selectedCategory = null;
        _loaiTuAI = false;
        _aiTrangThai = null;
        _aiLoai = null;
        _aiTinCay = null;
        _aiThongBao = '';
        _aiLyDo = [];
        _aiKetQua = null;
        _daXacNhanAnh = false;
        _daXacNhanLoai = null;
        _descriptionController.clear();
        _maPhien = _taoMaPhien();
        _daBaoLanCuoi = '';
      });
      // [PHIÊN 16] Hộp báo thành công có dấu tích tự vẽ, đóng hộp thì sang tab Lịch sử
      await hienThanhCong(
        context,
        tieuDe: 'Đã gửi báo cáo',
        noiDung: tuDuyet
            ? 'AI nhận ra đúng sự cố nên báo cáo sẽ được duyệt trong giây lát.'
            : 'Báo cáo đang chờ kiểm duyệt viên duyệt. Kết quả sẽ có trong mục Thông báo.',
      );
      widget.onDaGui?.call();
      return;
    }
    setState(() {
      _loading = false;
      _message = '${result['message']}';
    });
    if (result['code'] == 'REPORT_LOCKED') _kiemTraKhoaGui(); // [PHIÊN 21]
    if (result['code'] == 'EMAIL_UNVERIFIED') _kiemTraKhoaGui(); // [PHIÊN 24] hiện khung nhắc xác minh
    hienThongBaoNhanh(context, _message, tieuDe: 'Chưa gửi được', loai: LoaiThongBao.loi);
  }

  // ================= GIAO DIỆN =================

  // [PHIÊN 14B] Thanh tiến độ ghim trên cùng: % hoàn thành + 5 bước (bấm để cuộn tới)
  // [PHIÊN 15] Thanh tiến độ vẽ như một đoạn đường: phần đã đi là mặt nhựa có vạch vàng
  // [PHIÊN 16] Thêm "xe" chạy theo đầu đoạn đường đã đi, % đếm lên, dấu tích bật ra khi xong bước
  Widget _thanhTienDo() {
    final pt = _phanTram;
    final tiepTheo = _buocTiepTheo;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.vien)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: pt.toDouble()),
                duration: Nhip.cham,
                curve: Nhip.ra,
                builder: (_, v, _) => Text(
                  '${v.round()}%',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                    letterSpacing: -0.6,
                    height: 1.1,
                    color: pt == 100 ? AppColors.tot : AppColors.chu,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: AnimatedSwitcher(
                    duration: Nhip.vua,
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                        child: c,
                      ),
                    ),
                    child: Text(
                      tiepTheo == null
                          ? 'Đã đủ thông tin'
                          : tiepTheo.$1 == 'submitted'
                          ? 'Bấm "Gửi phản ánh" để hoàn tất'
                          : 'Tiếp theo: ${tiepTheo.$3}',
                      key: ValueKey(tiepTheo?.$1),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: AppColors.chu2),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Đoạn đường chạy mượt từ % cũ tới % mới, đầu đoạn có "xe" chạy theo
          SizedBox(
            height: 24,
            child: LayoutBuilder(
              builder: (_, kt) => TweenAnimationBuilder<double>(
                tween: Tween(end: pt / 100),
                duration: Nhip.cham,
                curve: Nhip.ra,
                builder: (_, v, _) {
                  final rong = kt.maxWidth;
                  final dau = (rong * v).clamp(0.0, rong);
                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.centerLeft,
                    children: [
                      Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDDE3E9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      Container(
                        width: dau,
                        height: 12,
                        decoration: BoxDecoration(
                          color: AppColors.nhua,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        padding: const EdgeInsets.only(left: 4, right: 14),
                        alignment: Alignment.center,
                        child: dau < 30
                            ? null
                            : const SizedBox(
                                height: 2.5,
                                child: VachKeDuong(day: 2.5, dai: 9, cach: 6),
                              ),
                      ),
                      Positioned(
                        left: (dau - 12).clamp(0.0, rong - 24),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: pt == 100 ? AppColors.tot : AppColors.vang,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            pt == 100 ? Icons.check_rounded : Icons.navigation_rounded,
                            size: 13,
                            color: pt == 100 ? Colors.white : AppColors.nhua,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: _cacBuoc.map((b) {
              final xong = _xong(b.$1);
              final dangLam = tiepTheo?.$1 == b.$1;
              final mauBuoc = xong
                  ? AppColors.xanh
                  : dangLam
                  ? AppColors.chu
                  : AppColors.chu3;
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _cuonToi(b.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        AnimatedSwitcher(
                          duration: Nhip.vua,
                          transitionBuilder: (c, a) => ScaleTransition(
                            scale: CurvedAnimation(parent: a, curve: Nhip.nay),
                            child: c,
                          ),
                          child: Icon(
                            xong ? Icons.check_circle_rounded : b.$4,
                            key: ValueKey(xong),
                            size: 19,
                            color: mauBuoc,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedDefaultTextStyle(
                          duration: Nhip.vua,
                          style: TextStyle(
                            fontFamily: AppTheme.font,
                            fontSize: 11.5,
                            color: mauBuoc,
                            fontWeight: dangLam || xong ? FontWeight.w700 : FontWeight.w500,
                          ),
                          child: Text(b.$2),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // Khung cho 1 bước: số thứ tự, tên, dấu tích khi xong
  // [PHIÊN 16] Bước cần làm tiếp: viền xanh; bước còn thiếu khi bấm Gửi: viền cam + rung nhẹ
  Widget _khungBuoc(int so, String maBuoc, Widget noiDung, {Widget? phai}) {
    final b = _cacBuoc[so - 1];
    final xong = _xong(maBuoc);
    final loi = _dangLoi(maBuoc);
    final dangLam = !xong && _buocTiepTheo?.$1 == maBuoc;
    final mauVien = loi
        ? AppColors.cam
        : dangLam
        ? AppColors.xanh.withValues(alpha: 0.55)
        : AppColors.vien;

    Widget the = AnimatedContainer(
      duration: Nhip.vua,
      curve: Nhip.ra,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.boThe + 2),
        border: Border.all(color: mauVien, width: loi || dangLam ? 1.8 : 1),
        boxShadow: dangLam
            ? [
                BoxShadow(
                  color: AppColors.xanh.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : const [],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Số bước trong ô bo góc; xong thì thành dấu tích xanh (bật ra)
              AnimatedContainer(
                duration: Nhip.vua,
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: xong
                      ? AppColors.xanh
                      : loi
                      ? AppColors.cam
                      : dangLam
                      ? AppColors.nhua
                      : AppColors.nen,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AnimatedSwitcher(
                  duration: Nhip.vua,
                  transitionBuilder: (c, a) => ScaleTransition(
                    scale: CurvedAnimation(parent: a, curve: Nhip.nay),
                    child: c,
                  ),
                  child: xong
                      ? const Icon(
                          Icons.check_rounded,
                          key: ValueKey('xong'),
                          size: 18,
                          color: Colors.white,
                        )
                      : Text(
                          '$so',
                          key: const ValueKey('so'),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: loi || dangLam ? Colors.white : AppColors.chu2,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  b.$3,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16.5,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              ?phai,
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: Nhip.vua,
            curve: Nhip.ra,
            alignment: Alignment.topCenter,
            child: noiDung,
          ),
        ],
      ),
    );

    // Rung ngang 3 nhịp, nhỏ dần (mỗi lần bấm Gửi mà bước này còn thiếu)
    if (loi && !giamChuyenDong(context)) {
      the = TweenAnimationBuilder<double>(
        key: ValueKey('rung_$_lanLoi'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 520),
        builder: (_, v, c) =>
            Transform.translate(offset: Offset(sin(v * pi * 6) * 9 * (1 - v), 0), child: c),
        child: the,
      );
    }

    return Padding(
      key: _viTriBuoc[maBuoc],
      padding: const EdgeInsets.only(bottom: 12),
      child: XuatHien.thuTu(so - 1, child: the),
    );
  }

  // Nút có biểu tượng: nền nhựa đường, biểu tượng vàng (hành động chính trong bước)
  Widget _nutChinh(IconData icon, String chu, VoidCallback? onPressed) => NhanNhun(
    child: ElevatedButton.icon(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.nhua,
        foregroundColor: Colors.white,
        iconColor: AppColors.vang,
        minimumSize: const Size.fromHeight(48),
      ),
      icon: Icon(icon, size: 19),
      label: Text(chu),
    ),
  );

  Widget _nutPhu(IconData icon, String chu, VoidCallback? onPressed) => NhanNhun(
    child: OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      icon: Icon(icon, size: 19),
      label: Text(chu),
    ),
  );

  // Bước 1: ảnh
  // [PHIÊN 16] Chưa có ảnh: ô nét đứt mời chụp. Có ảnh: ảnh lớn + vạch quét khi AI đang xem
  Widget _buocAnh() {
    final dangQuet = _aiTrangThai == 'dang_xu_ly';
    return _khungBuoc(
      1,
      'photo',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSwitcher(
            duration: Nhip.vua,
            switchInCurve: Nhip.ra,
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: c),
            ),
            child: _image != null
                ? ClipRRect(
                    key: ValueKey(_image!.path),
                    borderRadius: BorderRadius.circular(AppTheme.boThe),
                    child: SizedBox(
                      height: 220,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(_image!, fit: BoxFit.cover),
                          if (dangQuet) ...[
                            Container(color: AppColors.nhua.withValues(alpha: 0.25)),
                            AnimatedBuilder(
                              animation: _quet,
                              builder: (_, _) => Align(
                                alignment: Alignment(
                                  0,
                                  -1 + 2 * Curves.easeInOut.transform(_quet.value),
                                ),
                                child: Container(
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: AppColors.vang,
                                    borderRadius: BorderRadius.circular(2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.vang.withValues(alpha: 0.7),
                                        blurRadius: 14,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          // Nhãn trạng thái AI ở góc dưới ảnh
                          Positioned(
                            left: 10,
                            bottom: 10,
                            child: AnimatedSwitcher(duration: Nhip.vua, child: _nhanTrenAnh()),
                          ),
                          // Nút đổi ảnh ở góc trên
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Material(
                              color: Colors.white,
                              shape: const StadiumBorder(),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: _showImageSourceMenu,
                                child: const Padding(
                                  padding: EdgeInsets.fromLTRB(10, 7, 12, 7),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.cached_rounded, size: 17, color: AppColors.nhua),
                                      SizedBox(width: 5),
                                      Text(
                                        'Đổi ảnh',
                                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : NhanNhun(
                    key: const ValueKey('chua_co_anh'),
                    child: Material(
                      color: AppColors.nen,
                      borderRadius: BorderRadius.circular(AppTheme.boThe),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppTheme.boThe),
                        onTap: _showImageSourceMenu,
                        child: VienNetDut(
                          bo: AppTheme.boThe,
                          mau: AppColors.chu3,
                          child: SizedBox(
                            height: 170,
                            width: double.infinity,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: AppColors.nhua,
                                    borderRadius: BorderRadius.circular(19),
                                  ),
                                  child: const Icon(
                                    Icons.add_a_photo_rounded,
                                    color: AppColors.vang,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Chạm để thêm ảnh',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Chụp rõ sự cố, đủ sáng, gần vừa đủ',
                                  style: TextStyle(color: AppColors.chu2, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          if (_image == null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _nutChinh(
                    Icons.photo_camera_rounded,
                    'Chụp ảnh',
                    () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _nutPhu(
                    Icons.photo_library_rounded,
                    'Thư viện',
                    () => _pickImage(ImageSource.gallery),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // Nhãn nhỏ góc dưới ảnh: AI đang xem / đã nhận ra / chưa nhận ra
  Widget _nhanTrenAnh() {
    final (String chu, IconData icon, Color mau) = switch (_aiTrangThai) {
      'dang_xu_ly' => ('AI đang xem ảnh...', Icons.auto_awesome_rounded, AppColors.nhua),
      'detected' => ('AI nhận ra: ${_ten(_aiLoai)}', Icons.auto_awesome_rounded, AppColors.ngoc),
      'no_detection' => ('AI chưa nhận ra sự cố', Icons.help_outline_rounded, AppColors.cam),
      _ => ('', Icons.circle, AppColors.nhua),
    };
    if (chu.isEmpty) return const SizedBox.shrink(key: ValueKey('trong'));
    return Container(
      key: ValueKey(chu),
      padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
      decoration: BoxDecoration(color: mau, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.vang),
          const SizedBox(width: 6),
          Text(
            chu,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  // Bước 2: AI nhận diện ảnh
  Widget _buocAI() {
    final Widget noiDung = switch (_aiTrangThai) {
      null => const Row(
        children: [
          OBieuTuong(Icons.auto_awesome_rounded, AppColors.chu3, size: 36),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Thêm ảnh để AI tự nhận diện loại sự cố',
              style: TextStyle(color: AppColors.chu2),
            ),
          ),
        ],
      ),
      'dang_xu_ly' => const Row(
        children: [
          VongLan(
            mau: AppColors.ngoc,
            size: 40,
            child: Icon(Icons.auto_awesome_rounded, color: AppColors.ngoc, size: 20),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'AI đang nhận diện ảnh, chỉ mất vài giây',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      'detected' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KhungThongBao(
            loai: LoaiThongBao.ai,
            tieuDe: 'AI nhận ra ${_ten(_aiLoai).toLowerCase()}',
            noiDungRieng: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_aiThongBao.isNotEmpty) Text(_aiThongBao),
                if (_aiTinCay != null) ...[const SizedBox(height: 8), _thanhTinCay(_aiTinCay!)],
                // [DF_06] Nhắc lại vấn đề của ảnh ngay trong thẻ (ảnh mờ, tối, lóa...)
                for (final lyDo in _aiLyDo) ...[
                  const SizedBox(height: 6),
                  Text(
                    lyDo,
                    style: const TextStyle(color: AppColors.nguy, fontWeight: FontWeight.w600),
                  ),
                ],
                if (_loaiTuAI && _selectedCategory == _aiLoai) ...[
                  const SizedBox(height: 6),
                  const Text('Đã điền sẵn loại sự cố ở bước 3, bạn đổi được nếu chưa đúng.'),
                ],
              ],
            ),
          ),
          if (_aiLoai != null && _selectedCategory != null && _selectedCategory != _aiLoai) ...[
            const SizedBox(height: 10),
            KhungThongBao(
              loai: LoaiThongBao.canhBao,
              tieuDe: 'Bạn chọn khác loại AI nhận ra',
              noiDung:
                  'Bạn chọn "${_ten(_selectedCategory)}" nhưng AI thấy "${_ten(_aiLoai)}". '
                  '${_daXacNhanLoai == _selectedCategory ? 'Bạn đã xác nhận giữ loại này.' : 'Có thể bạn chọn sai loại.'}',
              hanhDong: [
                TextButton.icon(
                  onPressed: () => _chonLoai(_aiLoai!, tuAI: true),
                  icon: Icon(kCategoryIcons[_aiLoai] ?? Icons.auto_awesome_rounded, size: 18),
                  label: Text('Dùng ${_ten(_aiLoai)}'),
                ),
              ],
            ),
          ],
        ],
      ),
      'no_detection' => KhungThongBao(
        loai: LoaiThongBao.canhBao,
        icon: Icons.image_search_rounded,
        tieuDe: _loaiAIHoTro
            ? 'AI chưa nhận ra sự cố'
            : 'AI chưa học loại "${_ten(_selectedCategory)}"',
        noiDungRieng: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_loaiAIHoTro)
              // [PHIÊN 14D] Chọn nứt đường: AI chưa học loại này nên không nhận ra là bình thường
              const Text('Báo cáo sẽ chờ kiểm duyệt viên duyệt. Hãy mô tả rõ vết nứt ở bước 5.')
            else ...[
              if (_aiThongBao.isNotEmpty) Text(_aiThongBao),
              // [PHIÊN 14B] Lý do vì sao AI không nhận ra
              ..._aiLyDo.map(
                (lyDo) => Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 7, right: 8),
                        child: SizedBox(
                          width: 5,
                          height: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: AppColors.cam, shape: BoxShape.circle),
                          ),
                        ),
                      ),
                      Expanded(child: Text(lyDo)),
                    ],
                  ),
                ),
              ),
              if (_daXacNhanAnh)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Bạn đã xác nhận vẫn gửi ảnh này.',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ],
        ),
        hanhDong: [
          if (_loaiAIHoTro)
            FilledButton.icon(
              onPressed: _showImageSourceMenu,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.cam,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              icon: const Icon(Icons.photo_camera_rounded, size: 18),
              label: const Text('Chụp lại'),
            ),
          if (_selectedCategory == null && !kAiCategories.contains('road_crack'))
            TextButton.icon(
              onPressed: () => _chonLoai('road_crack'),
              icon: Icon(kCategoryIcons['road_crack'], size: 18),
              label: const Text('Là vết nứt'),
            ),
          if (!_daXacNhanAnh && _loaiAIHoTro)
            TextButton(onPressed: _xacNhanGuiAnh, child: const Text('Vẫn gửi')),
        ],
      ),
      _ => KhungThongBao(
        loai: LoaiThongBao.thongTin,
        tieuDe: 'AI đang bận',
        noiDung: _aiThongBao.isEmpty ? 'Bạn vẫn gửi báo cáo bình thường.' : _aiThongBao,
      ),
    };

    return _khungBuoc(
      2,
      'ai',
      AnimatedSwitcher(
        duration: Nhip.vua,
        child: KeyedSubtree(key: ValueKey('ai_$_aiTrangThai'), child: noiDung),
      ),
    );
  }

  // Thanh độ tin cậy của AI: chạy từ 0 tới giá trị thật
  Widget _thanhTinCay(double tinCay) => Row(
    children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: tinCay.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 900),
            curve: Nhip.ra,
            builder: (_, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 7,
              color: AppColors.ngoc,
              backgroundColor: AppColors.ngoc.withValues(alpha: 0.15),
            ),
          ),
        ),
      ),
      const SizedBox(width: 10),
      SoChay(
        tinCay * 100,
        dinhDang: (v) => 'Tin cậy ${v.round()}%',
        kieu: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    ],
  );

  // Ô chọn loại sự cố (lưới 2 cột)
  Widget _oLoai(String ma, String ten, double rong) {
    final chon = _selectedCategory == ma;
    final aiGoiY = _aiLoai == ma;
    return NhanNhun(
      child: GestureDetector(
        onTap: () => _chonLoai(ma),
        child: AnimatedContainer(
          duration: Nhip.vua,
          curve: Nhip.ra,
          width: rong,
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: chon ? AppColors.xanhNhat : Colors.white,
            borderRadius: BorderRadius.circular(AppTheme.boO + 2),
            border: Border.all(
              color: chon ? AppColors.xanh : AppColors.vien,
              width: chon ? 2 : 1.2,
            ),
          ),
          child: Row(
            children: [
              // [DF_03] Dấu tích nằm trên góc biểu tượng, chừa hết bề ngang còn lại cho tên loại
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: Nhip.vua,
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: chon ? AppColors.xanh : AppColors.nen,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      kCategoryIcons[ma] ?? Icons.report,
                      size: 21,
                      color: chon ? Colors.white : AppColors.nhua,
                    ),
                  ),
                  Positioned(
                    right: -5,
                    top: -5,
                    child: AnimatedScale(
                      scale: chon ? 1 : 0,
                      duration: Nhip.vua,
                      curve: Nhip.nay,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Icon(Icons.check_circle_rounded, size: 18, color: AppColors.xanh),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // [DF_03] Máy hẹp hoặc để chữ to thì thu nhỏ vừa ô, không cắt chữ
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        ten,
                        maxLines: 1,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: chon ? AppColors.xanhDam : AppColors.chu,
                        ),
                      ),
                    ),
                    if (aiGoiY)
                      const Text(
                        'AI gợi ý',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ngoc,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Lựa chọn trả lời câu hỏi mức độ (viên thuốc có dấu tích khi chọn)
  Widget _oTraLoi(String ma, String chu) {
    final chon = _traLoi == ma;
    return NhanNhun(
      child: GestureDetector(
        onTap: () {
          setState(() => _traLoi = ma);
          _baoTienDo();
        },
        child: AnimatedContainer(
          duration: Nhip.vua,
          curve: Nhip.ra,
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: BoxDecoration(
            color: chon ? AppColors.nhua : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: chon ? AppColors.nhua : AppColors.vien, width: 1.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: Nhip.nhanh,
                child: Icon(
                  chon ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(chon),
                  size: 18,
                  color: chon ? AppColors.vang : AppColors.chu3,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                chu,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: chon ? Colors.white : AppColors.chu,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Bước 3: loại sự cố + câu hỏi mức độ
  // [PHIÊN 16] Lưới 4 ô bấm 1 chạm thay cho ô thả xuống; loại AI gợi ý có nhãn riêng
  // [PHIÊN 18] Thanh báo vì sao bước 3 đang khóa
  Widget _thanhKhoa({
    required Key key,
    required Color nen,
    required Color vien,
    required Color mauChu,
    required Widget bieuTuong,
    required String chu,
    Widget? nut,
  }) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
    decoration: BoxDecoration(
      color: nen,
      borderRadius: BorderRadius.circular(AppTheme.boO),
      border: Border.all(color: vien, width: 1.5),
    ),
    child: Row(
      children: [
        bieuTuong,
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            chu,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: mauChu),
          ),
        ),
        ?nut,
      ],
    ),
  );

  // [PHIÊN 17] Trong lúc AI đang quét ảnh thì khóa bước này: chờ AI xong mới chọn loại,
  // tránh người dùng chọn trước rồi bị AI ghi đè hoặc chọn lệch loại AI nhận ra
  Widget _buocLoai() {
    final cauHoi = _selectedCategory == null ? null : _cacCauHoi[_selectedCategory];
    final dangQuet = _aiTrangThai == 'dang_xu_ly';
    final chuaCoAnh = _image == null; // [PHIÊN 18] phải có ảnh mới cho chọn loại
    final khoa = chuaCoAnh || dangQuet;

    final noiDung = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (_, kt) {
            final rong = (kt.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: kCategoryNames.entries.map((e) => _oLoai(e.key, e.value, rong)).toList(),
            );
          },
        ),
        // [PHIÊN 11] Mô tả ngắn loại đang chọn để biết loại đó gồm những gì
        AnimatedSwitcher(
          duration: Nhip.vua,
          child: _selectedCategory == null
              ? const SizedBox(width: double.infinity, key: ValueKey('khong'))
              : Padding(
                  key: ValueKey('mo_ta_$_selectedCategory'),
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    kMoTaLoai[_selectedCategory] ?? '',
                    style: const TextStyle(fontSize: 13.5, color: AppColors.chu2, height: 1.45),
                  ),
                ),
        ),
        // [PHIÊN 4] Câu hỏi theo loại: bấm chọn 1 trong các lựa chọn
        if (cauHoi != null) ...[
          const SizedBox(height: 16),
          Text(cauHoi.hoi, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: cauHoi.luaChon.entries.map((e) => _oTraLoi(e.key, e.value)).toList(),
          ),
        ],
      ],
    );

    return _khungBuoc(
      3,
      'category',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Thanh báo khóa: hiện / ẩn mượt (chưa có ảnh / AI đang xem ảnh)
          AnimatedSize(
            duration: Nhip.vua,
            curve: Nhip.ra,
            child: !khoa
                ? const SizedBox(width: double.infinity)
                : AnimatedSwitcher(
                    duration: Nhip.vua,
                    child: chuaCoAnh
                        ? _thanhKhoa(
                            key: const ValueKey('khoa_anh'),
                            nen: AppColors.nen,
                            vien: AppColors.vien,
                            mauChu: AppColors.chu,
                            bieuTuong: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.nhua,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.add_a_photo_rounded,
                                size: 17,
                                color: AppColors.vang,
                              ),
                            ),
                            chu: 'Thêm ảnh hiện trường trước, rồi chọn loại sự cố',
                            nut: TextButton(
                              onPressed: _showImageSourceMenu,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              child: const Text('Thêm ảnh'),
                            ),
                          )
                        : _thanhKhoa(
                            key: const ValueKey('khoa_ai'),
                            nen: AppColors.ngocNhat,
                            vien: AppColors.ngoc.withValues(alpha: 0.4),
                            mauChu: const Color(0xFF0A5F57),
                            bieuTuong: const VongLan(
                              mau: AppColors.ngoc,
                              size: 34,
                              child: Icon(
                                Icons.lock_clock_rounded,
                                size: 17,
                                color: AppColors.ngoc,
                              ),
                            ),
                            chu: 'AI đang xem ảnh, chọn loại sau khi AI xong nhé',
                          ),
                  ),
          ),
          Stack(
            children: [
              AnimatedOpacity(
                duration: Nhip.vua,
                opacity: khoa ? 0.4 : 1,
                child: AbsorbPointer(absorbing: khoa, child: noiDung),
              ),
              // Bấm vào vùng đang khóa: chưa có ảnh thì mở chọn ảnh, AI đang xem thì nhắc chờ
              if (khoa)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: chuaCoAnh
                        ? () {
                            hienThongBaoNhanh(
                              context,
                              'Chụp hoặc chọn ảnh sự cố, AI sẽ gợi ý sẵn loại cho bạn.',
                              tieuDe: 'Cần ảnh hiện trường trước',
                              loai: LoaiThongBao.canhBao,
                            );
                            _cuonToi('photo');
                          }
                        : () => hienThongBaoNhanh(
                            context,
                            'AI sẽ điền sẵn loại sự cố trong vài giây, bạn đổi lại được nếu chưa đúng.',
                            tieuDe: 'Đợi AI xem ảnh xong',
                            loai: LoaiThongBao.ai,
                          ),
                  ),
                ),
            ],
          ),
        ],
      ),
      // [PHIÊN 11] Dấu ? cạnh tiêu đề: xem mỗi loại vấn đề gồm những gì
      phai: IconButton(
        icon: const Icon(Icons.help_outline_rounded, size: 21, color: AppColors.xanh),
        tooltip: 'Các loại vấn đề là gì?',
        visualDensity: VisualDensity.compact,
        onPressed: () => hienMoTaLoai(context),
      ),
    );
  }

  // [PHIÊN 3.5] Bước 4: tên địa chỉ + tọa độ + 2 cách chọn
  Widget _buocViTri() {
    final coViTri = _latitude != null && _longitude != null;

    return _khungBuoc(
      4,
      'location',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.nen,
              borderRadius: BorderRadius.circular(AppTheme.boO + 2),
            ),
            child: Row(
              children: [
                _dangLayViTri
                    ? const VongLan(
                        mau: AppColors.xanh,
                        size: 42,
                        child: Icon(Icons.my_location_rounded, color: AppColors.xanh, size: 20),
                      )
                    : Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: coViTri ? AppColors.nhua : Colors.white,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          Icons.location_on_rounded,
                          color: coViTri ? AppColors.vang : AppColors.chu3,
                          size: 23,
                        ),
                      ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Nhip.vua,
                    child: Column(
                      key: ValueKey('$_dangLayViTri$_latitude$_longitude'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _dangLayViTri
                              ? 'Đang lấy vị trí của bạn...'
                              : !coViTri
                              ? 'Chưa có vị trí'
                              : (_diaChi.isNotEmpty ? _diaChi : 'Không đọc được tên địa chỉ'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: coViTri || _dangLayViTri ? AppColors.chu : AppColors.chu3,
                            height: 1.35,
                          ),
                        ),
                        if (coViTri && !_dangLayViTri)
                          Text(
                            '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                            style: const TextStyle(color: AppColors.chu3, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_loiViTri.isNotEmpty)
            KhungThongBao(
              loai: LoaiThongBao.canhBao,
              icon: Icons.location_off_rounded,
              noiDung: _loiViTri,
              margin: const EdgeInsets.only(top: 10),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _nutPhu(
                  Icons.my_location_rounded,
                  'GPS hiện tại',
                  _dangLayViTri ? null : _getLocation,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _nutPhu(
                  Icons.map_rounded,
                  coViTri ? 'Chỉnh trên bản đồ' : 'Chọn trên bản đồ',
                  _chonTrenBanDo,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Bước 5: mô tả + gửi
  // [PHIÊN 16] Bỏ dòng "AI nhận diện đúng loại..." và dòng "Có thể bỏ trống".
  // Chỉ khi mô tả BẮT BUỘC mới có khung cảnh báo giải thích lý do
  Widget _buocGui() {
    final lyDo = _lyDoChoDuyet;
    final daGo = _descriptionController.text.trim().length;
    return _khungBuoc(
      5,
      'submitted',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_batBuocMoTa && lyDo != null)
            KhungThongBao(
              loai: LoaiThongBao.canhBao,
              icon: Icons.edit_note_rounded,
              tieuDe: 'Cần mô tả rõ sự cố',
              noiDung: 'Báo cáo sẽ chờ kiểm duyệt viên duyệt vì $lyDo.',
              margin: const EdgeInsets.only(bottom: 14),
            ),
          TextField(
            controller: _descriptionController,
            onChanged: (_) => setState(() {}), // cập nhật bộ đếm ký tự + khung báo thiếu
            decoration: InputDecoration(
              // [PHIÊN 14B] Chọn đúng loại AI nhận ra thì mô tả không bắt buộc
              labelText: _batBuocMoTa ? 'Mô tả sự cố' : 'Mô tả (không bắt buộc)',
              hintText: 'VD: ổ gà sát lề phải, trước hẻm 364/5',
              helperText: _batBuocMoTa
                  ? (daGo >= _moTaToiThieu
                        ? 'Đã đủ, cảm ơn bạn!'
                        : 'Cần ít nhất $_moTaToiThieu ký tự (đã gõ $daGo)')
                  : null,
              helperStyle: TextStyle(
                color: daGo >= _moTaToiThieu ? AppColors.tot : AppColors.chu2,
                fontWeight: FontWeight.w600,
              ),
              alignLabelWithHint: true,
            ),
            maxLines: 4,
            minLines: 3,
          ),
          const SizedBox(height: 16),
          if (_message.isNotEmpty)
            KhungThongBao(
              loai: LoaiThongBao.loi,
              tieuDe: 'Chưa gửi được',
              noiDung: _message,
              margin: const EdgeInsets.only(bottom: 12),
            ),
          // [PHIÊN 15] Nút gửi màu vàng vạch đường
          NhanNhun(
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.vang,
                foregroundColor: AppColors.nhua,
                disabledBackgroundColor: AppColors.vang.withValues(alpha: 0.6),
                disabledForegroundColor: AppColors.nhua,
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.font,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: AnimatedSwitcher(
                duration: Nhip.nhanh,
                child: _loading
                    ? const SizedBox(
                        key: ValueKey('dang_gui'),
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: AppColors.nhua, strokeWidth: 2.5),
                      )
                    : const Icon(Icons.send_rounded, key: ValueKey('gui')),
              ),
              label: Text(_loading ? 'Đang gửi...' : 'Gửi phản ánh'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // [PHIÊN 10] Chuông, lịch sử, bản đồ, đăng xuất đã chuyển xuống thanh tab dưới
      appBar: AppBar(
        title: const Text('Gửi báo cáo'),
        actions: const [HelpButton(manHinh: 'bao_cao')], // [PHIÊN 11]
      ),
      // [PHIÊN 21] Bị khóa quyền gửi báo cáo: hiện màn giải thích thay cho các bước
      // [PHIÊN 24] Chưa xác minh email: hiện màn yêu cầu xác minh thay cho các bước (không cho điền form)
      body: _khoaGui
          ? _manKhoaGui()
          : _emailChuaXacMinh.isNotEmpty
          ? _manXacMinhEmail()
          : Column(
              children: [
                _thanhTienDo(),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [_buocAnh(), _buocAI(), _buocLoai(), _buocViTri(), _buocGui()],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // [PHIÊN 24] Màn yêu cầu xác minh email: đăng ký bằng email mà chưa bấm link xác minh thì
  // chưa điền / gửi báo cáo được (chống tạo tài khoản rác). Các tab khác vẫn dùng bình thường
  Widget _manXacMinhEmail() => TheXacMinhEmail.trang(
    email: _emailChuaXacMinh,
    khiDaXacMinh: () => setState(() => _emailChuaXacMinh = ''),
  );

  // [PHIÊN 21] Màn khi bị khóa quyền gửi báo cáo: nói rõ vì sao, cái gì vẫn dùng được, cách mở khóa
  Widget _manKhoaGui() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
    children: [
      const XuatHien(
        child: Center(child: OBieuTuong(Icons.lock_person_rounded, AppColors.nguy, size: 76)),
      ),
      const SizedBox(height: 16),
      const Text(
        'Tạm khóa quyền gửi báo cáo',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
      ),
      const SizedBox(height: 6),
      Text(
        'Tài khoản có $_gioiHanViPham vi phạm trong 1 tháng vì lỗi cố ý '
        '(ảnh giả, spam, sai vị trí hoặc sai loại sự cố).',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.chu2, fontSize: 14),
      ),
      const SizedBox(height: 18),
      if (_lyDoKhoaGui.isNotEmpty) ...[
        KhungThongBao(loai: LoaiThongBao.loi, tieuDe: 'Lý do', noiDung: _lyDoKhoaGui),
        const SizedBox(height: 10),
      ],
      const KhungThongBao(
        loai: LoaiThongBao.thanhCong,
        icon: Icons.check_rounded,
        tieuDe: 'Bạn vẫn dùng được',
        noiDung:
            'Đăng nhập, xem bản đồ sự cố, nhận cảnh báo nguy hiểm gần bạn và gần nhà, '
            'xem lịch sử báo cáo, xác nhận "Vẫn còn / Đã hết".',
      ),
      const SizedBox(height: 10),
      // [PHIÊN 25] Yêu cầu kiểm tra lại (tối đa 2 lần mỗi lần bị khóa) thay cho "liên hệ Ban quản lý"
      // [PHIÊN 27] Nút dưới cùng do thẻ quyết định: "Yêu cầu kiểm tra lại" khi còn lượt, không thì "Tải lại"
      TheKiemTraLai(khiDuocMoKhoa: _kiemTraKhoaGui, khiTaiLai: _kiemTraKhoaGui),
    ],
  );
}
