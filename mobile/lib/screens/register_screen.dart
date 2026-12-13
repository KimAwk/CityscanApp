import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController(); // [PHIÊN 24]
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _anMatKhau = true;
  String _message = '';
  int _lanBao = 0; // [PHIÊN 22] báo lại cùng câu lỗi thì hộp hiện lại, tự ẩn sau 3 giây

  // Cùng quy tắc với backend để báo lỗi ngay trên app
  static final _usernameRegex = RegExp(r'^[a-zA-Z0-9_.]{3,30}$');
  static final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$'); // [PHIÊN 24]

  // Bấm chữ "Đăng nhập" để quay lại màn đăng nhập
  late final TapGestureRecognizer _moDangNhap = TapGestureRecognizer()
    ..onTap = () {
      if (!_loading) Navigator.pop(context);
    };

  @override
  void dispose() {
    _moDangNhap.dispose();
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _message = '';
    });

    final result = await ApiService.register(
      _usernameController.text.trim(),
      _passwordController.text,
      _fullNameController.text.trim(),
      _emailController.text.trim(),
    );
    if (!mounted) return;

    if (result['success'] == true) {
      final username = _usernameController.text.trim();
      setState(() => _loading = false);

      // Báo tạo tài khoản thành công, bấm nút thì quay về màn đăng nhập
      // [PHIÊN 16] Hộp thành công có dấu tích tự vẽ
      await hienThanhCong(
        context,
        tieuDe: 'Tạo tài khoản thành công',
        // [PHIÊN 24] Nhắc xác minh email trước khi gửi báo cáo
        noiDung: 'Tài khoản "$username" đã sẵn sàng. CityScan đã gửi link xác minh tới '
            '${_emailController.text.trim()}. Bấm vào link trong thư để gửi được báo cáo '
            '(không thấy thì xem mục Spam).',
        nut: 'Đăng nhập',
      );
      if (!mounted) return;
      // Trả tên đăng nhập về màn đăng nhập để điền sẵn
      Navigator.pop(context, username);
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
    // [PHIÊN 15] Cùng khung với màn đăng nhập, có nút quay lại
    return KhungXacThuc(
      tieuDe: 'Tạo tài khoản',
      moTa: 'Chỉ mất một phút để bắt đầu phản ánh',
      coNutQuayLai: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _fullNameController,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Họ và tên',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập họ và tên' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _usernameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Tên đăng nhập',
                helperText: '3-30 ký tự: chữ không dấu, số, dấu _ hoặc .',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (v) {
                final value = (v ?? '').trim();
                if (value.isEmpty) return 'Vui lòng nhập tên đăng nhập';
                if (!_usernameRegex.hasMatch(value)) {
                  return 'Chỉ dùng chữ không dấu, số, _ hoặc . (3-30 ký tự)';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            // [PHIÊN 24] Email: nhận link xác minh và link đặt lại mật khẩu khi quên
            TextFormField(
              controller: _emailController,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                helperText: 'Để xác minh tài khoản và lấy lại mật khẩu khi quên',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              validator: (v) {
                final value = (v ?? '').trim();
                if (value.isEmpty) return 'Vui lòng nhập email';
                if (!_emailRegex.hasMatch(value)) return 'Email không hợp lệ';
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _anMatKhau,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                helperText: 'Ít nhất 6 ký tự',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _anMatKhau ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _anMatKhau ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _anMatKhau = !_anMatKhau),
                ),
              ),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'Mật khẩu phải có ít nhất 6 ký tự' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirmController,
              obscureText: _anMatKhau,
              onFieldSubmitted: (_) => _loading ? null : _handleRegister(),
              decoration: const InputDecoration(
                labelText: 'Nhập lại mật khẩu',
                prefixIcon: Icon(Icons.lock_reset_rounded),
              ),
              validator: (v) =>
                  v != _passwordController.text ? 'Mật khẩu nhập lại không khớp' : null,
            ),
            HopThongBao(_message, lan: _lanBao),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _loading ? null : _handleRegister,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : const Text('Tạo tài khoản'),
            ),
            const SizedBox(height: 18),
            // Chỉ chữ "Đăng nhập" bấm được
            Text.rich(
              textAlign: TextAlign.center,
              TextSpan(
                text: 'Đã có tài khoản? ',
                style: const TextStyle(color: AppColors.chu2, fontSize: 15),
                children: [
                  TextSpan(
                    text: 'Đăng nhập',
                    style: const TextStyle(color: AppColors.xanh, fontWeight: FontWeight.w700),
                    recognizer: _moDangNhap,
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
