import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_constants.dart';
import '../app_navigator.dart';
import 'api_service.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 19]
import '../widgets/su_co_quanh_ban.dart'; // [PHIÊN 19]

// [PHIÊN 9] CẢNH BÁO KHI ĐANG DI CHUYỂN (chỉ chạy khi app đang mở)
// Mỗi lần đi thêm 200 m -> hỏi server "quanh tôi 2 km có sự cố Nguy hiểm nào không"
// -> có sự cố CHƯA từng báo thì hiện thanh đỏ trên đầu màn hình
// [PHIÊN 19] KIẾN TRÚC CẢNH BÁO GẦN BẠN: chỉ có MỘT kênh cảnh báo là thanh này
//   - Hiện ở mọi màn hình (đang ở tab nào cũng thấy), nút "Xem danh sách" + nút X
//   - Sự cố đã báo được lưu trong máy: tắt app mở lại cũng không báo lại sự cố cũ
//   - 2 nguồn phát hiện, 1 giao diện: (a) theo dõi khi đang di chuyển (hỏi server),
//     (b) màn Bản đồ tự tính từ dữ liệu vừa tải (baoTuBanDo) -> cả 2 đều gọi _hienCanhBao,
//     dùng chung danh sách "đã báo" nên một sự cố không bao giờ bị báo 2 lần
//   - Bản đồ KHÔNG có thẻ cảnh báo riêng nữa, chỉ có viên tóm tắt khu vực, và viên đó
//     tự ẩn khi thanh này đang hiện (nghe dangHienCanhBao) -> không bao giờ hiện cùng lúc
class DangerWatcher {
  static const int _buocDiChuyen = 200; // mét: đi thêm 200 m mới hỏi lại
  static const Duration _cachNhauToiThieu = Duration(seconds: 20); // không hỏi dồn dập
  static const Duration _thoiGianHien = Duration(seconds: 15); // thanh cảnh báo tự ẩn sau 15 giây

  static StreamSubscription<Position>? _theoDoi;
  static Timer? _hen;
  static Position? _viTriMoiNhat;
  static DateTime? _lanHoiCuoi;
  static final Set<String> _daCanhBao = {}; // mỗi sự cố chỉ báo 1 lần
  static const String _khoaDaBao = 'canh_bao_gan_da_xem_v1'; // [PHIÊN 19] lưu trong máy
  static bool _daTaiDaBao = false;

  // [PHIÊN 19] Thanh cảnh báo đang hiện hay không (bản đồ nghe để ẩn viên tóm tắt)
  static final ValueNotifier<bool> dangHienCanhBao = ValueNotifier<bool>(false);

  // [PHIÊN 19] Màn khung đăng ký: bấm 1 sự cố trong danh sách thì mở tab Bản đồ tới sự cố đó
  static void Function(dynamic suCo)? khiMoTrenBanDo;

  // [PHIÊN 19] Vị trí + dữ liệu của lần báo gần nhất, để nút "Xem danh sách" dùng
  static LatLng? _viTriCanhBao;
  static List<dynamic>? _dsCoSan;

  // [PHIÊN 19] Màn Bản đồ gọi sau khi có dữ liệu + vị trí: báo các sự cố nguy hiểm chưa từng báo.
  // nguy: [(sự cố, khoảng cách mét)] trong 2 km; dsBanDo: toàn bộ dữ liệu bản đồ (cho danh sách)
  static Future<void> baoTuBanDo(
    List<(dynamic, double)> nguy,
    LatLng viTri,
    List<dynamic> dsBanDo,
  ) async {
    await _taiDaBao();
    final moi = <dynamic>[];
    for (final (s, m) in nguy) {
      if (_daCanhBao.add('${s['id']}')) moi.add({...Map<String, dynamic>.from(s), 'distance_m': m});
    }
    if (moi.isEmpty) return;
    _luuDaBao();
    _hienCanhBao(moi, viTri: viTri, dsCoSan: dsBanDo);
  }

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
    await _taiDaBao();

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

