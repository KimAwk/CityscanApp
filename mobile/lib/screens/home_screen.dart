import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../guide_content.dart';
import '../services/api_service.dart';
import '../services/cap_nhat_app.dart'; // [PHIÊN 25]
import '../services/danger_watcher.dart';
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/notification_bell.dart' show dangKyThongBaoDay;
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import 'map_screen.dart';
import 'my_reports_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'report_screen.dart';

// [PHIÊN 10] MÀN KHUNG CHÍNH của người dùng thường: thanh điều hướng 5 tab ở dưới
// Bản đồ (mặc định) · Báo cáo · Thông báo · Lịch sử · Tài khoản
// [PHIÊN 11] Lần đầu dùng: giới thiệu app + hướng dẫn từng tab
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  static const int _tabBanDo = 0;
  static const int _tabBaoCao = 1;
  static const int _tabThongBao = 2;
  static const int _tabLichSu = 3;
  static const int _tabTaiKhoan = 4;

  // [PHIÊN 11] Khóa lưu trong máy: đã xem hướng dẫn chưa
  static const String _khoaDaXemHuongDan = 'da_xem_huong_dan_v1';

  int _tab = _tabBanDo;
  final Set<int> _daMo = {_tabBanDo};          // tab chưa mở lần nào thì chưa tạo, đỡ tốn tài nguyên
  final List<int> _lanMo = List.filled(5, 0);  // tăng số này -> tab được tạo lại -> tải dữ liệu mới
  int _chuaDoc = 0;                            // số thông báo chưa đọc, hiện trên icon tab
  int? _buoc;                                  // [PHIÊN 11] bước hướng dẫn đang hiện, null = không

  // [PHIÊN 16] Đổi tab: màn mới hiện dần và trượt nhẹ lên (màn cũ vẫn giữ nguyên trạng thái)
  late final AnimationController _doiTab = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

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
      await _kiemTraLanDau(); // [PHIÊN 11] xin quyền xong mới giới thiệu, tránh chồng hộp thoại
      if (mounted) await CapNhatApp.tuKiemTra(context); // [PHIÊN 25] có bản mới thì hỏi cập nhật
    });
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demChuaDoc());
    // [PHIÊN 19] Bấm 1 sự cố trong danh sách "quanh bạn" (từ thanh cảnh báo): mở tab Bản đồ,
    // bản đồ tự đưa tới đúng sự cố (nghe suCoCanXemTrenBanDo)
    DangerWatcher.khiMoTrenBanDo = (_) {
      if (mounted) _chonTab(_tabBanDo);
    };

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
    _doiTab.dispose();
    DangerWatcher.khiMoTrenBanDo = null;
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
    hienThongBaoNhanh(
      context,
      n.body ?? '',
      tieuDe: n.title,
      loai: LoaiThongBao.thongTin,
      thoiGian: const Duration(seconds: 6),
      nutHanhDong: 'Xem',
      khiBam: () => _chonTab(_tabThongBao),
    );
  }

  void _chonTab(int i) {
    if (i != _tab && !giamChuyenDong(context)) _doiTab.forward(from: 0);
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

  // ================= [PHIÊN 11] HƯỚNG DẪN LẦN ĐẦU =================

  // Chưa xem hướng dẫn trên máy này thì hiện giới thiệu, rồi hướng dẫn từng tab
  Future<void> _kiemTraLanDau() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_khoaDaXemHuongDan) == true) return;
    } catch (_) {}
    if (!mounted) return;
    await _xemLaiHuongDan();
  }

  // Dùng cho cả lần đầu và nút "Xem lại hướng dẫn" trong tab Tài khoản
  Future<void> _xemLaiHuongDan() async {
    await _hienGioiThieu();
    if (mounted) _denBuoc(0);
  }

  // Bảng giới thiệu app, bắt buộc bấm "Đã hiểu"
  Future<void> _hienGioiThieu() => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LogoCityScan(size: 48),
              SizedBox(height: 14),
              Text(kGioiThieuTieuDe),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(kGioiThieuMoDau, style: TextStyle(fontSize: 15)),
                const SizedBox(height: 16),
                ...kGioiThieuTinhNang.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OBieuTuong(m.icon, AppColors.xanh, size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.tieuDe,
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text(m.moTa,
                                    style: const TextStyle(fontSize: 13.5, color: AppColors.chu2)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đã hiểu'),
              ),
            ),
          ],
        ),
      );

  // Chuyển tới bước b: mở đúng tab đó để người dùng thấy màn hình thật
  void _denBuoc(int b) {
    _chonTab(b);
    setState(() => _buoc = b);
  }

  // Bỏ qua hoặc xem hết: ghi nhớ đã xem, về tab Bản đồ
  Future<void> _ketThucHuongDan() async {
    setState(() => _buoc = null);
    _chonTab(_tabBanDo);
    hienThongBaoNhanh(
      context,
      'Quên chức năng nào thì bấm biểu tượng ? ở góc trên mỗi màn hình nhé!',
      tieuDe: 'Sẵn sàng rồi',
      loai: LoaiThongBao.thanhCong,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_khoaDaXemHuongDan, true);
    } catch (_) {}
  }

  // Lớp tối mờ phủ lên màn hình + thẻ giải thích + mũi tên chỉ xuống tab đang nói tới
  Widget _lopHuongDan() {
    final buoc = _buoc!;
    final muc = kBuocHuongDan[buoc];
    final cuoi = buoc == kBuocHuongDan.length - 1;

    return Positioned.fill(
      child: GestureDetector(
        onTap: () {}, // chặn bấm nhầm vào màn hình phía sau
        child: Container(
          color: AppColors.nhua.withValues(alpha: 0.72), // lớp tối mờ, vẫn thấy màn hình phía sau
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // [PHIÊN 16] Mỗi bước hướng dẫn: thẻ trượt lên + hiện dần
              KeyedSubtree(
                key: ValueKey('huong_dan_$buoc'),
                child: XuatHien(
                doTruot: 28,
                thuNho: 0.04,
                child: Card(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.boBang)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          OBieuTuong(muc.icon, AppColors.xanh, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(muc.tieuDe,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(muc.moTa, style: const TextStyle(fontSize: 15, height: 1.4)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          // Chấm tiến độ: chấm của bước đang xem kéo dài thành vạch
                          ...List.generate(
                            kBuocHuongDan.length,
                            (i) => AnimatedContainer(
                              duration: Nhip.vua,
                              curve: Nhip.ra,
                              margin: const EdgeInsets.only(right: 5),
                              width: i == buoc ? 20 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: i <= buoc ? AppColors.xanh : AppColors.vien,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (!cuoi)
                            TextButton(
                              onPressed: _ketThucHuongDan,
                              child: const Text('Bỏ qua'),
                            ),
                          const SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: cuoi ? _ketThucHuongDan : () => _denBuoc(buoc + 1),
                            child: Text(cuoi ? 'Bắt đầu sử dụng' : 'Tiếp'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              ),
              ),
              // Chia đều 5 ô theo 5 tab, mũi tên nằm đúng ô của tab đang giới thiệu
              Row(
                children: List.generate(
                  kBuocHuongDan.length,
                  (i) => Expanded(
                    child: i == buoc
                        ? const Icon(Icons.arrow_drop_down, color: Colors.white, size: 64)
                        : const SizedBox(height: 64),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===============================================================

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
        return ProfileScreen(
          key: ValueKey('taikhoan_${_lanMo[_tabTaiKhoan]}'),
          onXemHuongDan: _xemLaiHuongDan, // [PHIÊN 11]
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Nút Back của Android: đang hướng dẫn thì bỏ qua hướng dẫn;
    // đang ở tab khác thì về Bản đồ; đang ở Bản đồ thì thoát app
    return PopScope(
      canPop: _buoc == null && _tab == _tabBanDo,
      onPopInvoked: (daThoat) {
        if (daThoat) return;
        if (_buoc != null) {
          _ketThucHuongDan();
        } else {
          _chonTab(_tabBanDo);
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // IndexedStack giữ nguyên các tab đã mở: đang điền dở báo cáo,
            // qua xem bản đồ rồi quay lại vẫn còn
            FadeTransition(
              opacity: CurvedAnimation(parent: _doiTab, curve: Curves.easeOut),
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.018), end: Offset.zero)
                    .animate(CurvedAnimation(parent: _doiTab, curve: Nhip.ra)),
                child: IndexedStack(index: _tab, children: List.generate(5, _man)),
              ),
            ),
            if (_buoc != null) _lopHuongDan(), // [PHIÊN 11]
          ],
        ),
        // [PHIÊN 16] 5 tab cùng một kiểu, không làm nổi riêng tab Báo cáo
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.vien)),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            // Đang hướng dẫn mà bấm tab thì nhảy tới bước của tab đó
            onDestinationSelected: (i) => _buoc == null ? _chonTab(i) : _denBuoc(i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map_rounded),
                label: 'Bản đồ',
              ),
              const NavigationDestination(
                icon: Icon(Icons.add_a_photo_outlined),
                selectedIcon: Icon(Icons.add_a_photo_rounded),
                label: 'Báo cáo',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: _chuaDoc > 0,
                  label: Text(_chuaDoc > 99 ? '99+' : '$_chuaDoc'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: _chuaDoc > 0,
                  label: Text(_chuaDoc > 99 ? '99+' : '$_chuaDoc'),
                  child: const Icon(Icons.notifications_rounded),
                ),
                label: 'Thông báo',
              ),
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Lịch sử',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Tài khoản',
              ),
            ],
          ),
        ),
      ),
    );
  }
}