import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart'; // [PHIÊN 15]

import '../services/api_service.dart';
import 'admin_dashboard_screen.dart';
import 'admin_screen.dart';
import 'manager_dashboard_screen.dart'; // [PHIÊN 14]
import 'map_screen.dart';
import 'profile_screen.dart';
import '../services/danger_watcher.dart'; // [PHIÊN 19]

// [PHIÊN 13] MÀN KHUNG CỦA QUẢN TRỊ: các tab ở dưới, đồng bộ kiểu với màn người dùng
//   Quản trị viên : Tổng quan · Duyệt · Bản đồ · Tài khoản
// [PHIÊN 14] Ban quản lý: Tổng quan · Dashboard · Duyệt · Bản đồ · Tài khoản
class AdminHomeScreen extends StatefulWidget {
  final bool laBanQuanLy; // [PHIÊN 14] true = có thêm tab Dashboard điều hành
  const AdminHomeScreen({super.key, this.laBanQuanLy = false});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

// [PHIÊN 14] Các tab có thể có. Thứ tự hiển thị lấy theo danh sách _cacTab bên dưới
enum _Tab { tongQuan, dashboard, duyet, banDo, taiKhoan }

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  // [PHIÊN 14] Danh sách tab theo quyền: chỉ Ban quản lý có tab Dashboard
  late final List<_Tab> _cacTab = [
    _Tab.tongQuan,
    if (widget.laBanQuanLy) _Tab.dashboard,
    _Tab.duyet,
    _Tab.banDo,
    _Tab.taiKhoan,
  ];

  _Tab _tab = _Tab.tongQuan;
  final Set<_Tab> _daMo = {_Tab.tongQuan}; // tab chưa mở thì chưa tạo
  // Tăng số -> tab tạo lại -> tải dữ liệu mới
  final Map<_Tab, int> _lanMo = {for (final t in _Tab.values) t: 0};
  int _choDuyet = 0; // số sự cố chờ duyệt, hiện đỏ trên tab Duyệt
  Timer? _hoiDinhKy;

  // [PHIÊN 13B] Lọc sẵn khi mở tab Duyệt từ ô số liệu ở Tổng quan
  String? _locMuc;
  int _tabDuyetBanDau = 0;

  @override
  void initState() {
    super.initState();
    _demChoDuyet();
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demChoDuyet());
    // [PHIÊN 19] Bấm 1 sự cố trong danh sách "quanh bạn" (từ thanh cảnh báo): mở tab Bản đồ
    DangerWatcher.khiMoTrenBanDo = (_) {
      if (mounted) _chonTab(_Tab.banDo);
    };
  }

  @override
  void dispose() {
    _hoiDinhKy?.cancel();
    DangerWatcher.khiMoTrenBanDo = null;
    super.dispose();
  }

  Future<void> _demChoDuyet() async {
    final tk = await ApiService.getAdminStats();
    if (!mounted || tk == null) return;
    setState(() => _choDuyet = (tk['incidents']?['pending_review'] as num?)?.toInt() ?? 0);
  }

  void _chonTab(_Tab t) {
    setState(() {
      // Mở lại tab thì tải số liệu mới.
      // Bản đồ và Dashboard giữ nguyên (Dashboard giữ kỳ đang chọn, kéo xuống để tải lại)
      if (t != _Tab.banDo && t != _Tab.dashboard) _lanMo[t] = _lanMo[t]! + 1;
      _tab = t;
      _daMo.add(t);
    });
    _demChoDuyet();
  }

  // Bấm tab Duyệt ở thanh dưới: bỏ lọc, mở tab "Chờ duyệt"
  void _bamThanhDuoi(_Tab t) {
    if (t == _Tab.duyet) {
      _locMuc = null;
      _tabDuyetBanDau = 0;
    }
    _chonTab(t);
  }

  // Bấm ô số liệu ở Tổng quan: mở tab Duyệt với bộ lọc tương ứng
  void _moDuyet(String? locMuc, int tab) {
    _locMuc = locMuc;
    _tabDuyetBanDau = tab;
    _chonTab(_Tab.duyet);
  }

  Widget _man(_Tab t) {
    if (!_daMo.contains(t)) return const SizedBox.shrink();
    return switch (t) {
      _Tab.tongQuan => AdminDashboardScreen(
        key: ValueKey('tongquan_${_lanMo[t]}'),
        onMoDuyet: _moDuyet,
      ),
      _Tab.dashboard => const ManagerDashboardScreen(), // [PHIÊN 14]
      _Tab.duyet => AdminScreen(
        key: ValueKey('duyet_${_lanMo[t]}'),
        locMucBanDau: _locMuc,
        tabBanDau: _tabDuyetBanDau,
      ),
      _Tab.banDo => const MapScreen(),
      _Tab.taiKhoan => ProfileScreen(key: ValueKey('taikhoan_${_lanMo[t]}')),
    };
  }

  // [PHIÊN 15] Thanh dưới kiểu Material 3 (NavigationBar), cùng kiểu với màn người dùng
  NavigationDestination _nutTab(_Tab t) => switch (t) {
    _Tab.tongQuan => const NavigationDestination(
      icon: Icon(Icons.space_dashboard_outlined),
      selectedIcon: Icon(Icons.space_dashboard_rounded),
      label: 'Tổng quan',
    ),
    _Tab.dashboard => const NavigationDestination(
      icon: Icon(Icons.insights_outlined),
      selectedIcon: Icon(Icons.insights_rounded),
      label: 'Dashboard',
    ),
    _Tab.duyet => NavigationDestination(
      icon: Badge(
        isLabelVisible: _choDuyet > 0,
        label: Text(_choDuyet > 99 ? '99+' : '$_choDuyet'),
        child: const Icon(Icons.fact_check_outlined),
      ),
      selectedIcon: Badge(
        isLabelVisible: _choDuyet > 0,
        label: Text(_choDuyet > 99 ? '99+' : '$_choDuyet'),
        child: const Icon(Icons.fact_check_rounded),
      ),
      label: 'Duyệt',
    ),
    _Tab.banDo => const NavigationDestination(
      icon: Icon(Icons.map_outlined),
      selectedIcon: Icon(Icons.map_rounded),
      label: 'Bản đồ',
    ),
    _Tab.taiKhoan => const NavigationDestination(
      icon: Icon(Icons.person_outline_rounded),
      selectedIcon: Icon(Icons.person_rounded),
      label: 'Tài khoản',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final viTri = _cacTab.indexOf(_tab);

    // Nút Back: đang ở tab khác thì về Tổng quan, đang ở Tổng quan thì thoát app
    return PopScope(
      canPop: _tab == _Tab.tongQuan,
      onPopInvokedWithResult: (daThoat, _) {
        if (!daThoat) _chonTab(_Tab.tongQuan);
      },
      child: Scaffold(
        body: IndexedStack(index: viTri, children: _cacTab.map(_man).toList()),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.vien)),
          ),
          child: NavigationBar(
            selectedIndex: viTri,
            onDestinationSelected: (i) => _bamThanhDuoi(_cacTab[i]),
            destinations: _cacTab.map(_nutTab).toList(),
          ),
        ),
      ),
    );
  }
}
