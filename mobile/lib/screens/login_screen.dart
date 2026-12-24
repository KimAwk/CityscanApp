import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_navigator.dart';
import '../services/api_service.dart';
import '../services/dang_nhap_google.dart'; // [PHIÊN 24]
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart'; // [PHIÊN 15]
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  // Thông báo hiện sẵn khi mở màn (vd: "Phiên đăng nhập đã hết hạn")
  final String? initialMessage;
  const LoginScreen({super.key, this.initialMessage});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _dangGoogle = false; // [PHIÊN 24] đang đăng nhập bằng Google
  bool _anMatKhau = true;
  late String _message;
  bool _thanhCong = false; // true = thông báo màu xanh (vd: vừa đăng ký xong)
  int _lanBao = 0; // [PHIÊN 22] tăng mỗi lần báo để hộp thông báo hiện lại và đếm lại 3 giây

  // Bấm chữ "Đăng ký" để mở màn đăng ký
  late final TapGestureRecognizer _moDangKy = TapGestureRecognizer()..onTap = _openRegister;

  @override
  void initState() {
    super.initState();
    _message = widget.initialMessage ?? '';
  }

  // Mở màn đăng ký; đăng ký xong thì quay lại đây, điền sẵn tên đăng nhập
  Future<void> _openRegister() async {
    if (_loading) return;
    final username = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const RegisterScreen(),
        settings: const RouteSettings(name: '/register'), // [PHIÊN 27] toàn màn hình
      ),
    );
    if (!mounted || username == null) return;
    setState(() {
      _usernameController.text = username;
      _passwordController.clear();
      _thanhCong = true;
      _message = 'Tạo tài khoản thành công! Nhập mật khẩu để đăng nhập. Nhớ xác minh email để gửi báo cáo.';
      _lanBao++;
    });
  }

  @override
  void dispose() {
    _moDangKy.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _thanhCong = false;
        _message = 'Vui lòng nhập tên đăng nhập và mật khẩu';
        _lanBao++;
      });
      return;
    }

    setState(() {
      _loading = true;
      _thanhCong = false;
      _message = '';
    });

    final result = await ApiService.login(username, password);
    if (!mounted) return;

    if (result['success'] == true) {
      // Vào màn chính theo quyền: admin -> màn duyệt, user -> màn gửi phản ánh
      AppNavigator.openHome(Map<String, dynamic>.from(result['user']));
    } else {
      setState(() {
        _loading = false;
        _message = result['message'];
        _lanBao++;
      });
    }
  }

  void _bao(String chu, {bool thanhCong = false}) {
    setState(() {
      _thanhCong = thanhCong;
      _message = chu;
      _lanBao++;
    });
  }

  // [PHIÊN 24] ĐĂNG NHẬP BẰNG GOOGLE
  Future<void> _dangNhapGoogle() async {
    if (_loading || _dangGoogle) return;
    if (!DangNhapGoogle.daCauHinh) {
      _bao('Ứng dụng chưa được cấu hình đăng nhập Google');
      return;
    }
    setState(() {
      _dangGoogle = true;
      _message = '';
    });
    try {
      final idToken = await DangNhapGoogle.layIdToken();
      if (!mounted) return;
      if (idToken == null) {
        setState(() => _dangGoogle = false); // người dùng đóng bảng chọn tài khoản
        return;
      }
      final kq = await ApiService.loginGoogle(idToken);
      if (!mounted) return;
      if (kq['success'] == true) {
        AppNavigator.openHome(Map<String, dynamic>.from(kq['user']));
        return;
      }
      setState(() => _dangGoogle = false);
      _bao('${kq['message']}');
    } catch (e) {
      debugPrint('Lỗi đăng nhập Google: $e');
      if (!mounted) return;
      setState(() => _dangGoogle = false);
      _bao('Không đăng nhập được bằng Google. Kiểm tra mạng rồi thử lại');
    }
  }

  // [PHIÊN 24] QUÊN MẬT KHẨU: nhập tên đăng nhập hoặc email, nhận link đặt lại qua email
  Future<void> _quenMatKhau() async {
    if (_loading || _dangGoogle) return;
    final o = TextEditingController(text: _usernameController.text.trim());
    final nhap = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quên mật khẩu'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập tên đăng nhập hoặc email đã đăng ký. CityScan sẽ gửi link đặt mật khẩu mới vào email của bạn.',
              style: TextStyle(color: AppColors.chu2),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: o,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Tên đăng nhập hoặc email',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, o.text.trim()),
            child: const Text('Gửi link'),
          ),
        ],
      ),
    );
    o.dispose();
    if (nhap == null || nhap.isEmpty || !mounted) return;

    setState(() {
      _loading = true;
      _message = '';
    });
    final kq = await ApiService.forgotPassword(nhap);
    if (!mounted) return;
    setState(() => _loading = false);
    _bao('${kq['message']}', thanhCong: kq['success'] == true);
  }

  @override
  Widget build(BuildContext context) {
    // [PHIÊN 15] Giao diện mới: mảng nhựa đường + tấm trắng chứa biểu mẫu
    return KhungXacThuc(
      tieuDe: 'Đăng nhập',
      // [PHIÊN 27] Bản web chỉ dành cho nhân sự
      moTa: kIsWeb ? 'Trang quản trị cho Kiểm duyệt viên và Ban quản lý' : 'Chào bạn quay lại với CityScan',
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _usernameController,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: 'Tên đăng nhập hoặc email', // [PHIÊN 24]
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordController,
              obscureText: _anMatKhau,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _loading ? null : _handleLogin(),
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _anMatKhau ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _anMatKhau ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _anMatKhau = !_anMatKhau),
                ),
              ),
            ),
            // [PHIÊN 24] Quên mật khẩu
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _loading || _dangGoogle ? null : _quenMatKhau,
                child: const Text('Quên mật khẩu?'),
              ),
            ),
            HopThongBao(_message, thanhCong: _thanhCong, lan: _lanBao),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loading || _dangGoogle ? null : _handleLogin,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : const Text('Đăng nhập'),
            ),
            // [PHIÊN 24] Đăng nhập bằng Google
            // [PHIÊN 27] Bản web: tài khoản nhân sự do Ban quản lý cấp, không có Google / đăng ký
            if (kIsWeb) ...[
              const SizedBox(height: 18),
              const Text(
                'Người dân và nhân viên hiện trường vui lòng dùng app CityScan trên điện thoại.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.chu2, fontSize: 13.5, height: 1.4),
              ),
            ] else ...[
            const SizedBox(height: 16),
            const Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('hoặc', style: TextStyle(color: AppColors.chu2)),
                ),
                Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loading || _dangGoogle ? null : _dangNhapGoogle,
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: _dangGoogle
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const _ChuG(),
              label: const Text('Đăng nhập bằng Google'),
            ),
            const SizedBox(height: 18),
            // Chỉ chữ "Đăng ký" bấm được
            Text.rich(
              textAlign: TextAlign.center,
              TextSpan(
                text: 'Chưa có tài khoản? ',
                style: const TextStyle(color: AppColors.chu2, fontSize: 15),
                children: [
                  TextSpan(
                    text: 'Đăng ký',
                    style: const TextStyle(color: AppColors.xanh, fontWeight: FontWeight.w700),
                    recognizer: _moDangKy,
                  ),
                ],
              ),
            ),
            ],
          ],
        ),
      ),
    );
  }
}

// [PHIÊN 24] Chữ "G" nhiều màu thay cho logo Google trên nút đăng nhập
class _ChuG extends StatelessWidget {
  const _ChuG();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const SweepGradient(
        colors: [Color(0xFF4285F4), Color(0xFF34A853), Color(0xFFFBBC05), Color(0xFFEA4335), Color(0xFF4285F4)],
      ).createShader(r),
      child: const Text(
        'G',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
      ),
    );
  }
}
