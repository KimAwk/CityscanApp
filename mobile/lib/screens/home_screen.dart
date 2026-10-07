import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../services/danger_watcher.dart';
import '../widgets/notification_bell.dart' show dangKyThongBaoDay;
import 'map_screen.dart';
import 'my_reports_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'report_screen.dart';

// [PHIÊN 10] MÀN KHUNG CHÍNH của người dùng thường: thanh điều hướng 5 tab ở dưới
// Bản đồ (mặc định) · Báo cáo · Thông báo · Lịch sử · Tài khoản
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const int _tabBanDo = 0;
  static const int _tabBaoCao = 1;
  static const int _tabThongBao = 2;
  static const int _tabLichSu = 3;
  static const int _tabTaiKhoan = 4;

  int _tab = _tabBanDo;
  final Set<int> _daMo = {_tabBanDo};          // tab chưa mở lần nào thì chưa tạo, đỡ tốn tài nguyên
  final List<int> _lanMo = List.filled(5, 0);  // tăng số này -> tab được tạo lại -> tải dữ liệu mới
  int _chuaDoc = 0;                            // số thông báo chưa đọc, hiện trên icon tab

  Timer? _hoiDinhKy;
  StreamSubscription<RemoteMessage>? _khiCoTin;
  StreamSubscription<RemoteMessage>? _khiBamTin;

  @override
  void initState() {
    super.initState();
    // Android chỉ cho hỏi 1 quyền 1 lúc: hỏi vị trí xong mới hỏi thông báo
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _xinQuyenViTri();
      await dangKyThongBaoDay();
      DangerWatcher.batDau(); // [PHIÊN 9] cảnh báo sự cố nguy hiểm khi đang đi
      _demChuaDoc();
    });
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demChuaDoc());

    // Đang mở app mà có thông báo đẩy tới: cập nhật số + hiện thanh báo ở dưới
    _khiCoTin = FirebaseMessaging.onMessage.listen(_khiNhanThongBao);
    // Bấm vào thông báo trên màn hình khóa (app chạy nền / đã tắt): mở tab Thông báo
    _khiBamTin = FirebaseMessaging.onMessageOpenedApp.listen((_) => _chonTab(_tabThongBao));
    FirebaseMessaging.instance.getInitialMessage().then((tin) {
      if (tin != null && mounted) _chonTab(_tabThongBao);
    });
  }

  @override
  void dispose() {
    _hoiDinhKy?.cancel();
    _khiCoTin?.cancel();
    _khiBamTin?.cancel();
    DangerWatcher.dung(); // đăng xuất -> tắt theo dõi vị trí
    super.dispose();
  }

  Future<void> _xinQuyenViTri() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      if (await Geolocator.checkPermission() == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {}
  }

  Future<void> _demChuaDoc() async {
    if (_tab == _tabThongBao) return; // đang xem thông báo thì không cần hiện số
    final so = await ApiService.getUnreadCount();
    if (!mounted || so == null) return;
    setState(() => _chuaDoc = so);
  }

  void _khiNhanThongBao(RemoteMessage tin) {
    if (!mounted) return;
    if (_tab == _tabThongBao) {
      setState(() => _lanMo[_tabThongBao]++); // đang xem thì tải lại danh sách
    } else {
      _demChuaDoc();
    }

    // App ĐANG MỞ: Android không tự hiện thông báo, nên tự hiện thanh báo ở đáy màn hình
    final n = tin.notification;
    if (n == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${n.title ?? ''}\n${n.body ?? ''}'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: 'XEM', onPressed: () => _chonTab(_tabThongBao)),
    ));
  }

  void _chonTab(int i) {
    setState(() {
      // Thông báo, Lịch sử, Tài khoản: mỗi lần bấm vào thì tải dữ liệu mới
      if (i >= _tabThongBao) _lanMo[i]++;
      _tab = i;
      _daMo.add(i);
      if (i == _tabThongBao) _chuaDoc = 0; // màn Thông báo tự đánh dấu đã đọc trên server
    });
  }

  // Gửi báo cáo thành công -> chuyển sang Lịch sử để thấy báo cáo vừa gửi
  void _khiGuiXong() => _chonTab(_tabLichSu);

  Widget _man(int i) {
    if (!_daMo.contains(i)) return const SizedBox.shrink();
    switch (i) {
      case _tabBanDo:
        return const MapScreen();
      case _tabBaoCao:
        return ReportScreen(onDaGui: _khiGuiXong);
      case _tabThongBao:
        return NotificationsScreen(key: ValueKey('thongbao_${_lanMo[i]}'));
      case _tabLichSu:
        return MyReportsScreen(key: ValueKey('lichsu_${_lanMo[i]}'));
      default:
        return ProfileScreen(key: ValueKey('taikhoan_${_lanMo[_tabTaiKhoan]}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Nút Back của Android: đang ở tab khác thì về Bản đồ, đang ở Bản đồ thì thoát app
    return PopScope(
      canPop: _tab == _tabBanDo,
      onPopInvoked: (daThoat) {
        if (!daThoat) _chonTab(_tabBanDo);
      },
      child: Scaffold(
        // IndexedStack giữ nguyên các tab đã mở: đang điền dở báo cáo,
        // qua xem bản đồ rồi quay lại vẫn còn
        body: IndexedStack(index: _tab, children: List.generate(5, _man)),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _tab,
          onTap: _chonTab,
          type: BottomNavigationBarType.fixed, // 5 tab vẫn hiện đủ chữ
          selectedItemColor: Colors.blue,
          unselectedItemColor: Colors.grey,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              activeIcon: Icon(Icons.map),
              label: 'Bản đồ',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.add_a_photo_outlined),
              activeIcon: Icon(Icons.add_a_photo),
              label: 'Báo cáo',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: _chuaDoc > 0,
                label: Text(_chuaDoc > 99 ? '99+' : '$_chuaDoc'),
                child: const Icon(Icons.notifications_outlined),
              ),
              activeIcon: const Icon(Icons.notifications),
              label: 'Thông báo',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.history),
              label: 'Lịch sử',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Tài khoản',
            ),
          ],
        ),
      ),
    );
  }
}