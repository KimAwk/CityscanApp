import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../services/api_service.dart';
import '../services/address_service.dart';
import 'location_picker_screen.dart';
import '../app_constants.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../guide_content.dart';

// [PHIÊN 4] Câu hỏi theo từng loại sự cố
// Mã (bên trái) gửi lên server, PHẢI khớp với MUC_GOC trong backend/src/services/severityService.js
class _CauHoi {
  final String hoi;
  final Map<String, String> luaChon; // mã -> chữ hiển thị
  const _CauHoi(this.hoi, this.luaChon);
}

const Map<String, _CauHoi> _cacCauHoi = {
  'pothole': _CauHoi('Ổ gà nằm ở đâu?', {'le': 'Sát lề', 'giua_lan': 'Giữa làn xe chạy'}),
  'landslide': _CauHoi('Có chắn đường không?', {
    'khong_chan': 'Không chắn',
    'mot_phan': 'Chắn một phần',
    'chan_het': 'Chắn hết đường',
  }),
  'fallen_tree': _CauHoi('Cây đổ thế nào?', {
    'khong_chan': 'Không chắn đường',
    'chan_duong': 'Chắn đường',
    'vuong_dien': 'Vướng dây điện',
  }),
  // [PHIÊN 14D] Nứt đường (khớp THANG_TRA_LOI.crack ở backend/src/data/severityReference.js)
  'crack': _CauHoi('Vết nứt thế nào?', {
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

class _ReportScreenState extends State<ReportScreen> {
  final _descriptionController = TextEditingController();
  String? _selectedCategory; // [PHIÊN 14B] chưa chọn sẵn: người dùng chọn hoặc AI gợi ý
  File? _image;
  double? _latitude;
  double? _longitude;
  String _diaChi = ''; // [PHIÊN 3.5] tên địa chỉ, tự điền từ GPS hoặc bản đồ
  String? _traLoi; // [PHIÊN 4] mã câu trả lời đang chọn
  bool _dangLayViTri = false;
  bool _loading = false;
  String _message = '';

  // [PHIÊN 14B] Kết quả AI nhận diện ảnh: null (chưa có ảnh) | dang_xu_ly | detected | no_detection | error
  String? _aiTrangThai;
  String? _aiLoai;
  double? _aiTinCay;
  String _aiThongBao = '';
  bool _loaiTuAI = false; // loại đang chọn là do AI điền (người dùng chưa tự đổi)
  int _lanNhanDien = 0; // chọn ảnh liên tục: chỉ nhận kết quả của ảnh mới nhất
  List<String> _aiLyDo = []; // lý do AI không nhận ra sự cố (để giải thích cho người dùng)

  // [PHIÊN 14B] Cảnh báo vi phạm: báo cáo bị quản trị viên từ chối đủ 3 lần thì khóa tài khoản
  int? _soLanViPham; // số lần đã bị từ chối (server trả về khi AI xem ảnh)
  int _gioiHanViPham = 3;
  bool _daXacNhanAnh = false; // người dùng xác nhận vẫn gửi ảnh AI không nhận ra
  String? _daXacNhanLoai; // loại người dùng xác nhận vẫn chọn dù khác loại AI nhận ra

  // [PHIÊN 14B] Phiên điền phản ánh: mã ngẫu nhiên, báo tiến độ lên server
  String _maPhien = _taoMaPhien();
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
  }

  @override
  void dispose() {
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

  // Vì sao báo cáo phải chờ quản trị viên duyệt (null: AI sẽ tự duyệt hoặc chưa đủ thông tin)
  String? get _lyDoChoDuyet {
    if (_image == null || !_aiXong || _selectedCategory == null) return null;
    if (_seTuDuyet) return null;
    if (_aiTrangThai == 'error') return 'AI đang bận nên chưa xem được ảnh';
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
    final picked = await picker.pickImage(source: source);
    if (picked == null || !mounted) return;
    setState(() {
      _image = File(picked.path);
      _message = '';
    });
    _baoTienDo();
    _nhanDienAnh(_image!);
  }

  // [PHIÊN 14B] Gửi ảnh cho AI xem trước: AI trả về loại sự cố, app điền sẵn loại cho người dùng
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
    });

    final kq = await ApiService.previewAI(anh.path);
    if (!mounted || lan != _lanNhanDien) return;

    final trangThai = (kq['status'] ?? 'error').toString();
    final loai = kq['label']?.toString();
    setState(() {
      _aiTrangThai = trangThai;
      _aiThongBao = (kq['message'] ?? '').toString();
      _aiLoai = trangThai == 'detected' && kCategoryNames.containsKey(loai) ? loai : null;
      _aiTinCay = (kq['confidence'] as num?)?.toDouble();
      _aiLyDo = ((kq['reasons'] as List?) ?? []).map((e) => e.toString()).toList();
      if (kq['strikes'] != null) _soLanViPham = (kq['strikes'] as num).toInt();
      if (kq['strike_limit'] != null) _gioiHanViPham = (kq['strike_limit'] as num).toInt();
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
  }

  // ================= CẢNH BÁO =================

  String _ten(String? loai) => kCategoryNames[loai] ?? 'sự cố';

  // Hộp cảnh báo chung: trả về true (bấm nút đồng ý), false (bấm nút còn lại), null (bấm ra ngoài)
  Future<bool?> _hopCanhBao({
    required String tieuDe,
    required String noiDung,
    required String nutDongY,
    required String nutKhac,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: AppColors.cam, size: 40),
        title: Text(tieuDe, textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(noiDung, style: const TextStyle(height: 1.4)),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.nguyNhat,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.gpp_maybe, color: AppColors.nguy, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Báo cáo bị quản trị viên từ chối $_gioiHanViPham lần, '
                      'tài khoản sẽ bị khóa.'
                      '${_soLanViPham != null ? '\nBạn đã bị từ chối $_soLanViPham/$_gioiHanViPham lần.' : ''}',
                      style: const TextStyle(fontSize: 13, color: AppColors.nguy, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(nutKhac)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.cam,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(nutDongY),
          ),
        ],
      ),
    );
  }

  // [PHIÊN 14B] AI không nhận ra sự cố: báo lý do, mời chụp lại; bấm "Vẫn gửi" thì hỏi chắc chắn
  Future<void> _hoiChupLai() async {
    final chon = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.image_search, color: AppColors.cam, size: 40),
        title: const Text('AI chưa nhận dạng được sự cố', textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Có thể do:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ...(_aiLyDo.isEmpty ? [_aiThongBao] : _aiLyDo).map(
                (lyDo) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  '),
                      Expanded(child: Text(lyDo, style: const TextStyle(height: 1.35))),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Bạn nên chụp lại ảnh rõ, gần sự cố hơn để báo cáo được duyệt nhanh.',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          // [PHIÊN 14D] Ảnh vết nứt: AI chưa học loại này, chọn luôn loại Nứt đường
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'nut'),
            icon: Icon(kCategoryIcons['crack'], size: 18),
            label: const Text('Là vết nứt đường'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx, 'gui'), child: const Text('Vẫn gửi')),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, 'chup'),
            icon: const Icon(Icons.camera_alt, size: 18),
            label: const Text('Chụp lại'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (chon == 'chup') _showImageSourceMenu();
    if (chon == 'gui') await _xacNhanGuiAnh();
    if (chon == 'nut') _chonLoai('crack');
  }

  // Hỏi chắc chắn khi vẫn gửi ảnh AI không nhận ra. Trả về true nếu người dùng đồng ý
  Future<bool> _xacNhanGuiAnh() async {
    final dongY = await _hopCanhBao(
      tieuDe: 'Bạn có chắc chắn muốn gửi ảnh này?',
      noiDung:
          'AI chưa nhận ra sự cố trong ảnh nên báo cáo sẽ chờ quản trị viên duyệt, bạn cần '
          'mô tả rõ sự cố. Nếu ảnh gửi sai, báo cáo sẽ bị quản trị viên từ chối và tính 1 lần vi phạm.',
      nutDongY: 'Vẫn gửi',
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
          'AI nhận dạng ảnh là "${_ten(_aiLoai)}"$tinCay nhưng bạn chọn '
          '"${_ten(loaiChon)}". Báo cáo sẽ chờ quản trị viên duyệt và bạn cần mô tả rõ sự cố. '
          'Nếu chọn sai loại, báo cáo sẽ bị quản trị viên từ chối và tính 1 lần vi phạm.',
      nutDongY: 'Vẫn chọn ${_ten(loaiChon)}',
      nutKhac: 'Dùng ${_ten(_aiLoai)}',
    );
    if (!mounted) return false;
    if (dongY == true) {
      setState(() => _daXacNhanLoai = loaiChon);
      return true;
    }
    if (dongY == false && _aiLoai != null) _chonLoai(_aiLoai!, tuAI: true);
    return false;
  }

  // Menu chọn nguồn ảnh
  void _showImageSourceMenu() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Chụp ảnh'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Chọn từ thư viện'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _chonLoai(String loai, {bool tuAI = false}) {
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
      _message = '';
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _message = 'GPS đang tắt. Bật GPS hoặc chọn vị trí trên bản đồ';
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _message = 'Chưa cấp quyền vị trí. Bạn có thể chọn vị trí trên bản đồ';
        return;
      }

      final pos = await Geolocator.getCurrentPosition();
      final ten = await AddressService.timTenDiaChi(LatLng(pos.latitude, pos.longitude));
      _latitude = pos.latitude;
      _longitude = pos.longitude;
      _diaChi = ten ?? '';
      // [PHIÊN 7] Gửi vị trí lên server để nhận cảnh báo sự cố nguy hiểm ở gần (không chờ)
      ApiService.updateMyLocation(pos.latitude, pos.longitude);
    } catch (e) {
      _message = 'Không lấy được GPS. Bạn có thể chọn vị trí trên bản đồ';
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
      _message = '';
    });
    _baoTienDo();
  }

  // ================= GỬI =================

  // Kiểm tra từng bước, thiếu bước nào thì báo và cuộn tới bước đó.
  // [PHIÊN 14B] Ảnh AI không nhận ra / chọn khác loại AI: phải mô tả và xác nhận cảnh báo
  Future<bool> _kiemTra() async {
    String? loi;
    String? buoc;
    if (_image == null) {
      loi = 'Vui lòng thêm ảnh hiện trường';
      buoc = 'photo';
    } else if (_aiTrangThai == 'dang_xu_ly') {
      loi = 'AI đang nhận diện ảnh, vui lòng đợi vài giây';
      buoc = 'ai';
    } else if (_selectedCategory == null) {
      loi = 'Vui lòng chọn loại sự cố';
      buoc = 'category';
    } else if (_canTraLoi && _traLoi == null) {
      loi = 'Vui lòng trả lời: ${_cacCauHoi[_selectedCategory]!.hoi}';
      buoc = 'category';
    } else if (_latitude == null || _longitude == null) {
      loi = 'Vui lòng chọn vị trí sự cố';
      buoc = 'location';
    } else if (_batBuocMoTa && _descriptionController.text.trim().length < _moTaToiThieu) {
      loi =
          'Vui lòng mô tả sự cố (ít nhất $_moTaToiThieu ký tự) vì ${_lyDoChoDuyet ?? 'AI chưa xác nhận ảnh'}';
      buoc = 'submitted';
    }
    if (loi != null) {
      setState(() => _message = loi!);
      _cuonToi(buoc!);
      return false;
    }
    setState(() => _message = '');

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
    );
    if (!mounted) return;

    if (result['success'] == true) {
      // [PHIÊN 10] Xóa form để lần sau gửi báo cáo mới, rồi chuyển sang tab Lịch sử
      // [PHIÊN 14B] Bắt đầu phiên mới cho báo cáo sau. Vị trí giữ nguyên
      setState(() {
        _loading = false;
        _message = '';
        _image = null;
        _traLoi = null;
        _selectedCategory = null;
        _loaiTuAI = false;
        _aiTrangThai = null;
        _aiLoai = null;
        _aiTinCay = null;
        _aiThongBao = '';
        _aiLyDo = [];
        _daXacNhanAnh = false;
        _daXacNhanLoai = null;
        _descriptionController.clear();
        _maPhien = _taoMaPhien();
        _daBaoLanCuoi = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tuDuyet
                ? '✅ Hoàn thành 100%: đã gửi! AI nhận diện đúng nên sẽ tự duyệt báo cáo trong giây lát'
                : '✅ Hoàn thành 100%: đã gửi! Báo cáo đang chờ quản trị viên duyệt',
          ),
        ),
      );
      widget.onDaGui?.call();
      return;
    }
    setState(() {
      _loading = false;
      _message = '❌ ${result['message']}';
    });
  }

  // ================= GIAO DIỆN =================

  // [PHIÊN 14B] Thanh tiến độ ghim trên cùng: % hoàn thành + 5 bước (bấm để cuộn tới)
  // [PHIÊN 15] Thanh tiến độ vẽ như một đoạn đường: phần đã đi là mặt nhựa có vạch vàng
  Widget _thanhTienDo() {
    final pt = _phanTram;
    final tiepTheo = _buocTiepTheo;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.vien)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$pt%',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  letterSpacing: -0.5,
                  color: pt == 100 ? AppColors.tot : AppColors.chu,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    tiepTheo == null
                        ? 'Đã đủ thông tin'
                        : tiepTheo.$1 == 'submitted'
                        ? 'Bấm "Gửi phản ánh" để hoàn tất'
                        : 'Tiếp theo: ${tiepTheo.$3}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppColors.chu2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Đoạn đường chạy mượt từ % cũ tới % mới
          TweenAnimationBuilder<double>(
            tween: Tween(end: pt / 100),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOut,
            builder: (_, v, _) => Container(
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFFD9E0E6),
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: v.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.nhua,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  child: const SizedBox(height: 2.5, child: VachKeDuong(day: 2.5, dai: 9, cach: 6)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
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
                        Icon(xong ? Icons.check_circle_rounded : b.$4, size: 19, color: mauBuoc),
                        const SizedBox(height: 2),
                        Text(
                          b.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: mauBuoc,
                            fontWeight: dangLam || xong ? FontWeight.w700 : FontWeight.w500,
                          ),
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
  Widget _khungBuoc(int so, String maBuoc, Widget noiDung, {Widget? phai}) {
    final b = _cacBuoc[so - 1];
    final xong = _xong(maBuoc);
    return Padding(
      key: _viTriBuoc[maBuoc],
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Số bước trong ô bo góc; xong thì thành dấu tích xanh
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: xong ? AppColors.xanh : AppColors.nen,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: xong
                        ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                        : Text(
                            '$so',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.chu2,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      b.$3,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  ?phai,
                ],
              ),
              const SizedBox(height: 12),
              noiDung,
            ],
          ),
        ),
      ),
    );
  }

  // Bước 1: ảnh
  Widget _buocAnh() {
    return _khungBuoc(
      1,
      'photo',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_image != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.boO),
              child: Image.file(_image!, height: 200, fit: BoxFit.cover),
            )
          else
            // Bấm vào ô trống cũng mở chụp ảnh
            InkWell(
              borderRadius: BorderRadius.circular(AppTheme.boO),
              onTap: () => _pickImage(ImageSource.camera),
              child: Container(
                height: 132,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.nen,
                  borderRadius: BorderRadius.circular(AppTheme.boO),
                ),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OBieuTuong(Icons.add_a_photo_rounded, AppColors.nhua, size: 48),
                    SizedBox(height: 10),
                    Text(
                      'Chụp rõ sự cố, đủ sáng, gần vừa đủ',
                      style: TextStyle(color: AppColors.chu2, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt, size: 18),
                  label: Text(_image == null ? 'Chụp ảnh' : 'Chụp lại'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library, size: 18),
                  label: const Text('Thư viện'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Bước 2: AI nhận diện ảnh
  Widget _buocAI() {
    Widget hop(Color mau, IconData icon, String chu, {List<Widget> them = const []}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mau.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTheme.boO),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: mau),
              const SizedBox(width: 8),
              Expanded(child: Text(chu, style: const TextStyle(fontSize: 13))),
            ],
          ),
          ...them,
        ],
      ),
    );

    final Widget noiDung = switch (_aiTrangThai) {
      null => const Text(
        'Thêm ảnh để AI tự nhận diện loại sự cố',
        style: TextStyle(color: AppColors.chu3),
      ),
      'dang_xu_ly' => const Row(
        children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 10),
          Text('AI đang nhận diện ảnh...'),
        ],
      ),
      'detected' => hop(
        AppColors.tot,
        Icons.auto_awesome,
        _aiThongBao,
        them: [
          if (_aiLoai != null && _selectedCategory != null && _selectedCategory != _aiLoai) ...[
            const SizedBox(height: 6),
            Text(
              'Bạn đang chọn "${_ten(_selectedCategory)}" nhưng AI thấy "${_ten(_aiLoai)}". '
              '${_daXacNhanLoai == _selectedCategory ? 'Bạn đã xác nhận giữ loại này: nếu sai, '
                        'báo cáo bị từ chối sẽ tính 1 lần vi phạm.' : 'Có thể bạn chọn sai loại.'}',
              style: const TextStyle(fontSize: 12, color: AppColors.cam),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _chonLoai(_aiLoai!, tuAI: true),
                child: Text('Dùng loại AI gợi ý: ${_ten(_aiLoai)}'),
              ),
            ),
          ] else if (_loaiTuAI)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'AI đã điền sẵn loại sự cố, bạn có thể đổi ở bước 3 nếu chưa đúng',
                style: TextStyle(fontSize: 12, color: AppColors.chu2),
              ),
            ),
        ],
      ),
      'no_detection' => hop(
        AppColors.cam,
        Icons.image_search,
        _aiThongBao,
        them: [
          // [PHIÊN 14B] Lý do vì sao AI không nhận ra
          ..._aiLyDo.map(
            (lyDo) => Padding(
              padding: const EdgeInsets.only(top: 4, left: 28),
              child: Text('• $lyDo', style: const TextStyle(fontSize: 12, color: AppColors.chu)),
            ),
          ),
          if (!_loaiAIHoTro)
            // [PHIÊN 14D] Chọn nứt đường: AI chưa học loại này nên không nhận ra là bình thường
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 28),
              child: Text(
                'Bạn chọn "${_ten(_selectedCategory)}": AI chưa được huấn luyện nhận diện loại này, '
                'báo cáo sẽ chờ quản trị viên duyệt. Hãy mô tả rõ vết nứt ở bước 5.',
                style: const TextStyle(fontSize: 12, color: AppColors.chu2),
              ),
            )
          else if (_daXacNhanAnh)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 28),
              child: Text(
                'Bạn đã xác nhận vẫn gửi ảnh này: nếu sai, báo cáo bị từ chối sẽ tính 1 lần vi phạm.',
                style: TextStyle(fontSize: 12, color: AppColors.cam),
              ),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showImageSourceMenu,
                icon: const Icon(Icons.camera_alt, size: 18),
                label: const Text('Chụp lại'),
              ),
              if (_selectedCategory == null)
                TextButton.icon(
                  onPressed: () => _chonLoai('crack'),
                  icon: Icon(kCategoryIcons['crack'], size: 18),
                  label: const Text('Là vết nứt đường'),
                ),
              if (!_daXacNhanAnh && _loaiAIHoTro)
                TextButton(onPressed: _xacNhanGuiAnh, child: const Text('Vẫn gửi')),
            ],
          ),
        ],
      ),
      _ => hop(AppColors.chu2, Icons.info_outline, _aiThongBao),
    };

    return _khungBuoc(2, 'ai', noiDung);
  }

  // Bước 3: loại sự cố + câu hỏi mức độ
  Widget _buocLoai() {
    final cauHoi = _selectedCategory == null ? null : _cacCauHoi[_selectedCategory];

    return _khungBuoc(
      3,
      'category',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // [PHIÊN 11] DropdownMenu luôn mở danh sách BÊN DƯỚI ô chọn
          // [PHIÊN 14B] key theo loại đang chọn: AI điền loại thì ô chọn hiện đúng loại mới
          DropdownMenu<String>(
            key: ValueKey('loai_$_selectedCategory'),
            initialSelection: _selectedCategory,
            hintText: 'Chọn loại sự cố',
            expandedInsets: EdgeInsets.zero, // rộng hết chiều ngang
            requestFocusOnTap: false, // bấm là mở danh sách, không bật bàn phím
            leadingIcon: Icon(
              kCategoryIcons[_selectedCategory] ?? Icons.category,
              color: AppColors.chu2,
            ),
            dropdownMenuEntries: kCategoryNames.entries
                .map(
                  (e) => DropdownMenuEntry<String>(
                    value: e.key,
                    label: e.value,
                    leadingIcon: Icon(kCategoryIcons[e.key] ?? Icons.report, color: AppColors.chu2),
                  ),
                )
                .toList(),
            onSelected: (v) {
              if (v != null) _chonLoai(v);
            },
          ),
          if (_selectedCategory != null) ...[
            const SizedBox(height: 8),
            // [PHIÊN 11] Mô tả ngắn loại đang chọn để biết loại đó gồm những gì
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.xanhNhat,
                borderRadius: BorderRadius.circular(AppTheme.boO),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, size: 18, color: AppColors.xanh),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      kMoTaLoai[_selectedCategory] ?? '',
                      style: const TextStyle(fontSize: 13, color: AppColors.xanhDam, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // [PHIÊN 4] Câu hỏi theo loại: bấm chọn 1 trong các lựa chọn
          if (cauHoi != null) ...[
            const SizedBox(height: 14),
            Text(cauHoi.hoi, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: cauHoi.luaChon.entries.map((e) {
                return ChoiceChip(
                  label: Text(e.value),
                  selected: _traLoi == e.key,
                  onSelected: (_) {
                    setState(() => _traLoi = e.key);
                    _baoTienDo();
                  },
                );
              }).toList(),
            ),
          ],
        ],
      ),
      // [PHIÊN 11] Dấu ? cạnh tiêu đề: xem mỗi loại vấn đề gồm những gì
      phai: IconButton(
        icon: const Icon(Icons.help_outline_rounded, size: 20, color: AppColors.xanh),
        tooltip: 'Các loại vấn đề là gì?',
        visualDensity: VisualDensity.compact,
        onPressed: () => hienMoTaLoai(context),
      ),
    );
  }

  // [PHIÊN 3.5] Bước 4: tên địa chỉ + tọa độ + 2 cách chọn
  Widget _buocViTri() {
    final coViTri = _latitude != null && _longitude != null;

    Widget noiDung;
    if (_dangLayViTri) {
      noiDung = const Text('Đang lấy vị trí...');
    } else if (!coViTri) {
      noiDung = const Text('Chưa có vị trí', style: TextStyle(color: AppColors.chu3));
    } else {
      noiDung = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _diaChi.isNotEmpty ? _diaChi : 'Không đọc được tên địa chỉ',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
            style: const TextStyle(color: AppColors.chu3, fontSize: 12),
          ),
        ],
      );
    }

    return _khungBuoc(
      4,
      'location',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_on, color: coViTri ? AppColors.nguy : AppColors.chu3),
              const SizedBox(width: 8),
              Expanded(child: noiDung),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _dangLayViTri ? null : _getLocation,
                  icon: const Icon(Icons.my_location, size: 18),
                  label: const Text('GPS hiện tại'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _chonTrenBanDo,
                  icon: const Icon(Icons.edit_location_alt, size: 18),
                  label: Text(coViTri ? 'Chỉnh trên bản đồ' : 'Chọn trên bản đồ'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // [PHIÊN 14B] Báo trước báo cáo sẽ được AI tự duyệt hay chờ quản trị viên duyệt
  Widget _huongDuyet() {
    final lyDo = _lyDoChoDuyet;
    if (!_seTuDuyet && lyDo == null) return const SizedBox.shrink();
    final mau = _seTuDuyet ? AppColors.tot : AppColors.cam;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mau.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppTheme.boO),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_seTuDuyet ? Icons.verified : Icons.admin_panel_settings, size: 20, color: mau),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              _seTuDuyet
                  ? TextSpan(
                      children: [
                        TextSpan(
                          text:
                              'AI nhận diện đúng loại bạn chọn (${_ten(_aiLoai)}, '
                              '${((_aiTinCay ?? 0) * 100).round()}%): báo cáo sẽ được ',
                        ),
                        const TextSpan(
                          text: 'AI tự duyệt ngay',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const TextSpan(text: ' sau khi gửi. Mô tả không bắt buộc.'),
                      ],
                    )
                  : TextSpan(
                      children: [
                        const TextSpan(text: 'Báo cáo sẽ '),
                        const TextSpan(
                          text: 'chờ quản trị viên duyệt',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: ' vì $lyDo. Hãy mô tả rõ sự cố để được duyệt nhanh.'),
                      ],
                    ),
              style: const TextStyle(fontSize: 13.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // Bước 5: mô tả + gửi
  Widget _buocGui() {
    return _khungBuoc(
      5,
      'submitted',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _huongDuyet(),
          TextField(
            controller: _descriptionController,
            decoration: InputDecoration(
              // [PHIÊN 14B] Chọn đúng loại AI nhận ra thì mô tả không bắt buộc
              labelText: _batBuocMoTa ? 'Mô tả (bắt buộc)' : 'Mô tả (không bắt buộc)',
              hintText: 'VD: ổ gà sát lề phải, trước hẻm 364/5',
              helperText: _batBuocMoTa
                  ? 'Ít nhất $_moTaToiThieu ký tự: sự cố thế nào, ở chỗ nào, để quản trị viên xem xét'
                  : 'Có thể bỏ trống. Ghi thêm nếu muốn (VD: sự cố ở chỗ nào)',
              helperMaxLines: 2,
            ),
            maxLines: 3,
            minLines: 2,
          ),
          const SizedBox(height: 16),
          // [PHIÊN 15] Nút gửi màu vàng vạch đường, cùng màu nút Báo cáo ở thanh dưới
          ElevatedButton.icon(
            onPressed: _loading ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.vang,
              foregroundColor: AppColors.nhua,
              minimumSize: const Size.fromHeight(54),
              textStyle: const TextStyle(
                fontFamily: AppTheme.font,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            icon: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: AppColors.nhua, strokeWidth: 2.5),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(_loading ? 'Đang gửi...' : 'Gửi phản ánh'),
          ),
          if (_message.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_message, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
          ],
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
      body: Column(
        children: [
          _thanhTienDo(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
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
}
