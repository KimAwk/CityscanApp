import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/api_service.dart';
import '../services/cap_nhat_app.dart'; // [PHIÊN 26]
import '../services/danger_watcher.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/notification_bell.dart' show dangKyThongBaoDay;
import '../widgets/su_co_quanh_ban.dart' show suCoCanXemTrenBanDo;
import 'field_tasks_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';

// [PHIÊN 21] MÀN KHUNG CỦA NHÂN VIÊN HIỆN TRƯỜNG
//   Việc cần làm (chờ nhận, xếp theo mức nguy hiểm + hạn) · Việc của tôi · Bản đồ · Tài khoản
// Luồng: nhận việc -> tới hiện trường sửa -> chụp ảnh sau khi sửa tại chỗ (GPS trong 50 m)
//        -> chờ Kiểm duyệt viên nghiệm thu (không đạt thì việc quay lại "Việc của tôi" kèm lý do)
class FieldHomeScreen extends StatefulWidget {
  const FieldHomeScreen({super.key});

  @override
  State<FieldHomeScreen> createState() => _FieldHomeScreenState();
}

class _FieldHomeScreenState extends State<FieldHomeScreen> with SingleTickerProviderStateMixin {
  static const int _tabCanLam = 0;
  static const int _tabCuaToi = 1;
  static const int _tabBanDo = 2;
  static const int _tabTaiKhoan = 3;

  int _tab = _tabCanLam;
  final Set<int> _daMo = {_tabCanLam};
  final List<int> _lanMo = List.filled(4, 0);
  int _soChoNhan = 0;
  int _soCuaToi = 0;
  Timer? _hoiDinhKy;

  late final AnimationController _doiTab = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _xinQuyenViTri(); // nhân viên cần GPS để chụp ảnh nghiệm thu
      await dangKyThongBaoDay(); // nhận thông báo được giao việc / nghiệm thu không đạt
      if (mounted) await CapNhatApp.tuKiemTra(context); // [PHIÊN 26] có bản mới thì hỏi cập nhật
    });
    _demViec();
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demViec());
    DangerWatcher.khiMoTrenBanDo = (_) {
      if (mounted) _chonTab(_tabBanDo);
    };
  }

  @override
  void dispose() {
    _hoiDinhKy?.cancel();
    _doiTab.dispose();
    DangerWatcher.khiMoTrenBanDo = null;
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

  // Số trên tab: việc chờ nhận, việc đang giữ
  Future<void> _demViec() async {
    final kq = await ApiService.getTasks('mine');
    if (!mounted || kq['success'] != true) return;
    final dem = Map<String, dynamic>.from(kq['data']['counts'] ?? {});
    setState(() {
      _soChoNhan = (dem['open'] as num?)?.toInt() ?? 0;
      _soCuaToi = (dem['mine'] as num?)?.toInt() ?? 0;
    });
  }

  void _chonTab(int i) {
    if (i != _tab && !giamChuyenDong(context)) _doiTab.forward(from: 0);
    setState(() {
      // Mở lại danh sách việc / tài khoản thì tải số liệu mới; bản đồ giữ nguyên
      if (i != _tabBanDo) _lanMo[i]++;
      _tab = i;
      _daMo.add(i);
    });
    _demViec();
  }

  // Bấm "Xem trên bản đồ" ở 1 việc: chuyển sang tab Bản đồ và đưa tới đúng chỗ
  void _xemTrenBanDo(dynamic viec) {
    _chonTab(_tabBanDo);
    suCoCanXemTrenBanDo.value = viec;
  }

  Widget _man(int i) {
    if (!_daMo.contains(i)) return const SizedBox.shrink();
    return switch (i) {
      _tabCanLam => FieldTasksScreen(
        key: ValueKey('canlam_${_lanMo[i]}'),
        cuaToi: false,
        onXemBanDo: _xemTrenBanDo,
        onThayDoi: () {
          _demViec();
          setState(() => _lanMo[_tabCuaToi]++); // vừa nhận việc: "Việc của tôi" tải lại
        },
        onMoViecCuaToi: () => _chonTab(_tabCuaToi),
      ),
      _tabCuaToi => FieldTasksScreen(
        key: ValueKey('cuatoi_${_lanMo[i]}'),
        cuaToi: true,
        onXemBanDo: _xemTrenBanDo,
        onThayDoi: _demViec,
        onMoViecCanLam: () => _chonTab(_tabCanLam),
      ),
      _tabBanDo => const MapScreen(),
      _tabTaiKhoan => ProfileScreen(key: ValueKey('taikhoan_${_lanMo[i]}')),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _soTren(int so, Widget icon) =>
      Badge(isLabelVisible: so > 0, label: Text(so > 99 ? '99+' : '$so'), child: icon);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == _tabCanLam,
      onPopInvokedWithResult: (daThoat, _) {
        if (!daThoat) _chonTab(_tabCanLam);
      },
      child: Scaffold(
        body: FadeTransition(
          opacity: CurvedAnimation(parent: _doiTab, curve: Curves.easeOut),
          child: IndexedStack(index: _tab, children: List.generate(4, _man)),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.vien)),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _chonTab,
            destinations: [
              NavigationDestination(
                icon: _soTren(_soChoNhan, const Icon(Icons.assignment_outlined)),
                selectedIcon: _soTren(_soChoNhan, const Icon(Icons.assignment_rounded)),
                label: 'Việc cần làm',
              ),
              NavigationDestination(
                icon: _soTren(_soCuaToi, const Icon(Icons.construction_outlined)),
                selectedIcon: _soTren(_soCuaToi, const Icon(Icons.construction_rounded)),
                label: 'Việc của tôi',
              ),
              const NavigationDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map_rounded),
                label: 'Bản đồ',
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
