import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../screens/notifications_screen.dart';
import '../services/api_service.dart';
import '../app_navigator.dart'; // [DF_21]
import 'mo_thong_bao.dart'; // [DF_21]
import 'thong_bao_app.dart'; // [PHIÊN 16]

bool _daNgheDoiToken = false;

// [PHIÊN 7B] Xin quyền thông báo + gửi mã thiết bị lên server.
// Gọi SAU khi xin quyền vị trí xong, vì Android chỉ cho hỏi 1 quyền mỗi lần
Future<void> dangKyThongBaoDay() async {
  if (kIsWeb) return; // [PHIÊN 27] bản web không có thông báo đẩy, chuông vẫn tự hỏi server
  try {
    final fcm = FirebaseMessaging.instance;

    // Android 13+: hiện hộp thoại xin quyền gửi thông báo
    await fcm.requestPermission();

    final token = await fcm.getToken();
    if (token != null) await ApiService.saveFcmToken(token);
    debugPrint('✅ Đã đăng ký thông báo đẩy: ${token != null}');

    // Firebase đổi mã thiết bị thì gửi lại (chỉ đăng ký nghe 1 lần)
    if (!_daNgheDoiToken) {
      _daNgheDoiToken = true;
      fcm.onTokenRefresh.listen(ApiService.saveFcmToken);
    }
  } catch (e) {
    debugPrint('Không bật được thông báo đẩy: $e');
  }
}

// Chuông thông báo trên thanh tiêu đề, hiện số chưa đọc
// - Hỏi server mỗi 30 giây (Phiên 7A)
// - Xử lý khi có thông báo đẩy tới (Phiên 7B)
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _chuaDoc = 0;
  Timer? _henGio;
  final List<StreamSubscription> _cacLangNghe = [];

  // [PHIÊN 21] Màn nhân sự có nhiều tab, mỗi tab 1 chuông (IndexedStack giữ cả tab đang ẩn):
  // chỉ 1 chuông (chuông tạo đầu tiên còn sống) nghe thông báo đẩy, tránh hiện 2 thanh báo / mở 2 lần
  static _NotificationBellState? _chuongNghe;
  static bool _daXuLyTinMoApp = false;

  @override
  void initState() {
    super.initState();
    // [DF_21] Web không có thông báo đẩy nên hỏi dày hơn, để thanh nổi hiện trong vòng 30 giây
    _henGio = Timer.periodic(const Duration(seconds: kIsWeb ? 15 : 30), (_) => _kiemTra());
    _soChuong++;
    _nhanViecNghe();
    _kiemTra(); // sau khi biết chuông nào phụ trách [DF_21]
  }

  // [DF_21] Chưa có chuông nào phụ trách (chuông cũ bị hủy khi mở lại tab) thì chuông này nhận
  void _nhanViecNghe() {
    if (_chuongNghe != null) return;
    _chuongNghe = this;
    _ngheThongBaoDay();
  }

  @override
  void dispose() {
    _henGio?.cancel();
    for (final l in _cacLangNghe) {
      l.cancel();
    }
    if (_chuongNghe == this) _chuongNghe = null;
    if (--_soChuong == 0) _mocWeb = null; // đã đăng xuất: tài khoản sau tính mốc lại
    super.dispose();
  }

  Future<void> _kiemTra() async {
    final so = await ApiService.getUnreadCount();
    if (!mounted || so == null) return;
    _nhanViecNghe();
    setState(() => _chuaDoc = so);
    if (kIsWeb && _chuongNghe == this) await _baoMoiTrenWeb(so);
  }

  // [DF_21] [DF_24] BẢN WEB: có thông báo mới từ lúc mở trang thì hiện thanh nổi như trên điện thoại.
  // Chỉ 1 chuông làm việc này (các tab khác cũng có chuông). Lần hỏi đầu tiên chỉ ghi mốc, không hiện
  static DateTime? _mocWeb;
  static int _soChuong = 0;

  Future<void> _baoMoiTrenWeb(int chuaDoc) async {
    if (_mocWeb != null && chuaDoc == 0) return;
    final ds = await ApiService.getNotifications();
    if (!mounted || ds == null) return;
    DateTime gio(dynamic n) =>
        DateTime.tryParse('${n['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final moc = _mocWeb;
    // Server trả mới nhất trước
    _mocWeb = ds.isEmpty ? (moc ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)) : gio(ds.first);
    if (moc == null) return;
    final moi = ds.where((n) => n['read'] == false && gio(n).isAfter(moc)).toList();
    if (moi.isEmpty) return;
    final n = moi.first;
    hienThongBaoNhanh(
      context,
      moi.length == 1 ? '${n['body'] ?? ''}' : '${n['body'] ?? ''}\nVà ${moi.length - 1} thông báo khác',
      tieuDe: '${n['title'] ?? 'Thông báo mới'}',
      thoiGian: const Duration(seconds: 8),
      nutHanhDong: 'Xem',
      khiBam: () {
        // Tab chứa chuông này có thể đã được tạo lại, nên lấy context của cả app
        final ctx = AppNavigator.navigatorKey.currentContext;
        if (ctx == null) return;
        if (moi.length == 1 && moDuocThongBao(n)) {
          moThongBao(ctx, n);
        } else {
          Navigator.push<void>(ctx, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
        }
      },
    );
  }

  Future<void> _mo() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
    _kiemTra();
  }

  // [PHIÊN 7B] Nghe thông báo đẩy (KHÔNG xin quyền ở đây)
  Future<void> _ngheThongBaoDay() async {
    if (kIsWeb) return; // [PHIÊN 27]
    try {
      // App ĐANG MỞ: Android không tự hiện thông báo, nên tự hiện thanh báo ở đáy màn hình
      _cacLangNghe.add(FirebaseMessaging.onMessage.listen((tinNhan) {
        _kiemTra();
        final n = tinNhan.notification;
        if (n == null || !mounted) return;
        hienThongBaoNhanh(
          context,
          n.body ?? '',
          tieuDe: n.title,
          thoiGian: const Duration(seconds: 6),
          nutHanhDong: 'Xem',
          khiBam: _mo,
        );
      }));

      // App chạy NỀN, người dùng bấm vào thông báo: mở màn thông báo
      _cacLangNghe.add(FirebaseMessaging.onMessageOpenedApp.listen((_) => _mo()));

      // App ĐÃ TẮT, được mở lên do bấm vào thông báo: cũng mở màn thông báo
      final tinMoApp = await FirebaseMessaging.instance.getInitialMessage();
      if (tinMoApp != null && mounted && !_daXuLyTinMoApp) {
        _daXuLyTinMoApp = true;
        _mo();
      }
    } catch (e) {
      debugPrint('Không nghe được thông báo đẩy: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: _mo,
      icon: Badge(
        isLabelVisible: _chuaDoc > 0,
        label: Text(_chuaDoc > 9 ? '9+' : '$_chuaDoc'),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}