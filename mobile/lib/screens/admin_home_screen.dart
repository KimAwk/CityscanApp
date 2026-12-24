import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart'; // [PHIÊN 15]

import '../services/api_service.dart';
import '../widgets/notification_bell.dart' show dangKyThongBaoDay; // [PHIÊN 21]
import 'admin_dashboard_screen.dart';
import 'admin_screen.dart';
import 'admin_users_screen.dart'; // [PHIÊN 27]
import 'coordination_screen.dart'; // [PHIÊN 21]
import 'manager_dashboard_screen.dart'; // [PHIÊN 14]
import 'map_screen.dart';
import 'profile_screen.dart';
import '../services/danger_watcher.dart'; // [PHIÊN 19]
import '../services/cap_nhat_app.dart'; // [PHIÊN 26]

// [PHIÊN 13] MÀN KHUNG CỦA QUẢN TRỊ: các tab ở dưới, đồng bộ kiểu với màn người dùng
// [PHIÊN 21] Theo vai trò:
//   Kiểm duyệt viên : Tổng quan · Điều phối · Duyệt (chờ duyệt + chờ nghiệm thu) · Bản đồ · Tài khoản
//   Ban quản lý     : Dashboard · Duyệt · Bản đồ · Tài khoản (điều phối là việc của Kiểm duyệt viên)
//                     (Dashboard mở đầu tiên: đây là màn hội đồng / lãnh đạo xem)
// [PHIÊN 27] Ban quản lý: Dashboard · Duyệt · Tài khoản (quản lý mọi tài khoản, cấp quyền) · Bản đồ · Cá nhân
class AdminHomeScreen extends StatefulWidget {
  final bool laBanQuanLy; // true = Ban quản lý
  const AdminHomeScreen({super.key, this.laBanQuanLy = false});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

// Các tab có thể có. Thứ tự hiển thị lấy theo danh sách _cacTab bên dưới
enum _Tab { tongQuan, dashboard, dieuPhoi, duyet, nguoiDung, banDo, taiKhoan }

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  late final List<_Tab> _cacTab = widget.laBanQuanLy
      ? const [_Tab.dashboard, _Tab.duyet, _Tab.nguoiDung, _Tab.banDo, _Tab.taiKhoan]
      : const [_Tab.tongQuan, _Tab.dieuPhoi, _Tab.duyet, _Tab.banDo, _Tab.taiKhoan];

  late _Tab _tab = _cacTab.first;
  late final Set<_Tab> _daMo = {_cacTab.first}; // tab chưa mở thì chưa tạo
  // Tăng số -> tab tạo lại -> tải dữ liệu mới
  final Map<_Tab, int> _lanMo = {for (final t in _Tab.values) t: 0};
  int _choDuyet = 0; // chờ duyệt + chờ nghiệm thu: số đỏ trên tab Duyệt
  int _quaHan = 0; // [PHIÊN 21] số đỏ trên tab Điều phối
  Timer? _hoiDinhKy;

  // [PHIÊN 13B] Lọc sẵn khi mở tab Duyệt từ ô số liệu ở Tổng quan
  String? _locMuc;
  int _tabDuyetBanDau = 0;

