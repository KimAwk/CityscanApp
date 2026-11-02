import 'package:flutter/material.dart';
import '../screens/profile_screen.dart';
import '../services/danger_watcher.dart';

// [PHIÊN 9] Nút mở màn Tài khoản, đặt trên AppBar màn hình chính (cạnh chuông thông báo).
// Nút này sống cùng màn hình chính nên cũng là chỗ bật/tắt cảnh báo khi đang đi:
// vào màn hình chính (đã đăng nhập) -> bật; đăng xuất (màn hình chính bị đóng) -> tắt
class AccountButton extends StatefulWidget {
  const AccountButton({super.key});

  @override
  State<AccountButton> createState() => _AccountButtonState();
}

class _AccountButtonState extends State<AccountButton> {
  @override
  void initState() {
    super.initState();
    DangerWatcher.batDau(); // chưa có quyền vị trí thì bỏ qua, người dùng bật sau trong Tài khoản
  }

  @override
  void dispose() {
    DangerWatcher.dung(); // không để GPS chạy tiếp sau khi đăng xuất
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.account_circle_outlined),
      tooltip: 'Tài khoản',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      ),
    );
  }
}