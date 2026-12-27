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

  // ---------- [PHIÊN 27] Thông tin cá nhân ----------
  // Nhóm "Thông tin cá nhân" chỉ để XEM; bấm cây bút trên thẻ đầu trang mới mở màn chỉnh sửa
  DateTime? get _ngaySinh => DateTime.tryParse('${_hoSo?['birth_date'] ?? ''}')?.toLocal();
  DateTime? get _ngayDuocDoiTen => DateTime.tryParse('${_hoSo?['username_next_change_at'] ?? ''}')?.toLocal();
  bool get _laGoogle => '${_hoSo?['auth_provider'] ?? 'password'}' == 'google';
  // [PHIÊN 27] Email đã bấm link xác minh thật chưa (máy chủ cũ chưa có email_confirmed thì dùng email_verified)
  bool get _emailDaXacMinh => (_hoSo?['email_confirmed'] ?? _hoSo?['email_verified']) == true;

  Future<void> _moSuaThongTin() async {
    if (_hoSo == null) return;
    final daDoi = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SuaThongTinScreen(hoSo: _hoSo!)),
    );
    if (daDoi == true && mounted) {
      ApiService.me(); // cập nhật tên / tên đăng nhập đã lưu trong máy
      _tai();
    }
  }

  Widget _theThongTinCaNhan() {
    final ten = '${_hoSo!['full_name'] ?? ''}';
    final email = '${_hoSo!['email'] ?? ''}';
    final sdt = '${_hoSo!['phone'] ?? ''}';
    final hen = _ngayDuocDoiTen;
    final ngaySinh = _ngaySinh;
    Widget dong(IconData icon, String tieuDe, String giaTri, {String? ghiChu}) => ListTile(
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
        );
    return Card(
      child: Column(
        children: [
          dong(Icons.badge_outlined, 'Họ và tên', ten.isEmpty ? 'Chưa cập nhật' : ten),
          const Divider(indent: 66),
          dong(
            Icons.alternate_email_rounded,
            'Tên đăng nhập',
            '@${_hoSo!['username'] ?? ''}',
            ghiChu: hen == null ? null : 'Đổi lại được từ ngày ${ddmmyyyy(hen)}',
          ),
          const Divider(indent: 66),
          dong(Icons.cake_outlined, 'Ngày sinh', ngaySinh == null ? 'Chưa cập nhật' : ddmmyyyy(ngaySinh)),
          // [PHIÊN 27] Luôn hiện email + số điện thoại (chưa có thì ghi rõ)
          const Divider(indent: 66),
          dong(Icons.mail_outline_rounded, 'Email', email.isEmpty ? 'Chưa có email' : email,
              ghiChu: email.isEmpty
                  ? 'Thêm email để lấy lại mật khẩu khi quên'
                  : _emailDaXacMinh
                      ? 'Đã xác minh'
                      : 'Chưa xác minh'),
          const Divider(indent: 66),
          dong(Icons.phone_outlined, 'Số điện thoại', sdt.isEmpty ? 'Chưa cập nhật' : sdt),
          const Divider(indent: 66),
          dong(Icons.password_rounded, 'Mật khẩu',
              _laGoogle ? 'Chưa đặt (đăng nhập bằng Google)' : '••••••••'),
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

  // [DF_17] Xóa địa chỉ nhà: hỏi lại rồi xóa, tải lại hồ sơ để hiện nút "Đặt địa chỉ nhà"
  Future<void> _xoaNha() async {
    final dongY = await hienHopThoai<bool>(
      context,
      loai: LoaiThongBao.canhBao,
      icon: Icons.delete_outline_rounded,
      tieuDe: 'Xóa địa chỉ nhà?',
      noiDung: 'Bạn sẽ không nhận cảnh báo sự cố nguy hiểm quanh nhà nữa. Đặt lại lúc nào cũng được.',
      nut: const [
        NutHopThoai('Xóa địa chỉ', true, chinh: true, icon: Icons.delete_outline_rounded),
        NutHopThoai('Giữ lại', false),
      ],
    );
    if (dongY != true || !mounted) return;
    setState(() => _dangLuu = true);
    final kq = await ApiService.deleteHome();
    if (!mounted) return;
    setState(() => _dangLuu = false);
    final ok = kq['success'] == true;
    _bao(ok ? 'Đã xóa địa chỉ nhà' : '${kq['message']}', ok: ok);
    if (ok) _tai();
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
                              _emailDaXacMinh
                                  ? Icons.verified_rounded
                                  : Icons.error_outline_rounded,
                              size: 15,
                              color: _emailDaXacMinh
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
                  tooltip: 'Chỉnh sửa thông tin cá nhân', // [PHIÊN 27]
                  onPressed: _moSuaThongTin,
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
                            ? 'Đặt địa chỉ để nhận cảnh báo khi có sự cố mức '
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
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _dangLuu ? null : _chonNha,
                  icon: const Icon(Icons.edit_location_alt_rounded),
                  label: const Text('Đổi địa chỉ'),
                ),
              ),
              // [DF_17] Xóa địa chỉ nhà (có hỏi lại)
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _dangLuu ? null : _xoaNha,
                  style: TextButton.styleFrom(foregroundColor: AppColors.nguy),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Xóa địa chỉ nhà'),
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

// ===================== [PHIÊN 27] MÀN CHỈNH SỬA THÔNG TIN CÁ NHÂN =====================
// Mở từ cây bút trên thẻ đầu màn Cá nhân / Tài khoản. Sửa họ tên, tên đăng nhập (3 tháng 1 lần,
// không trùng người khác: server kiểm tra), ngày sinh; đổi / đặt mật khẩu
String _haiSo(int n) => n.toString().padLeft(2, '0');
String ddmmyyyy(DateTime t) => '${_haiSo(t.day)}/${_haiSo(t.month)}/${t.year}';

class SuaThongTinScreen extends StatefulWidget {
  final Map<String, dynamic> hoSo;
  const SuaThongTinScreen({super.key, required this.hoSo});

  @override
  State<SuaThongTinScreen> createState() => _SuaThongTinScreenState();
}

class _SuaThongTinScreenState extends State<SuaThongTinScreen> {
  late final _ten = TextEditingController(text: '${widget.hoSo['full_name'] ?? ''}');
  late final _tenDangNhap = TextEditingController(text: '${widget.hoSo['username'] ?? ''}');
  late DateTime? _ngaySinh = DateTime.tryParse('${widget.hoSo['birth_date'] ?? ''}')?.toLocal();
  late final _sdt = TextEditingController(text: '${widget.hoSo['phone'] ?? ''}'); // [PHIÊN 27]
  late String _email = '${widget.hoSo['email'] ?? ''}'; // [PHIÊN 27] đổi email lưu ngay, cập nhật tại chỗ
  bool _dangLuu = false;
  bool _daDoi = false; // có thay đổi nào đã lưu (đổi mật khẩu cũng tính) -> màn trước tải lại

  DateTime? get _ngayDuocDoiTen =>
      DateTime.tryParse('${widget.hoSo['username_next_change_at'] ?? ''}')?.toLocal();
  bool get _duocDoiTen => _ngayDuocDoiTen == null;
  bool get _laGoogle => '${widget.hoSo['auth_provider'] ?? 'password'}' == 'google';

  @override
  void dispose() {
    _ten.dispose();
    _tenDangNhap.dispose();
    _sdt.dispose();
    super.dispose();
  }

  void _bao(String chu, {bool ok = true}) =>
      hienThongBaoNhanh(context, chu, loai: ok ? LoaiThongBao.thanhCong : LoaiThongBao.loi);

  String? _ngayGui(DateTime? t) => t == null ? null : '${t.year}-${_haiSo(t.month)}-${_haiSo(t.day)}';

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
    if (chon != null) setState(() => _ngaySinh = chon);
  }

  Future<void> _luu() async {
    final ten = _ten.text.trim();
    final tenDN = _tenDangNhap.text.trim();
    final ngayCu = DateTime.tryParse('${widget.hoSo['birth_date'] ?? ''}')?.toLocal();
    final doiTen = ten != '${widget.hoSo['full_name'] ?? ''}';
    final doiNgay = _ngayGui(_ngaySinh) != _ngayGui(ngayCu);
    final doiTenDN = _duocDoiTen && tenDN != '${widget.hoSo['username'] ?? ''}';
    final sdtCu = '${widget.hoSo['phone'] ?? ''}';
    final sdtNhap = _sdt.text.trim();
    final sdtMoi = sdtNhap.isEmpty ? '' : (_chuanHoaSdt(sdtNhap) ?? sdtNhap);
    final doiSdt = sdtMoi != sdtCu;

    if (doiTen && (ten.length < 2 || ten.length > 60)) {
      _bao('Họ tên phải từ 2 đến 60 ký tự', ok: false);
      return;
    }
    if (doiTenDN && !RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(tenDN)) {
      _bao('Tên đăng nhập 3-30 ký tự, chỉ gồm chữ không dấu, số, dấu chấm hoặc gạch dưới', ok: false);
      return;
    }
    if (doiSdt && sdtMoi.isNotEmpty && _chuanHoaSdt(sdtMoi) == null) {
      _bao('Số điện thoại không hợp lệ (10 số, bắt đầu bằng 0)', ok: false);
      return;
    }
    if (!doiTen && !doiNgay && !doiTenDN && !doiSdt) {
      Navigator.pop(context, _daDoi);
      return;
    }
    // Đổi tên đăng nhập: nhắc 3 tháng sau mới đổi lại được
    if (doiTenDN) {
      final dongY = await hienHopThoai<bool>(
        context,
        loai: LoaiThongBao.canhBao,
        icon: Icons.alternate_email_rounded,
        tieuDe: 'Đổi tên đăng nhập thành $tenDN?',
        noiDung: 'Sau khi đổi, 3 tháng sau bạn mới đổi lại được. Lần đăng nhập sau dùng tên mới.',
        nut: const [NutHopThoai('Để sau', false), NutHopThoai('Đổi', true, chinh: true)],
      );
      if (dongY != true || !mounted) return;
    }

    setState(() => _dangLuu = true);
    final loi = <String>[];
    if (doiTen || doiNgay) {
      final kq = await ApiService.updateProfileInfo({
        if (doiTen) 'full_name': ten,
        if (doiNgay) 'birth_date': _ngayGui(_ngaySinh),
      });
      if (kq['success'] == true) {
        _daDoi = true;
      } else {
        loi.add('${kq['message']}');
      }
    }
    if (doiSdt) {
      final kq = await ApiService.changePhone(sdtMoi);
      if (kq['success'] == true) {
        _daDoi = true;
      } else {
        loi.add('${kq['message']}');
      }
    }
    if (doiTenDN) {
      final kq = await ApiService.changeUsername(tenDN);
      if (kq['success'] == true) {
        _daDoi = true;
      } else {
        loi.add('${kq['message']}');
      }
    }
    if (!mounted) return;
    setState(() => _dangLuu = false);
    if (loi.isEmpty) {
      _bao('Đã lưu thông tin cá nhân');
      Navigator.pop(context, true);
    } else {
      _bao(loi.join('\n'), ok: false);
    }
  }

  // [PHIÊN 27] Số điện thoại Việt Nam -> 0xxxxxxxxx, sai định dạng trả về null
  static String? _chuanHoaSdt(String nhap) {
    var s = nhap.replaceAll(RegExp(r'[\s.\-()]'), '');
    if (s.startsWith('+84')) s = '0${s.substring(3)}';
    return RegExp(r'^0[1-9]\d{8}$').hasMatch(s) ? s : null;
  }

  // [PHIÊN 27] Đổi / thêm email: cần mật khẩu hiện tại, email mới phải bấm link xác minh
  Future<void> _doiEmail() async {
    final o = TextEditingController(text: _email);
    final mk = TextEditingController();
    String? loi;
    var an = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, capNhat) {
          void gui() {
            final e = o.text.trim().toLowerCase();
            if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(e)) {
              capNhat(() => loi = 'Email không hợp lệ');
            } else if (e == _email) {
              capNhat(() => loi = 'Email mới giống email hiện tại');
            } else if (mk.text.isEmpty) {
              capNhat(() => loi = 'Nhập mật khẩu hiện tại');
            } else {
              Navigator.pop(ctx, true);
            }
          }

          return AlertDialog(
            title: Text(_email.isEmpty ? 'Thêm email' : 'Đổi email'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'CityScan sẽ gửi link xác minh tới email mới.',
                      style: TextStyle(fontSize: 13, color: AppColors.chu2, height: 1.4),
                    ),
                  ),
                  TextField(
                    controller: o,
                    autofocus: true,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Email mới',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: mk,
                    obscureText: an,
                    onSubmitted: (_) => gui(),
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu hiện tại',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: an ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                        icon: Icon(an ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => capNhat(() => an = !an),
                      ),
                    ),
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
    final emailMoi = o.text.trim().toLowerCase(), matKhau = mk.text;
    o.dispose();
    mk.dispose();
    if (ok != true || !mounted) return;
    setState(() => _dangLuu = true);
    final kq = await ApiService.changeEmail(emailMoi, matKhau);
    if (!mounted) return;
    setState(() => _dangLuu = false);
    _bao('${kq['message']}', ok: kq['success'] == true);
    if (kq['success'] == true) {
      setState(() => _email = emailMoi);
      _daDoi = true;
    }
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
    _bao('${kq['message']}', ok: kq['success'] == true);
    if (kq['success'] == true) _daDoi = true;
  }

  @override
  Widget build(BuildContext context) {
    final hen = _ngayDuocDoiTen;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (daThoat, _) {
        if (!daThoat) Navigator.pop(context, _daDoi);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Chỉnh sửa thông tin')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            TextField(
              controller: _ten,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Họ và tên',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _tenDangNhap,
              enabled: _duocDoiTen,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Tên đăng nhập',
                prefixIcon: const Icon(Icons.alternate_email_rounded),
                helperText: hen == null
                    ? 'Chữ không dấu, số, dấu chấm, gạch dưới. Đổi được 3 tháng 1 lần'
                    : 'Đã đổi gần đây. Đổi lại được từ ngày ${ddmmyyyy(hen)}',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(AppTheme.boThe),
              onTap: _chonNgaySinh,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Ngày sinh',
                  prefixIcon: const Icon(Icons.cake_outlined),
                  suffixIcon: _ngaySinh == null
                      ? const Icon(Icons.calendar_month_rounded)
                      : IconButton(
                          tooltip: 'Xóa ngày sinh',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() => _ngaySinh = null),
                        ),
                ),
                child: Text(
                  _ngaySinh == null ? 'Chưa cập nhật' : ddmmyyyy(_ngaySinh!),
                  style: TextStyle(color: _ngaySinh == null ? AppColors.chu3 : AppColors.chu),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // [PHIÊN 27] Số điện thoại: lưu cùng nút "Lưu thay đổi"
            TextField(
              controller: _sdt,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại',
                prefixIcon: Icon(Icons.phone_outlined),
                helperText: 'VD: 0912345678',
              ),
            ),
            const SizedBox(height: 16),
            // [PHIÊN 27] Email: đổi riêng (cần mật khẩu, phải xác minh). Tài khoản Google không đổi được
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.mail_outline_rounded),
                helperText: _laGoogle ? 'Email gắn với tài khoản Google nên không đổi được' : null,
                suffixIcon: _laGoogle
                    ? null
                    : TextButton(
                        onPressed: _dangLuu ? null : _doiEmail,
                        child: Text(_email.isEmpty ? 'Thêm' : 'Đổi'),
                      ),
              ),
              child: Text(
                _email.isEmpty ? 'Chưa có email' : _email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _email.isEmpty ? AppColors.chu3 : AppColors.chu),
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _dangLuu ? null : _doiMatKhau,
              icon: const Icon(Icons.password_rounded),
              label: Text(_laGoogle ? 'Đặt mật khẩu' : 'Đổi mật khẩu'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _dangLuu ? null : _luu,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _dangLuu
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : const Text('Lưu thay đổi'),
            ),
          ],
        ),
      ),
    );
  }
}
