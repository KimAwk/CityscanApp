import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';

// [PHIÊN 24] ĐĂNG NHẬP BẰNG GOOGLE (google_sign_in 7: bảng chọn tài khoản của Android)
// Lấy idToken của Google rồi gửi lên backend; backend nhờ Firebase kiểm tra mã là thật
class DangNhapGoogle {
  static bool _daKhoiTao = false;

  // [PHIÊN 27] Bản web (nhân sự) chỉ đăng nhập bằng tài khoản được cấp, không dùng Google
  static bool get daCauHinh => !kIsWeb && AppConfig.googleWebClientId.isNotEmpty;

  static Future<void> _khoiTao() async {
    if (_daKhoiTao) return;
    // serverClientId = mã "Web client" của Firebase project: Android chỉ trả idToken khi có mã này
    await GoogleSignIn.instance.initialize(serverClientId: AppConfig.googleWebClientId);
    _daKhoiTao = true;
  }

  // Trả về idToken. null = người dùng đóng bảng chọn tài khoản. Lỗi khác thì ném ra
  static Future<String?> layIdToken() async {
    await _khoiTao();
    try {
      final taiKhoan = await GoogleSignIn.instance.authenticate();
      return taiKhoan.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  // Đăng xuất Google trên máy để lần sau được chọn lại tài khoản
  static Future<void> dangXuat() async {
    if (!daCauHinh) return;
    try {
      await _khoiTao();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Không đăng xuất được Google: $e');
    }
  }
}
