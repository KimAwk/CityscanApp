import 'package:flutter/material.dart';
import 'services/auth_storage.dart';
import 'screens/login_screen.dart';
import 'screens/report_screen.dart';
import 'screens/admin_screen.dart';

// Điều hướng chung cho cả app: vào màn chính theo quyền, đăng xuất
class AppNavigator {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static bool _dangDangXuat = false;

  // Mở màn chính theo quyền và xóa các màn trước đó
  // (bấm Back sẽ không quay lại màn đăng nhập/đăng ký)
  static void openHome(Map<String, dynamic> user) {
    final Widget home =
        user['role'] == 'admin' ? const AdminScreen() : const ReportScreen();
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => home),
      (route) => false,
    );
  }

  // Xóa token đã lưu và quay về màn đăng nhập
  static Future<void> logout({String? message}) async {
    if (_dangDangXuat) return; // tránh nhiều request 401 cùng lúc gọi logout nhiều lần
    _dangDangXuat = true;
    try {
      await AuthStorage.clear();
    } catch (e) {
      debugPrint('Không xóa được phiên đăng nhập: $e'); // vẫn cho về màn đăng nhập
    }
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => LoginScreen(initialMessage: message)),
      (route) => false,
    );
    _dangDangXuat = false;
  }
}
