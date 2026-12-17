import 'dart:convert';
import 'dart:ffi' show Abi;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../theme/app_theme.dart';

// [PHIÊN 25] CẬP NHẬT APP QUA GITHUB RELEASES
// Mỗi lần phát hành: tăng version trong pubspec.yaml, build APK, tạo Release mới trên repo
// AppConfig.releaseRepo (tag vd "v1.0.2", đính kèm file APK, ghi chú thay đổi ở phần mô tả).
// App mở lên tự hỏi GitHub bản mới nhất; mới hơn bản đang cài thì hiện hộp "Cập nhật".
// Bấm Cập nhật -> mở link tải APK -> cài đè lên bản cũ (giữ nguyên dữ liệu, không phải gỡ app)
class BanCapNhat {
  final String phienBan; // vd 1.0.2
  final String ghiChu; // phần mô tả của Release
  final Uri linkTai; // file APK hợp với máy (hoặc trang Release nếu không có file)
  const BanCapNhat(this.phienBan, this.ghiChu, this.linkTai);
}

class CapNhatApp {
  static bool _daHoiLanNay = false; // mỗi lần mở app chỉ tự hỏi 1 lần

  static Future<String> phienBanHienTai() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '';
    }
  }

  // So 2 phiên bản dạng 1.0.2 (bỏ "v" ở đầu và phần "+số build"). >0 nếu a mới hơn b
  static int _soSanh(String a, String b) {
    List<int> tach(String s) => s
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('.')
        .map((x) => int.tryParse(RegExp(r'\d+').stringMatch(x) ?? '') ?? 0)
        .toList();
    final x = tach(a), y = tach(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  // Chọn file APK hợp với chip của máy (build --split-per-abi ra 3 file)
  static String _loaiChip() {
    final abi = Abi.current();
    if (abi == Abi.androidArm) return 'armeabi-v7a';
    if (abi == Abi.androidX64) return 'x86_64';
    return 'arm64-v8a';
  }

  // Hỏi GitHub bản mới nhất. null = không có bản mới / lỗi mạng (bỏ qua, không làm phiền)
  static Future<BanCapNhat?> kiemTra() async {
    if (AppConfig.releaseRepo.isEmpty) return null;
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/${AppConfig.releaseRepo}/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final moi = (data['tag_name'] ?? '').toString();
      final dangCai = await phienBanHienTai();
      if (moi.isEmpty || dangCai.isEmpty || _soSanh(moi, dangCai) <= 0) return null;

      final apk = ((data['assets'] as List?) ?? const [])
          .whereType<Map>()
          .where((f) => '${f['name']}'.toLowerCase().endsWith('.apk'))
          .toList();
      final chip = _loaiChip();
      final hop = apk.where((f) => '${f['name']}'.contains(chip)).toList();
      final chon = hop.isNotEmpty ? hop.first : (apk.isNotEmpty ? apk.first : null);
      final link = chon != null ? '${chon['browser_download_url']}' : '${data['html_url']}';
      return BanCapNhat(
        moi.replaceFirst(RegExp(r'^[vV]'), ''),
        (data['body'] ?? '').toString().trim(),
        Uri.parse(link),
      );
    } catch (e) {
      debugPrint('Không kiểm tra được cập nhật: $e');
      return null;
    }
  }

  // Tự hỏi khi mở app (màn chính). Không có bản mới thì im lặng
  static Future<void> tuKiemTra(BuildContext context) async {
    if (_daHoiLanNay) return;
    _daHoiLanNay = true;
    final ban = await kiemTra();
    if (ban != null && context.mounted) await hienHopCapNhat(context, ban);
  }

  // Bấm "Kiểm tra cập nhật" trong Tài khoản. Trả về false nếu đang là bản mới nhất
  static Future<bool> kiemTraThuCong(BuildContext context) async {
    final ban = await kiemTra();
    if (ban == null) return false;
    if (context.mounted) await hienHopCapNhat(context, ban);
    return true;
  }

  static Future<void> hienHopCapNhat(BuildContext context, BanCapNhat ban) async {
    final dongY = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Có phiên bản mới ${ban.phienBan}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ban.ghiChu.isNotEmpty) ...[
                Text(ban.ghiChu, style: const TextStyle(height: 1.45)),
                const SizedBox(height: 12),
              ],
              const Text(
                'Tải xong, mở file để cài. Bản mới cài đè lên bản cũ, không mất dữ liệu và không phải đăng nhập lại.',
                style: TextStyle(color: AppColors.chu2, fontSize: 13, height: 1.45),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cập nhật')),
        ],
      ),
    );
    if (dongY == true) {
      final ok = await launchUrl(ban.linkTai, mode: LaunchMode.externalApplication);
      if (!ok) debugPrint('Không mở được link tải ${ban.linkTai}');
    }
  }
}
