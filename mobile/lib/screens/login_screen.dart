import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../app_navigator.dart';
import '../services/api_service.dart';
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
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CityScan - Đăng nhập'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'CityScan',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.blue),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _usernameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Tên đăng nhập',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: _anMatKhau,
                onSubmitted: (_) => _loading ? null : _handleLogin(),
                decoration: InputDecoration(
                  labelText: 'Mật khẩu',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(_anMatKhau ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _anMatKhau = !_anMatKhau),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _loading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Đăng nhập'),
                ),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 8),
              // Chỉ chữ "Đăng ký" bấm được
              Text.rich(
                TextSpan(
                  text: 'Chưa có tài khoản? ',
                  style: const TextStyle(color: Colors.black87, fontSize: 15),
                  children: [
                    TextSpan(
                      text: 'Đăng ký',
                      style: const TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                      ),
                      recognizer: _moDangKy,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _thanhCong ? Colors.green : Colors.red,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
