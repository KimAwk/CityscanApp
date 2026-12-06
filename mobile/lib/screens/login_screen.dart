import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_navigator.dart';
import '../services/api_service.dart';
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
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
    if (!mounted || username == null) return;
    setState(() {
      _usernameController.text = username;
      _passwordController.clear();
      _thanhCong = true;
      _message = 'Tạo tài khoản thành công! Nhập mật khẩu để đăng nhập.';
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

  @override
  Widget build(BuildContext context) {
    // [PHIÊN 15] Giao diện mới: mảng nhựa đường + tấm trắng chứa biểu mẫu
    return KhungXacThuc(
      tieuDe: 'Đăng nhập',
      moTa: 'Chào bạn quay lại với CityScan',
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _usernameController,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: 'Tên đăng nhập',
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
            HopThongBao(_message, thanhCong: _thanhCong, lan: _lanBao),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _loading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : const Text('Đăng nhập'),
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
        ),
      ),
    );
  }
}
