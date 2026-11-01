import 'dart:io';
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

  void _bao(String noiDung) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(noiDung)));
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
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Xóa ảnh đại diện', style: TextStyle(color: Colors.red)),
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

      _bao(kq['message']);
      if (kq['success'] == true) {
        // Cập nhật ngay trên màn hình, không cần tải lại cả trang
        setState(() {
          _anhTam = anhMoi; // xóa ảnh thì anhMoi = null -> quay về chữ cái đầu
          _hoSo!['avatar_url'] = (kq['avatar_url'] ?? '').toString();
        });
      }
    } catch (e) {
      // VD: máy ảo không có camera, chưa cấp quyền camera
      if (mounted) _bao('Không lấy được ảnh: $e');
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
    _bao(kq['message']);
    if (kq['success'] == true) {
      ApiService.me(); // cập nhật tên đã lưu trong máy
      _tai();
    }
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
    _bao(kq['message']);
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
            : 'Cần cấp quyền vị trí để bật cảnh báo');
  }

  // ---------- Đăng xuất ----------
  Future<void> _dangXuat() async {
    final dongY = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đăng xuất')),
        ],
      ),
    );
    if (dongY != true) return;
    DangerWatcher.dung();
    AppNavigator.logout(message: 'Đã đăng xuất');
  }

  // ================= GIAO DIỆN =================

  // [PHIÊN 12] Ảnh đại diện: có ảnh thì hiện ảnh, chưa có thì chữ cái đầu. Bấm vào để đổi
  Widget _anhDaiDien(String hienThi) {
    final url = (_hoSo!['avatar_url'] ?? '').toString();
    return GestureDetector(
      onTap: _dangDoiAnh ? null : _chonAnhDaiDien,
      child: Stack(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: Colors.blue,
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
                        style: const TextStyle(fontSize: 26, color: Colors.white),
                      )
                    : null,
          ),
          // Biểu tượng máy ảnh nhỏ ở góc: gợi ý bấm vào để đổi ảnh
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.blue),
              ),
              child: const Icon(Icons.camera_alt, size: 14, color: Colors.blue),
            ),
          ),
        ],
      ),
    );
  }

  Widget _theThongTin() {
    final ten = (_hoSo!['full_name'] ?? '').toString();
    final username = (_hoSo!['username'] ?? '').toString();
    final hienThi = ten.isNotEmpty ? ten : username;
    // [PHIÊN 14] 3 quyền: Ban quản lý (tím), Quản trị viên (cam), Người dùng (xanh)
    final role = (_hoSo!['role'] ?? 'user').toString();
    final iconQuyen = role == 'manager'
        ? kRoleIcons['manager']!
        : (role == 'admin' ? Icons.verified_user : Icons.person);
    final mauQuyen = role == 'manager'
        ? kRoleColors['manager']!
        : (role == 'admin' ? Colors.orange : Colors.blue);
    final ngayThamGia = _ngay(_hoSo!['created_at']);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _anhDaiDien(hienThi),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(hienThi,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('@$username', style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Icon(iconQuyen, size: 16, color: mauQuyen),
                      Text(kRoleNames[role] ?? 'Người dùng'),
                      if (ngayThamGia.isNotEmpty)
                        Text('· Tham gia $ngayThamGia',
                            style: const TextStyle(color: Colors.grey)),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(icon: const Icon(Icons.edit), tooltip: 'Sửa họ tên', onPressed: _suaTen),
          ],
        ),
      ),
    );
  }

  Widget _oSo(String nhan, dynamic so, Color mau) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Text('${so ?? 0}',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: mau)),
                const SizedBox(height: 4),
                Text(nhan, style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      );

  Widget _theThongKe() {
    final tk = _hoSo!['stats'] ?? {};
    return Row(
      children: [
        _oSo('Báo cáo đã gửi', tk['total_reports'], Colors.blue),
        _oSo('Được duyệt', tk['confirmed_reports'], Colors.green),
      ],
    );
  }

  Widget _theNha() {
    final nha = _nha;
    final diaChi = (nha?['address_text'] ?? '').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.home, color: Colors.blue),
                SizedBox(width: 8),
                Text('Địa chỉ nhà', style: _chuDam),
              ],
            ),
            const SizedBox(height: 8),
            if (nha == null) ...[
              const Text(
                'Chưa đặt địa chỉ nhà. Đặt địa chỉ để nhận cảnh báo khi có sự cố '
                'mức Cao hoặc Nguy hiểm gần nhà bạn.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _dangLuu ? null : _chonNha,
                  icon: const Icon(Icons.add_location_alt),
                  label: const Text('Đặt địa chỉ nhà'),
                ),
              ),
            ] else ...[
              Text(diaChi.isEmpty ? 'Vị trí đã chọn trên bản đồ' : diaChi),
              Text(
                '${(nha['latitude'] as num).toStringAsFixed(5)}, '
                '${(nha['longitude'] as num).toStringAsFixed(5)}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              const Text('Cảnh báo sự cố trong bán kính:'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: _cacBanKinh
                    .map((bk) => ChoiceChip(
                          label: Text(_km(bk)),
                          selected: (nha['alert_radius'] as num?)?.toInt() == bk,
                          onSelected: _dangLuu ? null : (_) => _doiBanKinh(bk),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 8),
              // [PHIÊN 12] Bỏ nút Xóa, chỉ giữ Đổi địa chỉ (rộng hết khung)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _dangLuu ? null : _chonNha,
                  icon: const Icon(Icons.edit_location_alt),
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sự cố quanh nhà (trong ${_km(banKinh)})', style: _chuDam),
            const SizedBox(height: 4),
            if (ds.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('✅ Không có sự cố mức Cao hoặc Nguy hiểm nào quanh nhà'),
              )
            else
              ...ds.map((d) {
                final muc = d['severity'];
                final mau = kSeverityColors[muc] ?? Colors.grey;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: mau,
                    child: Icon(kCategoryIcons[d['category_code']] ?? Icons.report,
                        color: Colors.white),
                  ),
                  title: Text(kCategoryNames[d['category_code']] ?? 'Sự cố'),
                  subtitle: Text(
                      'Mức ${kSeverityNames[muc] ?? muc} · cách nhà ${_km(d['distance_m'] as num)}'),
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
        secondary: Icon(Icons.two_wheeler, color: dangBat ? Colors.green : Colors.grey),
        title: const Text('Cảnh báo khi đang di chuyển'),
        subtitle: const Text(
            'Sự cố mức Nguy hiểm trong bán kính 2 km quanh vị trí của bạn, khi app đang mở'),
        isThreeLine: true,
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
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: const [HelpButton(manHinh: 'tai_khoan')], // [PHIÊN 11]
      ),
      body: _hoSo == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _tai,
              child: _loi
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('Không tải được, kéo xuống để thử lại')),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        _theThongTin(),
                        _theThongKe(),
                        _theNha(),
                        if (_nha != null) _theSuCoQuanhNha(),
                        _theDiDuong(),
                        // [PHIÊN 11] Xem lại phần giới thiệu và hướng dẫn từng mục
                        if (widget.onXemHuongDan != null)
                          Card(
                            child: ListTile(
                              leading: const Icon(Icons.school_outlined, color: Colors.blue),
                              title: const Text('Xem lại hướng dẫn sử dụng'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: widget.onXemHuongDan,
                            ),
                          ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _dangXuat,
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                          icon: const Icon(Icons.logout),
                          label: const Text('Đăng xuất'),
                        ),
                      ],
                    ),
            ),
    );
  }
}