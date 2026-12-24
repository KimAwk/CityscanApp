import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart'; // [PHIÊN 14D]
import 'app_navigator.dart';
import 'screens/splash_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart'; // [PHIÊN 15] giao diện "Mặt đường"



Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // [PHIÊN 7B] Kết nối Firebase trước khi chạy app
  // [PHIÊN 27] Bản web (Kiểm duyệt viên, Ban quản lý) không dùng thông báo đẩy nên không cần Firebase
  if (!kIsWeb) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    debugPrint('✅ Firebase đã khởi động: ${Firebase.apps.length} app');
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kIsWeb ? 'CityScan - Quản trị' : 'CityScan',
      navigatorKey: AppNavigator.navigatorKey,
      theme: AppTheme.light,
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
      // [PHIÊN 10] Tắt hiệu ứng kéo giãn chữ khi vuốt quá đầu/cuối danh sách (Android 12+)
      scrollBehavior: const MaterialScrollBehavior().copyWith(overscroll: false),
      // [PHIÊN 14D] Hỗ trợ tiếng Việt cho lịch chọn ngày và các hộp thoại có sẵn của Flutter
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('vi'), Locale('en')],
    );
  }
}
