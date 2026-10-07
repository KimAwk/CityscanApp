import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../app_constants.dart';
import '../app_navigator.dart';
import 'api_service.dart';

// [PHIÊN 9] CẢNH BÁO KHI ĐANG DI CHUYỂN (chỉ chạy khi app đang mở)
// Mỗi lần đi thêm 200 m -> hỏi server "quanh tôi 2 km có sự cố Nguy hiểm nào không"
// -> có sự cố CHƯA từng báo thì hiện banner đỏ trên đầu màn hình
class DangerWatcher {
  static const int _buocDiChuyen = 200; // mét: đi thêm 200 m mới hỏi lại
  static const Duration _cachNhauToiThieu = Duration(seconds: 20); // không hỏi dồn dập

  static StreamSubscription<Position>? _theoDoi;
  static Timer? _hen;
  static Position? _viTriMoiNhat;
  static DateTime? _lanHoiCuoi;
  static final Set<String> _daCanhBao = {}; // mỗi sự cố chỉ báo 1 lần

  static bool get dangChay => _theoDoi != null;

  // Bật theo dõi nếu ĐÃ có quyền vị trí. Không tự hỏi quyền ở đây vì Android
  // chỉ cho hỏi 1 quyền 1 lúc (thông báo đẩy cũng đang hỏi quyền lúc mở app).
  // Chưa có quyền thì người dùng bấm "Bật" trong màn Tài khoản.
  static Future<bool> batDau() async {
    if (_theoDoi != null) return true;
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
  static Future<bool> xinQuyenVaBatDau() async {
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

  static String _khoangCach(num met) => met < 1000
      ? '${(met / 10).round() * 10} m'
      : '${(met / 1000).toStringAsFixed(1)} km';

  // Banner đỏ trên đầu màn hình, đang ở màn nào cũng thấy
  static void _hienCanhBao(List<dynamic> ds) {
    final ctx = AppNavigator.navigatorKey.currentContext;
    if (ctx == null) return;

    final ganNhat = ds.first; // server đã sắp xếp gần nhất lên đầu
    final ten = kCategoryNames[ganNhat['category_code']] ?? 'Sự cố';
    final them = ds.length > 1 ? ' và ${ds.length - 1} sự cố nguy hiểm khác' : '';

    HapticFeedback.heavyImpact(); // rung nhẹ
    final messenger = ScaffoldMessenger.of(ctx);
    messenger.hideCurrentSnackBar();
    // [PHIÊN 10] Thanh đỏ nổi phía dưới: đè lên bản đồ, KHÔNG đẩy tiêu đề xuống như MaterialBanner
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.red.shade700,
      duration: const Duration(seconds: 10),
      content: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$ten mức Nguy hiểm cách bạn khoảng '
              '${_khoangCach(ganNhat['distance_m'] as num)}$them. '
              'Hãy cân nhắc đi đường khác.',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        label: 'ĐÃ BIẾT',
        textColor: Colors.yellow,
        onPressed: messenger.hideCurrentSnackBar,
      ),
    ));
  }
}