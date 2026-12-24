import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'services/auth_storage.dart';
import 'services/dang_nhap_google.dart'; // [PHIÊN 24]
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';       // [PHIÊN 10] user vào màn khung có thanh tab
import 'screens/admin_home_screen.dart'; // [PHIÊN 13] admin vào màn khung có thanh tab
import 'screens/field_home_screen.dart'; // [PHIÊN 21] nhân viên hiện trường
import 'app_constants.dart';
import 'screens/web_chi_nhan_su_screen.dart'; // [PHIÊN 27]

// Điều hướng chung cho cả app: vào màn chính theo quyền, đăng xuất
class AppNavigator {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static bool _dangDangXuat = false;

  // Mở màn chính theo quyền và xóa các màn trước đó
  // (bấm Back sẽ không quay lại màn đăng nhập/đăng ký)
  // [PHIÊN 14] Quản trị viên và Ban quản lý cùng vào màn quản trị; Ban quản lý có thêm tab Dashboard
  // [PHIÊN 21] 4 vai trò, mỗi vai trò 1 màn khung riêng:
  //   Người dân -> HomeScreen (giữ nguyên) · Nhân viên hiện trường -> FieldHomeScreen
  //   Kiểm duyệt viên -> AdminHomeScreen · Ban quản lý -> AdminHomeScreen(laBanQuanLy)
  static void openHome(Map<String, dynamic> user) {
    final role = chuanHoaRole(user['role']?.toString());
    // [PHIÊN 27] Bản web chỉ dành cho Kiểm duyệt viên và Ban quản lý
    final chiDungApp = kIsWeb && role != 'moderator' && role != 'manager';
    final Widget home = chiDungApp ? const WebChiNhanSuScreen() : switch (role) {
      'field_officer' => const FieldHomeScreen(),
      'moderator' => const AdminHomeScreen(),
      'manager' => const AdminHomeScreen(laBanQuanLy: true),
      _ => const HomeScreen(),
    };
    navigatorKey.currentState?.pushAndRemoveUntil(
      // [PHIÊN 27] Có tên route = màn khung toàn màn hình (web không thu hẹp như trang chi tiết)
      MaterialPageRoute(builder: (_) => home, settings: const RouteSettings(name: '/home')),
      (route) => false,
    );
  }

  // Xóa token đã lưu và quay về màn đăng nhập
  static Future<void> logout({String? message}) async {
    if (_dangDangXuat) return; // tránh nhiều request 401 cùng lúc gọi logout nhiều lần
    _dangDangXuat = true;
    try {
      await AuthStorage.clear();
      await DangNhapGoogle.dangXuat(); // [PHIÊN 24] lần sau được chọn lại tài khoản Google
    } catch (e) {
      debugPrint('Không xóa được phiên đăng nhập: $e'); // vẫn cho về màn đăng nhập
    }
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(initialMessage: message),
        settings: const RouteSettings(name: '/login'), // [PHIÊN 27] toàn màn hình
      ),
      (route) => false,
    );
    _dangDangXuat = false;
  }
}