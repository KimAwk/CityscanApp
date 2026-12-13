import 'package:flutter/material.dart';

import '../app_navigator.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../theme/app_theme.dart';

// Màn mở app: có token đã lưu thì vào thẳng màn chính theo quyền, không thì sang đăng nhập
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

// [PHIÊN 15] Nền nhựa đường, vạch kẻ vàng chạy dọc như đang lái xe trên đường trong lúc chờ
class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  String? _loi; // khác null = có lỗi, hiện ra màn hình thay vì quay mãi
  bool _choMayChu = false; // [PHIÊN 23] đang chờ máy chủ online thức dậy (quá 3 giây)
  late final AnimationController _chay = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _kiemTraDangNhap();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Người dùng tắt hiệu ứng chuyển động trong cài đặt máy thì để vạch đứng yên
    if (MediaQuery.of(context).disableAnimations) {
      _chay.stop();
    } else if (!_chay.isAnimating) {
      _chay.repeat();
    }
  }

  @override
  void dispose() {
    _chay.dispose();
    super.dispose();
  }

  Future<void> _kiemTraDangNhap() async {
    setState(() => _loi = null);
    try {
      final token = await AuthStorage.getToken().timeout(const Duration(seconds: 5));
      if (token == null) {
        await AppNavigator.logout();
        return;
      }

      // [PHIÊN 23] Máy chủ online đang ngủ thì chờ nó thức (tối đa ~1 phút), quá 3 giây thì báo
      var xongDanhThuc = false;
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && !xongDanhThuc) setState(() => _choMayChu = true);
      });
      await ApiService.danhThucMayChu();
      xongDanhThuc = true;
      if (mounted && _choMayChu) setState(() => _choMayChu = false);

      final result = await ApiService.me();
      if (!mounted) return;

      if (result['success'] == true) {
        // Token còn hạn: dùng role mới nhất từ server (phòng khi admin vừa đổi quyền)
        AppNavigator.openHome(Map<String, dynamic>.from(result['user']));
      } else if (result['offline'] == true) {
        // Không gọi được server: tạm dùng thông tin đã lưu, server vẫn kiểm tra quyền ở từng API
        final user = await AuthStorage.getUser();
        if (user != null) {
          AppNavigator.openHome(user);
        } else {
          await AppNavigator.logout();
        }
      } else {
        // [PHIÊN 13D] Tài khoản bị khóa thì hiện lý do khóa, còn lại là hết phiên đăng nhập
        final lyDo = (result['message'] ?? '').toString();
        await AppNavigator.logout(
          message: lyDo.startsWith('Tài khoản đã bị khóa')
              ? lyDo
              : 'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại',
        );
      }
    } catch (e) {
      // Bất kỳ lỗi nào cũng phải hiện ra, không để màn hình quay mãi
      debugPrint('❌ Lỗi màn khởi động: $e');
      if (!mounted) return;
      setState(() => _loi = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.nhua,
      body: Stack(
        children: [
          // Vạch giữa đường chạy từ trên xuống
          Positioned.fill(
            child: Center(
              child: AnimatedBuilder(
                animation: _chay,
                builder: (_, _) => SizedBox(
                  width: 6,
                  child: VachKeDuong(doc: true, day: 6, dai: 34, cach: 26, dich: _chay.value),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 22),
              decoration: BoxDecoration(
                color: AppColors.nhua,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LogoCityScan(size: 72),
                  const SizedBox(height: 16),
                  const Text(
                    'CityScan',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Đường đẹp hơn từ một tấm ảnh',
                    style: TextStyle(fontSize: 14, color: Color(0xFFAEB9C4)),
                  ),
                  if (_choMayChu && _loi == null) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Đang kết nối máy chủ...\nLần đầu mở app có thể mất tới 1 phút',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFAEB9C4), fontSize: 12),
                    ),
                  ],
                  if (_loi != null) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Không khởi động được ứng dụng',
                      style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Text(
                        _loi!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFFF9C9C), fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: _kiemTraDangNhap,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.vang,
                        foregroundColor: AppColors.nhua,
                      ),
                      child: const Text('Thử lại'),
                    ),
                    TextButton(
                      onPressed: () => AppNavigator.logout(),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      child: const Text('Vào màn đăng nhập'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
