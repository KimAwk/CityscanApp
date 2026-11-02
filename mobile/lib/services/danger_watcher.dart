import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_constants.dart';
import '../app_navigator.dart';
import 'api_service.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]

// [PHIÊN 9] CẢNH BÁO KHI ĐANG DI CHUYỂN (chỉ chạy khi app đang mở)
// Mỗi lần đi thêm 200 m -> hỏi server "quanh tôi 2 km có sự cố Nguy hiểm nào không"
// -> có sự cố CHƯA từng báo thì hiện thanh đỏ trên đầu màn hình
class DangerWatcher {
  static const int _buocDiChuyen = 200; // mét: đi thêm 200 m mới hỏi lại
  static const Duration _cachNhauToiThieu = Duration(seconds: 20); // không hỏi dồn dập
  static const Duration _thoiGianHien = Duration(seconds: 10);     // thanh cảnh báo tự ẩn sau 10 giây

  static StreamSubscription<Position>? _theoDoi;
  static Timer? _hen;
  static Position? _viTriMoiNhat;
  static DateTime? _lanHoiCuoi;
  static final Set<String> _daCanhBao = {}; // mỗi sự cố chỉ báo 1 lần

  // [PHIÊN 10] Thanh cảnh báo nổi phía trên (Overlay): đè lên màn hình, không đẩy AppBar xuống
  static OverlayEntry? _thanhCanhBao;
  static Timer? _henAn;

  static bool get dangChay => _theoDoi != null;

  // Bật theo dõi nếu ĐÃ có quyền vị trí. Không tự hỏi quyền ở đây vì Android
  // chỉ cho hỏi 1 quyền 1 lúc (thông báo đẩy cũng đang hỏi quyền lúc mở app).
  // Chưa có quyền thì người dùng bấm "Bật" trong màn Tài khoản.
  static Future<bool> batDau() async {
    if (_theoDoi != null) return true;
    // [PHIÊN 12] Người dùng đã tự TẮT trong Tài khoản thì không tự bật lại khi mở app
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_khoaBat) == false) return false;
    } catch (_) {}
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final quyen = await Geolocator.checkPermission();
    if (quyen != LocationPermission.always && quyen != LocationPermission.whileInUse) {
      return false;
    }

    _theoDoi = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _buocDiChuyen,
      ),
    ).listen(_khiDiChuyen, onError: (_) {});
    return true;
  }

  // Người dùng bấm "Bật" trong màn Tài khoản: hỏi quyền rồi bật
  // [PHIÊN 12] Lưu lựa chọn bật/tắt của người dùng trong máy
  static const String _khoaBat = 'canh_bao_di_chuyen_bat';

  static Future<void> _luuCaiDat(bool bat) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_khoaBat, bat);
    } catch (_) {}
  }

  // [PHIÊN 12] Người dùng gạt công tắc TẮT: dừng theo dõi và nhớ lựa chọn
  static Future<void> tatTheoNguoiDung() async {
    await _luuCaiDat(false);
    dung();
  }

  static Future<bool> xinQuyenVaBatDau() async {
    await _luuCaiDat(true); // [PHIÊN 12] người dùng gạt công tắc BẬT
    var quyen = await Geolocator.checkPermission();
    if (quyen == LocationPermission.denied) {
      quyen = await Geolocator.requestPermission();
    }
    if (quyen == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings(); // đã chặn hẳn thì mở cài đặt cho người dùng tự bật
      return false;
    }
    return batDau();
  }

  // Tắt theo dõi (đăng xuất). Xóa danh sách đã báo để tài khoản sau được báo lại
  static void dung() {
    _theoDoi?.cancel();
    _theoDoi = null;
    _hen?.cancel();
    _hen = null;
    _viTriMoiNhat = null;
    _lanHoiCuoi = null;
    _daCanhBao.clear();
    _anCanhBao(); // đang hiện thanh cảnh báo thì ẩn luôn
  }

  // Có vị trí mới: hẹn giờ hỏi server, cách lần hỏi trước ít nhất 20 giây.
  // Trong lúc chờ mà có vị trí mới hơn thì lúc hỏi dùng vị trí mới nhất
  static void _khiDiChuyen(Position p) {
    _viTriMoiNhat = p;
    if (_hen != null) return;

    final daQua = _lanHoiCuoi == null
        ? _cachNhauToiThieu
        : DateTime.now().difference(_lanHoiCuoi!);
    final conCho = daQua >= _cachNhauToiThieu ? Duration.zero : _cachNhauToiThieu - daQua;

    _hen = Timer(conCho, () {
      _hen = null;
      _hoiServer();
    });
  }

  static Future<void> _hoiServer() async {
    final p = _viTriMoiNhat;
    if (p == null || _theoDoi == null) return;
    _lanHoiCuoi = DateTime.now();

    final ds = await ApiService.checkNearbyDangers(p.latitude, p.longitude);
    if (ds == null || _theoDoi == null) return; // lỗi mạng, hoặc đã đăng xuất trong lúc chờ

    final moi = <dynamic>[];
    for (final d in ds) {
      if (_daCanhBao.add(d['id'].toString())) moi.add(d); // add trả về true nếu chưa có
    }
    if (moi.isNotEmpty) _hienCanhBao(moi);
  }

  // Dưới 50 m thì ghi "ngay gần bạn" thay vì "cách bạn khoảng 0 m"
  static String _viTri(num met) {
    if (met < 50) return 'ngay gần bạn';
    if (met < 1000) return 'cách bạn khoảng ${(met / 10).round() * 10} m';
    return 'cách bạn khoảng ${(met / 1000).toStringAsFixed(1)} km';
  }

  static void _anCanhBao() {
    _henAn?.cancel();
    _henAn = null;
    _thanhCanhBao?.remove();
    _thanhCanhBao = null;
  }

  // [PHIÊN 10] Thanh đỏ nổi ở TRÊN cùng, đang ở màn nào cũng thấy
  static void _hienCanhBao(List<dynamic> ds) {
    final overlay = AppNavigator.navigatorKey.currentState?.overlay;
    if (overlay == null) return;

    final ganNhat = ds.first; // server đã sắp xếp gần nhất lên đầu
    final ten = kCategoryNames[ganNhat['category_code']] ?? 'Sự cố';
    final them = ds.length > 1 ? ' và ${ds.length - 1} sự cố nguy hiểm khác' : '';
    final noiDung = '$ten mức Nguy hiểm ${_viTri(ganNhat['distance_m'] as num)}$them. '
        'Hãy cân nhắc đi đường khác.';

    _anCanhBao(); // đang hiện cái cũ thì thay bằng cái mới
    HapticFeedback.heavyImpact(); // rung nhẹ

    _thanhCanhBao = OverlayEntry(
      builder: (_) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          bottom: false, // chừa chỗ thanh trạng thái (giờ, pin) ở trên
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            // [PHIÊN 15] Thanh cảnh báo kiểu biển báo: nền nhựa đường, ô đỏ có dấu chấm than
            child: Material(
              color: AppColors.nhua,
              elevation: 8,
              borderRadius: BorderRadius.circular(AppTheme.boThe),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.nguy,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        noiDung,
                        style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.4),
                      ),
                    ),
                    TextButton(
                      onPressed: _anCanhBao,
                      child: const Text(
                        'Đã biết',
                        style: TextStyle(color: AppColors.vang, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_thanhCanhBao!);
    _henAn = Timer(_thoiGianHien, _anCanhBao);
  }
}