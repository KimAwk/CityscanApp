import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart'; // [PHIÊN 15]

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _anMatKhau = true;
  String _message = '';

  // Cùng quy tắc với backend để báo lỗi ngay trên app
  static final _usernameRegex = RegExp(r'^[a-zA-Z0-9_.]{3,30}$');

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
    );
    if (!mounted) return;

    if (result['success'] == true) {
      final username = _usernameController.text.trim();
      setState(() => _loading = false);

      // Báo tạo tài khoản thành công, bấm nút thì quay về màn đăng nhập
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppColors.tot, size: 52),
          title: const Text('Tạo tài khoản thành công'),
          content: Text('Tài khoản "$username" đã được tạo. Vui lòng đăng nhập để tiếp tục.'),
          actions: [
            ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đăng nhập')),
          ],
        ),
      );
      if (!mounted) return;
      // Trả tên đăng nhập về màn đăng nhập để điền sẵn
      Navigator.pop(context, username);
    } else {
      setState(() {
        _loading = false;
        _message = result['message'];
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
            HopThongBao(_message),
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
