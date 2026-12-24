import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_navigator.dart';
import '../config.dart';
import '../theme/app_theme.dart';

// [PHIÊN 27] BẢN WEB CHỈ DÀNH CHO NHÂN SỰ VĂN PHÒNG
// Người dân / Nhân viên hiện trường đăng nhập trên web thì vào màn này: cần GPS, camera và
// AI trên máy để gửi báo cáo / chụp ảnh nghiệm thu, nên phải dùng app trên điện thoại.
class WebChiNhanSuScreen extends StatelessWidget {
  const WebChiNhanSuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final linkTai = Uri.parse('https://github.com/${AppConfig.releaseRepo}/releases/latest');
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LogoCityScan(size: 56),
                const SizedBox(height: 20),
                Text('Hãy dùng app trên điện thoại', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 10),
                const Text(
                  'Trang web này dành cho Kiểm duyệt viên và Ban quản lý. Gửi báo cáo sự cố và chụp '
                  'ảnh nghiệm thu cần GPS và camera của điện thoại, nên người dân và nhân viên hiện '
                  'trường dùng app CityScan.',
                  style: TextStyle(color: AppColors.chu2, height: 1.5),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => launchUrl(linkTai, mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Tải app CityScan cho Android'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => AppNavigator.logout(),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: const Text('Đăng xuất'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