  // [PHIÊN 19] Đọc / lưu danh sách sự cố đã báo (giữ 200 mã gần nhất)
  static Future<void> _taiDaBao() async {
    if (_daTaiDaBao) return;
    _daTaiDaBao = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _daCanhBao.addAll(prefs.getStringList(_khoaDaBao) ?? const <String>[]);
    } catch (_) {}
  }

  static Future<void> _luuDaBao() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ds = _daCanhBao.toList();
      await prefs.setStringList(_khoaDaBao, ds.length > 200 ? ds.sublist(ds.length - 200) : ds);
    } catch (_) {}
  }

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
    _daTaiDaBao = false; // tài khoản sau đọc lại danh sách đã báo trong máy
    _anCanhBao(); // đang hiện thanh cảnh báo thì ẩn luôn
  }

  // Có vị trí mới: hẹn giờ hỏi server, cách lần hỏi trước ít nhất 20 giây.
  // Trong lúc chờ mà có vị trí mới hơn thì lúc hỏi dùng vị trí mới nhất
  static void _khiDiChuyen(Position p) {
    _viTriMoiNhat = p;
    if (_hen != null) return;

    final daQua = _lanHoiCuoi == null ? _cachNhauToiThieu : DateTime.now().difference(_lanHoiCuoi!);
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
    if (moi.isNotEmpty) {
      _luuDaBao();
      _hienCanhBao(moi, viTri: LatLng(p.latitude, p.longitude));
    }
  }

  // Dưới 30 m thì ghi "ngay chỗ bạn đang đứng" thay vì "cách bạn 0 m"
  static String _viTri(num met) => khoangCachChu(met.toDouble()).toLowerCase();

  static void _anCanhBao() {
    _henAn?.cancel();
    _henAn = null;
    _thanhCanhBao?.remove();
    _thanhCanhBao = null;
    dangHienCanhBao.value = false;
  }

  // [PHIÊN 19] Bấm "Xem danh sách": ẩn thanh, mở bảng sự cố trong 2 km quanh vị trí mới nhất
  static void _xemDanhSach() {
    final viTri = _viTriCanhBao;
    final ctx = AppNavigator.navigatorKey.currentState?.overlay?.context;
    _anCanhBao();
    if (viTri == null || ctx == null) return;
    hienSuCoQuanhBan(
      ctx,
      viTri: viTri,
      dsCoSan: _dsCoSan,
      khiChon: (s) {
        // Màn khung chuyển sang tab Bản đồ; bản đồ nghe suCoCanXemTrenBanDo để tới đúng chỗ
        khiMoTrenBanDo?.call(s);
        suCoCanXemTrenBanDo.value = s;
      },
    );
  }

  // [PHIÊN 10] Thanh cảnh báo nổi ở TRÊN cùng, đang ở màn nào cũng thấy
  // [PHIÊN 19] Kiểu thẻ trắng viền đỏ (đồng bộ với các thông báo khác), có nút
  //            "Xem danh sách" sự cố trong 2 km và nút X, thay cho nút "Đã biết"
  static void _hienCanhBao(List<dynamic> ds, {required LatLng viTri, List<dynamic>? dsCoSan}) {
    final overlay = AppNavigator.navigatorKey.currentState?.overlay;
    if (overlay == null) return;
    _viTriCanhBao = viTri;
    _dsCoSan = dsCoSan;

    final ganNhat = ds.first; // server đã sắp xếp gần nhất lên đầu
    final ten = kCategoryNames[ganNhat['category_code']] ?? 'Sự cố';
    final tieuDe = ds.length == 1
        ? 'Có sự cố nguy hiểm gần bạn'
        : '${ds.length} sự cố nguy hiểm gần bạn';
    final phu = '$ten, ${_viTri(ganNhat['distance_m'] as num)}';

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
            child: XuatHien(
              doTruot: -24,
              thoiGian: Nhip.vua,
              child: Material(
                color: Colors.white,
                elevation: 8,
                shadowColor: const Color(0x551C2630),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.boThe),
                  side: const BorderSide(color: AppColors.nguy, width: 1.8),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 4, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          VongLan(
                            mau: AppColors.nguy,
                            size: 48,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.nguy,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.warning_amber_rounded,
                                color: Colors.white,
                                size: 21,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  tieuDe,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                    color: Color(0xFFA32626),
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  phu,
                                  style: const TextStyle(fontSize: 13, color: AppColors.chu2),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Đóng',
                            visualDensity: VisualDensity.compact,
                            onPressed: _anCanhBao,
                            icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.chu3),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _xemDanhSach,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.nguy,
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.format_list_bulleted_rounded, size: 18),
                          label: const Text(
                            'Xem danh sách sự cố trong 2 km',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_thanhCanhBao!);
    dangHienCanhBao.value = true;
    _henAn = Timer(_thoiGianHien, _anCanhBao);
  }
}