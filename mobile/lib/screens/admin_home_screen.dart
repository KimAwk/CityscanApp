import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'admin_dashboard_screen.dart';
import 'admin_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';

// [PHIÊN 13] MÀN KHUNG CỦA ADMIN: 4 tab ở dưới, đồng bộ kiểu với màn người dùng
// Tổng quan · Duyệt · Bản đồ · Tài khoản
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  static const int _tabTongQuan = 0;
  static const int _tabDuyet = 1;
  static const int _tabBanDo = 2;
  static const int _tabTaiKhoan = 3;

  int _tab = _tabTongQuan;
  final Set<int> _daMo = {_tabTongQuan};        // tab chưa mở thì chưa tạo
  final List<int> _lanMo = List.filled(4, 0);   // tăng số -> tab tạo lại -> tải dữ liệu mới
  int _choDuyet = 0;                            // số sự cố chờ duyệt, hiện đỏ trên tab Duyệt
  Timer? _hoiDinhKy;

  // [PHIÊN 13B] Lọc sẵn khi mở tab Duyệt từ ô số liệu ở Tổng quan
  String? _locMuc;
  int _tabDuyetBanDau = 0;

  @override
  void initState() {
    super.initState();
    _demChoDuyet();
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demChoDuyet());
  }

  @override
  void dispose() {
    _hoiDinhKy?.cancel();
    super.dispose();
  }

  Future<void> _demChoDuyet() async {
    final tk = await ApiService.getAdminStats();
    if (!mounted || tk == null) return;
    setState(() =>
        _choDuyet = (tk['incidents']?['pending_review'] as num?)?.toInt() ?? 0);
  }

  void _chonTab(int i) {
    setState(() {
      if (i != _tabBanDo) _lanMo[i]++; // mở lại tab thì tải số liệu mới (bản đồ giữ nguyên)
      _tab = i;
      _daMo.add(i);
    });
    _demChoDuyet();
  }

  // Bấm tab Duyệt ở thanh dưới: bỏ lọc, mở tab "Chờ duyệt"
  void _bamThanhDuoi(int i) {
    if (i == _tabDuyet) {
      _locMuc = null;
      _tabDuyetBanDau = 0;
    }
    _chonTab(i);
  }

  // Bấm ô số liệu ở Tổng quan: mở tab Duyệt với bộ lọc tương ứng
  void _moDuyet(String? locMuc, int tab) {
    _locMuc = locMuc;
    _tabDuyetBanDau = tab;
    _chonTab(_tabDuyet);
  }

  Widget _man(int i) {
    if (!_daMo.contains(i)) return const SizedBox.shrink();
    switch (i) {
      case _tabTongQuan:
        return AdminDashboardScreen(
          key: ValueKey('tongquan_${_lanMo[i]}'),
          onMoDuyet: _moDuyet,
        );
      case _tabDuyet:
        return AdminScreen(
          key: ValueKey('duyet_${_lanMo[i]}'),
          locMucBanDau: _locMuc,
          tabBanDau: _tabDuyetBanDau,
        );
      case _tabBanDo:
        return const MapScreen();
      default:
        return ProfileScreen(key: ValueKey('taikhoan_${_lanMo[_tabTaiKhoan]}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Nút Back: đang ở tab khác thì về Tổng quan, đang ở Tổng quan thì thoát app
    return PopScope(
      canPop: _tab == _tabTongQuan,
      onPopInvoked: (daThoat) {
        if (!daThoat) _chonTab(_tabTongQuan);
      },
      child: Scaffold(
        body: IndexedStack(index: _tab, children: List.generate(4, _man)),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _tab,
          onTap: _bamThanhDuoi,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: Colors.blue,
          unselectedItemColor: Colors.grey,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard),
              label: 'Tổng quan',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: _choDuyet > 0,
                label: Text(_choDuyet > 99 ? '99+' : '$_choDuyet'),
                child: const Icon(Icons.fact_check_outlined),
              ),
              activeIcon: const Icon(Icons.fact_check),
              label: 'Duyệt',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              activeIcon: Icon(Icons.map),
              label: 'Bản đồ',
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