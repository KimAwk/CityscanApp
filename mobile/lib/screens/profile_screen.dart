import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../app_constants.dart';
import '../app_navigator.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../services/danger_watcher.dart';
import '../widgets/help_button.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../widgets/the_xac_minh_email.dart'; // [PHIÊN 24]
import '../services/cap_nhat_app.dart'; // [PHIÊN 25]
import 'location_picker_screen.dart';

// [PHIÊN 9] MÀN TÀI KHOẢN: thông tin, thống kê, địa chỉ nhà, cảnh báo khi di chuyển
// [PHIÊN 12] Thêm ảnh đại diện, công tắc bật/tắt cảnh báo, bỏ nút xóa địa chỉ nhà
class ProfileScreen extends StatefulWidget {
  // [PHIÊN 11] Bấm "Xem lại hướng dẫn" -> màn khung chạy lại phần giới thiệu + hướng dẫn
  final VoidCallback? onXemHuongDan;
  const ProfileScreen({super.key, this.onXemHuongDan});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const List<int> _cacBanKinh = [1000, 2000, 5000]; // mét
  static const TextStyle _chuDam = TextStyle(fontSize: 16, fontWeight: FontWeight.bold);

  Map<String, dynamic>? _hoSo; // null = đang tải
  bool _loi = false;
  bool _dangLuu = false;
  bool _dangDoiAnh = false;      // [PHIÊN 12] đang gửi / xóa ảnh đại diện
  bool _dangDoiCanhBao = false;  // [PHIÊN 12] đang bật / tắt cảnh báo
  File? _anhTam; // [PHIÊN 12] ảnh vừa chọn trong máy, hiện ngay không chờ tải từ server

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final hoSo = await ApiService.getProfile();
    if (!mounted) return;
    setState(() {
      _hoSo = hoSo ?? {};
      _loi = hoSo == null;
    });
  }

  // [PHIÊN 16] Thanh thông báo chung: xanh lá khi thành công, đỏ khi lỗi
  void _bao(String noiDung, {bool ok = true}) {
    hienThongBaoNhanh(context, noiDung, loai: ok ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
  }

  Map<String, dynamic>? get _nha =>
      _hoSo?['home'] == null ? null : Map<String, dynamic>.from(_hoSo!['home']);

  String _ngay(dynamic iso) {
    final t = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  String _km(num met) => met < 1000
      ? '${(met / 10).round() * 10} m'
      : '${(met / 1000).toStringAsFixed(met % 1000 == 0 ? 0 : 1)} km';

  // ---------- [PHIÊN 12] Ảnh đại diện ----------
  Future<void> _chonAnhDaiDien() async {
    final coAnh = (_hoSo?['avatar_url'] ?? '').toString().isNotEmpty;
    final chon = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true, // [PHIÊN 15]
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(ctx, 'thu_vien'),
            ),
            if (coAnh)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.nguy),
                title: const Text('Xóa ảnh đại diện', style: TextStyle(color: AppColors.nguy)),
                onTap: () => Navigator.pop(ctx, 'xoa'),
              ),
          ],
        ),
      ),
    );
    if (chon == null) return;

    setState(() => _dangDoiAnh = true);
    try {
      Map<String, dynamic> kq;
      File? anhMoi;

      if (chon == 'xoa') {
        kq = await ApiService.deleteAvatar();
      } else {
        // Thu nhỏ còn tối đa 512 px trước khi gửi: ảnh đại diện không cần to, gửi nhanh hơn
        final anh = await ImagePicker().pickImage(
          source: chon == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 85,
        );
        if (anh == null) return; // bấm hủy: khối finally bên dưới vẫn tắt vòng xoay
        anhMoi = File(anh.path);
        kq = await ApiService.uploadAvatar(anh.path);
      }
      if (!mounted) return;

      _bao(kq['message'], ok: kq['success'] == true);
      if (kq['success'] == true) {
        // Cập nhật ngay trên màn hình, không cần tải lại cả trang
        setState(() {
          _anhTam = anhMoi; // xóa ảnh thì anhMoi = null -> quay về chữ cái đầu
          _hoSo!['avatar_url'] = (kq['avatar_url'] ?? '').toString();
        });
      }
    } catch (e) {
      // VD: máy ảo không có camera, chưa cấp quyền camera
      if (mounted) _bao('Không lấy được ảnh: $e', ok: false);
    } finally {
      // Dù thành công, lỗi hay bấm hủy đều tắt vòng xoay
      if (mounted) setState(() => _dangDoiAnh = false);
    }
  }

  // ---------- Sửa họ tên ----------
  Future<void> _suaTen() async {
    final controller = TextEditingController(text: (_hoSo?['full_name'] ?? '').toString());
    final tenMoi = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sửa họ tên'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Họ và tên'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (tenMoi == null || tenMoi.isEmpty) return;

    final kq = await ApiService.updateFullName(tenMoi);
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) {
      ApiService.me(); // cập nhật tên đã lưu trong máy
      _tai();
    }
  }

  // ---------- [PHIÊN 27] Thông tin cá nhân: tên đăng nhập, ngày sinh, mật khẩu ----------
  DateTime? get _ngaySinh => DateTime.tryParse('${_hoSo?['birth_date'] ?? ''}')?.toLocal();
  DateTime? get _ngayDuocDoiTen => DateTime.tryParse('${_hoSo?['username_next_change_at'] ?? ''}')?.toLocal();
  bool get _laGoogle => '${_hoSo?['auth_provider'] ?? 'password'}' == 'google';

  static String _haiSo(int n) => n.toString().padLeft(2, '0');
  static String _ddmmyyyy(DateTime t) => '${_haiSo(t.day)}/${_haiSo(t.month)}/${t.year}';

  Future<void> _doiTenDangNhap() async {
    final hen = _ngayDuocDoiTen;
    if (hen != null) {
      _bao('Tên đăng nhập chỉ đổi được 3 tháng 1 lần. Bạn đổi lại được từ ngày ${_ddmmyyyy(hen)}', ok: false);
      return;
    }
    final o = TextEditingController(text: '${_hoSo?['username'] ?? ''}');
    final moi = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên đăng nhập'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: o,
              autofocus: true,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Tên đăng nhập mới',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
            const SizedBox(height: 10),
            const Text(
              '3-30 ký tự: chữ không dấu, số, dấu chấm hoặc gạch dưới. Không trùng tài khoản khác. '
              'Sau khi đổi, 3 tháng sau mới đổi lại được.',
              style: TextStyle(fontSize: 13, color: AppColors.chu2, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, o.text.trim()), child: const Text('Đổi')),
        ],
      ),
    );
    o.dispose();
    if (moi == null || moi.isEmpty || moi == _hoSo?['username'] || !mounted) return;
    final kq = await ApiService.changeUsername(moi);
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) {
      ApiService.me(); // cập nhật tên đăng nhập đã lưu trong máy
      _tai();
    }
  }

  Future<void> _chonNgaySinh() async {
    final nay = DateTime.now();
    final chon = await showDatePicker(
      context: context,
      initialDate: _ngaySinh ?? DateTime(nay.year - 20, 1, 1),
      firstDate: DateTime(1900),
      lastDate: nay,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Chọn ngày sinh',
      locale: const Locale('vi'),
    );
    if (chon == null || !mounted) return;
    final kq = await ApiService.updateBirthDate('${chon.year}-${_haiSo(chon.month)}-${_haiSo(chon.day)}');
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) _tai();
  }

  Future<void> _doiMatKhau() async {
    final cu = TextEditingController();
    final moi = TextEditingController();
    final lai = TextEditingController();
    String? loi;
    var an = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, capNhat) {
          void gui() {
            if (!_laGoogle && cu.text.isEmpty) {
              capNhat(() => loi = 'Nhập mật khẩu hiện tại');
            } else if (moi.text.length < 6) {
              capNhat(() => loi = 'Mật khẩu mới phải có ít nhất 6 ký tự');
            } else if (moi.text != lai.text) {
              capNhat(() => loi = 'Nhập lại mật khẩu mới chưa khớp');
            } else {
              Navigator.pop(ctx, true);
            }
          }

          InputDecoration kieu(String nhan) => InputDecoration(
                labelText: nhan,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: an ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(an ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => capNhat(() => an = !an),
                ),
              );
          return AlertDialog(
            title: Text(_laGoogle ? 'Đặt mật khẩu' : 'Đổi mật khẩu'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_laGoogle)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Tài khoản đăng ký bằng Google. Đặt mật khẩu để đăng nhập được bằng tên đăng nhập.',
                        style: TextStyle(fontSize: 13, color: AppColors.chu2, height: 1.4),
                      ),
                    )
                  else ...[
                    TextField(controller: cu, obscureText: an, autofocus: true, decoration: kieu('Mật khẩu hiện tại')),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: moi, obscureText: an, decoration: kieu('Mật khẩu mới (ít nhất 6 ký tự)')),
                  const SizedBox(height: 10),
                  TextField(
                    controller: lai,
                    obscureText: an,
                    decoration: kieu('Nhập lại mật khẩu mới'),
                    onSubmitted: (_) => gui(),
                  ),
                  if (loi != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(loi!, style: const TextStyle(color: AppColors.nguy, fontSize: 13)),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
              ElevatedButton(onPressed: gui, child: const Text('Lưu')),
            ],
          );
        },
      ),
    );
    final matKhauCu = cu.text, matKhauMoi = moi.text;
    cu.dispose();
    moi.dispose();
    lai.dispose();
    if (ok != true || !mounted) return;
    final kq = await ApiService.changePassword(matKhauCu, matKhauMoi);
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) _tai();
  }

  Widget _theThongTinCaNhan() {
    final ten = '${_hoSo!['full_name'] ?? ''}';
    final hen = _ngayDuocDoiTen;
    final ngaySinh = _ngaySinh;
    Widget dong(IconData icon, String tieuDe, String giaTri, VoidCallback onTap, {String? ghiChu}) => ListTile(
          leading: OBieuTuong(icon, AppColors.xanh, size: 38),
          title: Text(tieuDe, style: const TextStyle(fontSize: 13, color: AppColors.chu2)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(giaTri,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppColors.chu)),
              if (ghiChu != null)
                Text(ghiChu, style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );
    return Card(
      child: Column(
        children: [
          dong(Icons.badge_outlined, 'Họ và tên', ten.isEmpty ? 'Chưa cập nhật' : ten, _suaTen),
          const Divider(indent: 66),
          dong(
            Icons.alternate_email_rounded,
            'Tên đăng nhập',
            '@${_hoSo!['username'] ?? ''}',
            _doiTenDangNhap,
            ghiChu: hen == null ? 'Đổi được 3 tháng 1 lần' : 'Đổi lại được từ ngày ${_ddmmyyyy(hen)}',
          ),
          const Divider(indent: 66),
          dong(Icons.cake_outlined, 'Ngày sinh', ngaySinh == null ? 'Chưa cập nhật' : _ddmmyyyy(ngaySinh),
              _chonNgaySinh),
          const Divider(indent: 66),
          dong(
            Icons.password_rounded,
            'Mật khẩu',
            _laGoogle ? 'Chưa đặt (đăng nhập bằng Google)' : '••••••••',
            _doiMatKhau,
            ghiChu: _laGoogle ? 'Bấm để đặt mật khẩu' : 'Bấm để đổi mật khẩu',
          ),
        ],
      ),
    );
  }

  // ---------- Địa chỉ nhà ----------
  Future<void> _chonNha() async {
    final nha = _nha;
    LatLng? batDau;
    if (nha != null) {
      batDau = LatLng((nha['latitude'] as num).toDouble(), (nha['longitude'] as num).toDouble());
    } else {
      // Chưa có nhà thì mở bản đồ ở vị trí GPS gần nhất (nếu có quyền)
      try {
        final p = await Geolocator.getLastKnownPosition();
        if (p != null) batDau = LatLng(p.latitude, p.longitude);
      } catch (_) {}
    }
    if (!mounted) return;

    final chon = await Navigator.push<ViTriDaChon>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          viTriBanDau: batDau,
          diaChiBanDau: (nha?['address_text'] ?? '').toString(),
          tieuDe: 'Chọn địa chỉ nhà',
          huongDan: 'Kéo bản đồ cho mũi pin chỉ đúng nhà bạn',
        ),
      ),
    );
    if (chon == null) return;

    await _luuNha(
      chon.toaDo.latitude,
      chon.toaDo.longitude,
      chon.diaChi,
      (nha?['alert_radius'] as num?)?.toInt() ?? 1000,
    );
  }

  Future<void> _luuNha(double lat, double lng, String diaChi, int banKinh) async {
    setState(() => _dangLuu = true);
    final kq = await ApiService.saveHome(lat, lng, diaChi, banKinh);
    if (!mounted) return;
    setState(() => _dangLuu = false);
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) _tai();
  }

  Future<void> _doiBanKinh(int banKinh) async {
    final nha = _nha;
    if (nha == null || (nha['alert_radius'] as num?)?.toInt() == banKinh) return;
    await _luuNha(
      (nha['latitude'] as num).toDouble(),
      (nha['longitude'] as num).toDouble(),
      (nha['address_text'] ?? '').toString(),
      banKinh,
    );
  }

  // ---------- [PHIÊN 12] Bật / tắt cảnh báo khi di chuyển ----------
  Future<void> _doiCanhBaoDiDuong(bool bat) async {
    setState(() => _dangDoiCanhBao = true);
    var ok = true;
    if (bat) {
      ok = await DangerWatcher.xinQuyenVaBatDau();
    } else {
      await DangerWatcher.tatTheoNguoiDung();
    }
    if (!mounted) return;
    setState(() => _dangDoiCanhBao = false);
    _bao(!bat
        ? 'Đã tắt cảnh báo khi di chuyển'
        : ok
            ? 'Đã bật cảnh báo khi di chuyển'
            : 'Cần cấp quyền vị trí để bật cảnh báo',
        ok: !bat || ok);
  }

  // [PHIÊN 25] Kiểm tra cập nhật thủ công
  bool _dangKiemTraCapNhat = false;
  Future<void> _kiemTraCapNhat() async {
    setState(() => _dangKiemTraCapNhat = true);
    final coBanMoi = await CapNhatApp.kiemTraThuCong(context);
    if (!mounted) return;
    setState(() => _dangKiemTraCapNhat = false);
    if (coBanMoi == false) {
      hienThongBaoNhanh(context, 'Bạn đang dùng phiên bản mới nhất', loai: LoaiThongBao.thanhCong);
    } else if (coBanMoi == null) {
      // [PHIÊN 26] Không báo nhầm "mới nhất" khi mất mạng / GitHub tạm chặn
      hienThongBaoNhanh(context, 'Chưa kiểm tra được bản mới, thử lại sau ít phút',
          loai: LoaiThongBao.canhBao);
    }
  }

  // ---------- Đăng xuất ----------
  Future<void> _dangXuat() async {
    // [PHIÊN 16] Hộp hỏi chung kiểu biển báo
    final dongY = await hienHopThoai<bool>(
      context,
      loai: LoaiThongBao.loi,
      icon: Icons.logout_rounded,
      tieuDe: 'Đăng xuất khỏi CityScan?',
      noiDung: 'Bạn sẽ không nhận cảnh báo sự cố khi đang di chuyển cho tới lần đăng nhập sau.',
      nut: const [
        NutHopThoai('Đăng xuất', true, chinh: true, icon: Icons.logout_rounded),
        NutHopThoai('Ở lại', false),
      ],
    );
    if (dongY != true) return;
    DangerWatcher.dung();
    AppNavigator.logout(message: 'Đã đăng xuất');
  }

  // ================= GIAO DIỆN =================
  // [PHIÊN 15] Bố cục mới: thẻ nhựa đường trên cùng (ảnh, tên, quyền, 2 con số, vạch kẻ vàng),
  // bên dưới là các nhóm cài đặt dạng thẻ trắng có tiêu đề nhỏ

  // [PHIÊN 12] Ảnh đại diện: có ảnh thì hiện ảnh, chưa có thì chữ cái đầu. Bấm vào để đổi
  Widget _anhDaiDien(String hienThi) {
    final url = (_hoSo!['avatar_url'] ?? '').toString();
    return Semantics(
      button: true,
      label: 'Đổi ảnh đại diện',
      child: GestureDetector(
        // [PHIÊN 27] Bản web không đổi ảnh đại diện (chọn ảnh từ máy dùng File của điện thoại)
        onTap: _dangDoiAnh || kIsWeb ? null : _chonAnhDaiDien,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Vòng vàng quanh ảnh như viền biển báo
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: AppColors.vang, shape: BoxShape.circle),
              child: CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.nhua2,
                // Vừa chọn ảnh thì hiện ngay ảnh trong máy; không thì tải ảnh từ server
                backgroundImage: _anhTam != null
                    ? FileImage(_anhTam!)
                    : url.isEmpty
                        ? null
                        : NetworkImage(AppConfig.imageUrl(url)),
                child: _dangDoiAnh
                    ? const CircularProgressIndicator(color: Colors.white)
                    : (_anhTam == null && url.isEmpty)
                        ? Text(
                            hienThi.isEmpty ? '?' : hienThi[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          )
                        : null,
              ),
            ),
            // Biểu tượng máy ảnh nhỏ ở góc: gợi ý bấm vào để đổi ảnh
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.nhua, width: 2),
                ),
                child: const Icon(Icons.photo_camera_rounded, size: 14, color: AppColors.nhua),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Ô số trên thẻ tối
  Widget _oSo(String nhan, dynamic so, Color mauSo) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: AppColors.nhua2,
            borderRadius: BorderRadius.circular(AppTheme.boO),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoChay(
                (so as num?) ?? 0,
                kieu: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: mauSo,
                ),
              ),
              Text(nhan, style: const TextStyle(fontSize: 13, color: Color(0xFFB7C2CC))),
            ],
          ),
        ),
      );

  Widget _theThongTin() {
    final ten = (_hoSo!['full_name'] ?? '').toString();
    final username = (_hoSo!['username'] ?? '').toString();
    final hienThi = ten.isNotEmpty ? ten : username;
    // [PHIÊN 21] 4 vai trò: Người dân, Kiểm duyệt viên, Nhân viên hiện trường, Ban quản lý
    final role = chuanHoaRole(_hoSo!['role']?.toString());
    final iconQuyen = role == 'citizen' ? Icons.person_rounded : (kRoleIcons[role] ?? Icons.person_rounded);
    final ngayThamGia = _ngay(_hoSo!['created_at']);
    final tk = _hoSo!['stats'] ?? {};

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: AppColors.nhua,
        borderRadius: BorderRadius.circular(AppTheme.boBang),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 8, 0),
            child: Row(
              children: [
                _anhDaiDien(hienThi),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hienThi,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: Colors.white,
                        ),
                      ),
                      Text('@$username', style: const TextStyle(color: Color(0xFFB7C2CC))),
                      // [PHIÊN 24] Email + đã xác minh chưa
                      if ((_hoSo!['email'] ?? '').toString().isNotEmpty)
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${_hoSo!['email']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFB7C2CC), fontSize: 13),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              _hoSo!['email_verified'] == true
                                  ? Icons.verified_rounded
                                  : Icons.error_outline_rounded,
                              size: 15,
                              color: _hoSo!['email_verified'] == true
                                  ? const Color(0xFF7BD88F)
                                  : AppColors.vang,
                            ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.vang,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(iconQuyen, size: 14, color: AppColors.nhua),
                            const SizedBox(width: 4),
                            Text(
                              kRoleNames[role] ?? 'Người dân',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.nhua,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_rounded, color: Colors.white),
                  tooltip: 'Sửa họ tên',
                  onPressed: _suaTen,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _oSo('Báo cáo đã gửi', tk['total_reports'], Colors.white),
                const SizedBox(width: 10),
                _oSo('Được duyệt', tk['confirmed_reports'], AppColors.vang),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (ngayThamGia.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Text(
                'Tham gia CityScan từ $ngayThamGia',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF8E9BA7)),
              ),
            ),
          // Vạch kẻ đường chạy ngang đáy thẻ
          const SizedBox(height: 4, child: VachKeDuong(day: 4, dai: 22, cach: 14)),
        ],
      ),
    );
  }

  // Tiêu đề nhỏ phía trên mỗi nhóm
  Widget _tieuDeNhom(String chu) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 18, 6, 4),
        child: Text(
          chu,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.chu2),
        ),
      );

  Widget _theNha() {
    final nha = _nha;
    final diaChi = (nha?['address_text'] ?? '').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const OBieuTuong(Icons.home_rounded, AppColors.xanh, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Địa chỉ nhà', style: _chuDam),
                      const SizedBox(height: 2),
                      Text(
                        nha == null
                            ? 'Đặt địa chỉ để nhận cảnh báo khi có sự cố mức Cao hoặc '
                                'Nguy hiểm gần nhà bạn.'
                            : (diaChi.isEmpty ? 'Vị trí đã chọn trên bản đồ' : diaChi),
                        style: TextStyle(
                          color: nha == null ? AppColors.chu2 : AppColors.chu,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (nha == null)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _dangLuu ? null : _chonNha,
                  icon: const Icon(Icons.add_location_alt_rounded),
                  label: const Text('Đặt địa chỉ nhà'),
                ),
              )
            else ...[
              const Text(
                'Báo khi có sự cố trong bán kính',
                style: TextStyle(fontSize: 13, color: AppColors.chu2),
              ),
              const SizedBox(height: 8),
              // [PHIÊN 15] Nút phân đoạn thay cho 3 chip rời
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: _cacBanKinh
                      .map((bk) => ButtonSegment<int>(value: bk, label: Text(_km(bk))))
                      .toList(),
                  // Bán kính lạ (không thuộc 3 mức) thì không tô nút nào
                  emptySelectionAllowed: true,
                  selected: {
                    if (_cacBanKinh.contains((nha['alert_radius'] as num?)?.toInt() ?? 1000))
                      (nha['alert_radius'] as num?)?.toInt() ?? 1000,
                  },
                  onSelectionChanged: _dangLuu
                      ? null
                      : (chon) {
                          if (chon.isNotEmpty) _doiBanKinh(chon.first);
                        },
                ),
              ),
              const SizedBox(height: 10),
              // [PHIÊN 12] Bỏ nút Xóa, chỉ giữ Đổi địa chỉ (rộng hết khung)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _dangLuu ? null : _chonNha,
                  icon: const Icon(Icons.edit_location_alt_rounded),
                  label: const Text('Đổi địa chỉ'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _theSuCoQuanhNha() {
    final ds = (_hoSo!['dangers_near_home'] as List?) ?? [];
    final banKinh = (_nha!['alert_radius'] as num?)?.toInt() ?? 1000;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sự cố quanh nhà trong ${_km(banKinh)}', style: _chuDam),
            const SizedBox(height: 8),
            if (ds.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: AppColors.totNhat,
                  borderRadius: BorderRadius.circular(AppTheme.boO),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_rounded, color: AppColors.tot, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Quanh nhà không có sự cố mức Cao hoặc Nguy hiểm nào',
                        style: TextStyle(color: Color(0xFF136B42), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...ds.map((d) {
                final muc = d['severity'];
                final mau = kSeverityColors[muc] ?? AppColors.chu3;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      OBieuTuong(kCategoryIcons[d['category_code']] ?? Icons.report, mau),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              kCategoryNames[d['category_code']] ?? 'Sự cố',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Cách nhà ${_km(d['distance_m'] as num)}',
                              style: const TextStyle(fontSize: 13, color: AppColors.chu2),
                            ),
                          ],
                        ),
                      ),
                      NhanTrangThai(kSeverityNames[muc] ?? '$muc', mau),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  // [PHIÊN 12] Công tắc bật / tắt cảnh báo khi di chuyển
  Widget _theDiDuong() {
    final dangBat = DangerWatcher.dangChay;
    return Card(
      child: SwitchListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        secondary: OBieuTuong(
          Icons.two_wheeler_rounded,
          dangBat ? AppColors.tot : AppColors.chu3,
          size: 42,
        ),
        title: const Text('Cảnh báo khi đang di chuyển'),
        subtitle: const Text(
            'Báo sự cố mức Nguy hiểm trong 2 km quanh bạn khi app đang mở'),
        value: dangBat,
        onChanged: _dangDoiCanhBao ? null : _doiCanhBaoDiDuong,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản'),
        actions: const [HelpButton(manHinh: 'tai_khoan')], // [PHIÊN 11]
      ),
      body: _hoSo == null
          ? const Center(
              child: VongLan(
                mau: AppColors.xanh,
                size: 72,
                child: Icon(Icons.person_rounded, color: AppColors.xanh, size: 30),
              ),
            )
          : RefreshIndicator(
              onRefresh: _tai,
              child: _loi
                  ? ListView(
                      padding: const EdgeInsets.all(32),
                      children: const [
                        SizedBox(height: 80),
                        Center(child: OBieuTuong(Icons.cloud_off_rounded, AppColors.nguy, size: 64)),
                        SizedBox(height: 16),
                        Text(
                          'Không tải được tài khoản',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Kiểm tra kết nối mạng rồi kéo xuống để thử lại.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.chu2),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                      // [PHIÊN 16] Các nhóm hiện lần lượt từ trên xuống
                      children: <Widget>[
                        _theThongTin(),
                        // [PHIÊN 24] Chưa xác minh email: nhắc + nút gửi lại
                        if (_hoSo!['email_verified'] == false &&
                            (_hoSo!['email'] ?? '').toString().isNotEmpty)
                          TheXacMinhEmail(
                            email: '${_hoSo!['email']}',
                            margin: const EdgeInsets.only(top: 6),
                            khiDaXacMinh: _tai,
                          ),
                        // [PHIÊN 27] Sửa thông tin cá nhân (mọi vai trò)
                        _tieuDeNhom('Thông tin cá nhân'),
                        _theThongTinCaNhan(),
                        // [PHIÊN 27] Cảnh báo quanh nhà / khi di chuyển chỉ dành cho người dân:
                        // nhân sự (Ban quản lý, Kiểm duyệt viên, Nhân viên hiện trường) đã xem sự cố
                        // qua màn làm việc của mình
                        if (!laNhanSu(_hoSo!['role']?.toString())) ...[
                          _tieuDeNhom('Cảnh báo sự cố'),
                          _theNha(),
                          if (_nha != null) _theSuCoQuanhNha(),
                          _theDiDuong(),
                        ],
                        _tieuDeNhom('Khác'),
                        Card(
                          child: Column(
                            children: [
                              // [PHIÊN 11] Xem lại phần giới thiệu và hướng dẫn từng mục
                              if (widget.onXemHuongDan != null) ...[
                                ListTile(
                                  leading: const OBieuTuong(
                                      Icons.menu_book_rounded, AppColors.xanh, size: 38),
                                  title: const Text('Xem lại hướng dẫn sử dụng'),
                                  trailing: const Icon(Icons.chevron_right_rounded),
                                  onTap: widget.onXemHuongDan,
                                ),
                                const Divider(indent: 66),
                              ],
                              // [PHIÊN 25] Phiên bản đang cài + kiểm tra bản mới
                              // [PHIÊN 27] Bản web luôn mới nhất khi tải lại trang: không hiện
                              if (!kIsWeb) ListTile(
                                leading: const OBieuTuong(
                                    Icons.system_update_rounded, AppColors.xanh, size: 38),
                                title: const Text('Kiểm tra cập nhật'),
                                subtitle: FutureBuilder<String>(
                                  future: CapNhatApp.phienBanHienTai(),
                                  builder: (_, s) => Text(
                                    s.data?.isNotEmpty == true ? 'Phiên bản ${s.data}' : 'Phiên bản',
                                  ),
                                ),
                                trailing: _dangKiemTraCapNhat
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2.5),
                                      )
                                    : const Icon(Icons.chevron_right_rounded),
                                onTap: _dangKiemTraCapNhat ? null : _kiemTraCapNhat,
                              ),
                              if (!kIsWeb) const Divider(indent: 66),
                              ListTile(
                                leading:
                                    const OBieuTuong(Icons.logout_rounded, AppColors.nguy, size: 38),
                                title: const Text(
                                  'Đăng xuất',
                                  style: TextStyle(color: AppColors.nguy),
                                ),
                                onTap: _dangXuat,
                              ),
                            ],
                          ),
                        ),
                      ].asMap().entries.map((e) => XuatHien.thuTu(e.key, child: e.value)).toList(),
                    ),
            ),
    );
  }
}