  @override
  void initState() {
    super.initState();
    _demChoDuyet();
    _hoiDinhKy = Timer.periodic(const Duration(seconds: 60), (_) => _demChoDuyet());
    // [PHIÊN 21] Nhân sự nhận thông báo đẩy: có việc chờ nghiệm thu, sự cố quá hạn...
    // [PHIÊN 26] Kiểm duyệt viên / Ban quản lý cũng được hỏi cập nhật khi có bản mới
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await dangKyThongBaoDay();
      if (mounted) await CapNhatApp.tuKiemTra(context);
    });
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
    final sc = tk['incidents'] ?? {};
    int so(dynamic x) => (x as num?)?.toInt() ?? 0;
    setState(() {
      // [PHIÊN 25] + yêu cầu kiểm tra lại đang chờ mình xem
      _choDuyet = so(sc['pending_review']) + so(sc['pending_verification']) + so(tk['appeals_pending']);
      _quaHan = so(sc['overdue']);
    });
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
      _Tab.dieuPhoi => CoordinationScreen(
        key: ValueKey('dieuphoi_${_lanMo[t]}'),
        onThayDoi: _demChoDuyet,
      ),
      _Tab.duyet => AdminScreen(
        key: ValueKey('duyet_${_lanMo[t]}'),
        locMucBanDau: _locMuc,
        tabBanDau: _tabDuyetBanDau,
        laBanQuanLy: widget.laBanQuanLy,
      ),
      _Tab.nguoiDung => AdminUsersScreen(key: ValueKey('nguoidung_${_lanMo[t]}')), // [PHIÊN 27]
      _Tab.banDo => const MapScreen(),
      _Tab.taiKhoan => ProfileScreen(key: ValueKey('taikhoan_${_lanMo[t]}')),
    };
  }

  Widget _so(int so, Widget icon) =>
      Badge(isLabelVisible: so > 0, label: Text(so > 99 ? '99+' : '$so'), child: icon);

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
    _Tab.dieuPhoi => NavigationDestination(
      icon: _so(_quaHan, const Icon(Icons.hub_outlined)),
      selectedIcon: _so(_quaHan, const Icon(Icons.hub_rounded)),
      label: 'Điều phối',
    ),
    _Tab.duyet => NavigationDestination(
      icon: _so(_choDuyet, const Icon(Icons.fact_check_outlined)),
      selectedIcon: _so(_choDuyet, const Icon(Icons.fact_check_rounded)),
      label: 'Duyệt',
    ),
    _Tab.banDo => const NavigationDestination(
      icon: Icon(Icons.map_outlined),
      selectedIcon: Icon(Icons.map_rounded),
      label: 'Bản đồ',
    ),
    _Tab.nguoiDung => const NavigationDestination(
      icon: Icon(Icons.manage_accounts_outlined),
      selectedIcon: Icon(Icons.manage_accounts_rounded),
      label: 'Tài khoản',
    ),
    // [PHIÊN 27] Ban quản lý đã có tab "Tài khoản" (mọi tài khoản) nên tab hồ sơ riêng gọi là "Cá nhân"
    _Tab.taiKhoan => NavigationDestination(
      icon: const Icon(Icons.person_outline_rounded),
      selectedIcon: const Icon(Icons.person_rounded),
      label: widget.laBanQuanLy ? 'Cá nhân' : 'Tài khoản',
    ),
  };

  // [PHIÊN 27] Màn rộng (web trên máy tính): thanh điều hướng bên trái thay cho thanh dưới.
  // Danh sách (Tổng quan, Điều phối, Duyệt, Tài khoản) nằm giữa, rộng tối đa 1100;
  // Dashboard và Bản đồ dùng hết bề ngang
  Widget _manRong(int viTri) {
    final moRong = MediaQuery.sizeOf(context).width >= 1280; // đủ chỗ thì hiện chữ cạnh biểu tượng
    Widget gioiHan(_Tab t, Widget w) => t == _Tab.dashboard || t == _Tab.banDo
        ? w
        : ColoredBox(
            color: const Color(0xFFE6E9EC),
            child: Center(
              child: ConstrainedBox(
                // Bảng tài khoản cần rộng hơn danh sách thẻ
                constraints: BoxConstraints(maxWidth: t == _Tab.nguoiDung ? 1400 : 1100),
                child: Material(elevation: 2, child: w),
              ),
            ),
          );
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: moRong,
            minExtendedWidth: 220,
            selectedIndex: viTri,
            onDestinationSelected: (i) => _bamThanhDuoi(_cacTab[i]),
            labelType: moRong ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LogoCityScan(size: 36),
                  if (moRong) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('CityScan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(
                          widget.laBanQuanLy ? 'Ban quản lý' : 'Kiểm duyệt viên',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            destinations: [
              for (final t in _cacTab)
                () {
                  final d = _nutTab(t);
                  return NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon,
                    label: Text(d.label),
                  );
                }(),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1, color: AppColors.vien),
          Expanded(
            child: IndexedStack(
              index: viTri,
              children: [for (final t in _cacTab) gioiHan(t, _man(t))],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viTri = _cacTab.indexOf(_tab);
    if (MediaQuery.sizeOf(context).width >= 1000) return _manRong(viTri); // [PHIÊN 27]

    // Nút Back: đang ở tab khác thì về tab đầu, đang ở tab đầu thì thoát app
    return PopScope(
      canPop: _tab == _cacTab.first,
      onPopInvokedWithResult: (daThoat, _) {
        if (!daThoat) _chonTab(_cacTab.first);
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
