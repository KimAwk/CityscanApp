import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'loai_chip_web.dart' if (dart.library.io) 'loai_chip.dart'; // [PHIÊN 27]
import '../theme/app_theme.dart';

// [PHIÊN 25] CẬP NHẬT APP QUA GITHUB RELEASES
// Mỗi lần phát hành: tăng version trong pubspec.yaml, build APK, tạo Release mới trên repo
// AppConfig.releaseRepo (tag vd "v1.0.2", đính kèm file APK, ghi chú thay đổi ở phần mô tả).
// App mở lên tự hỏi GitHub bản mới nhất; mới hơn bản đang cài thì hiện hộp "Cập nhật".
// Bấm Cập nhật -> app tự tải APK (có thanh tiến độ) -> mở màn cài đặt của Android -> bấm "Cập nhật"
// là xong, cài đè lên bản cũ (giữ nguyên dữ liệu, không phải gỡ app). Tải lỗi thì mở trình duyệt tải thay
class BanCapNhat {
  final String phienBan; // vd 1.0.2
  final String ghiChu; // phần mô tả của Release
  final Uri linkTai; // file APK hợp với máy (hoặc trang Release nếu không có file)
  const BanCapNhat(this.phienBan, this.ghiChu, this.linkTai);
}

class CapNhatApp {
  static bool _daHoiLanNay = false; // mỗi lần mở app chỉ tự hỏi 1 lần
  static bool _loiLanCuoi = false; // [PHIÊN 26] lần hỏi GitHub gần nhất bị lỗi mạng / giới hạn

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
        .replaceFirst(RegExp(r'^[^0-9]+'), '') // [PHIÊN 27] bỏ mọi chữ đầu tag: v1.0.7, v.1.0.7, V 1.0.7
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
  static String _loaiChip() => loaiChip();

  // Hỏi GitHub bản mới nhất. null = không có bản mới / lỗi mạng (bỏ qua, không làm phiền)
  static Future<BanCapNhat?> kiemTra() async {
    _loiLanCuoi = false;
    if (AppConfig.releaseRepo.isEmpty) return null;
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/${AppConfig.releaseRepo}/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        // 403/429: GitHub giới hạn 60 lần hỏi / giờ cho mỗi mạng; 404: chưa có Release nào
        debugPrint('GitHub trả ${res.statusCode} khi kiểm tra cập nhật');
        _loiLanCuoi = res.statusCode != 404;
        return null;
      }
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
        moi.replaceFirst(RegExp(r'^[^0-9]+'), ''),
        (data['body'] ?? '').toString().trim(),
        Uri.parse(link),
      );
    } catch (e) {
      debugPrint('Không kiểm tra được cập nhật: $e');
      _loiLanCuoi = true;
      return null;
    }
  }

  // Tự hỏi khi mở app (màn chính). Không có bản mới thì im lặng
  static Future<void> tuKiemTra(BuildContext context) async {
    if (kIsWeb || _daHoiLanNay) return; // [PHIÊN 27] bản web luôn là bản mới nhất khi tải trang
    _daHoiLanNay = true;
    final ban = await kiemTra();
    if (ban != null && context.mounted) await hienHopCapNhat(context, ban);
  }

  // Bấm "Kiểm tra cập nhật" trong Tài khoản.
  // [PHIÊN 26] true: có bản mới (đã hiện hộp) · false: đang là bản mới nhất · null: không hỏi được GitHub
  static Future<bool?> kiemTraThuCong(BuildContext context) async {
    final ban = await kiemTra();
    if (ban == null) return _loiLanCuoi ? null : false;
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
                'App tự tải bản mới rồi mở màn cài đặt, bạn chỉ cần bấm "Cập nhật". '
                'Bản mới cài đè lên bản cũ, không mất dữ liệu và không phải đăng nhập lại.',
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
    if (dongY == true && context.mounted) await _taiVaCai(context, ban);
  }

  // Mở trình duyệt tải file (cách dự phòng khi tải trong app lỗi)
  static Future<void> _moTrinhDuyet(BanCapNhat ban) async {
    final ok = await launchUrl(ban.linkTai, mode: LaunchMode.externalApplication);
    if (!ok) debugPrint('Không mở được link tải ${ban.linkTai}');
  }

  // Tải APK ngay trong app, hiện % tiến độ; tải xong ota_update tự mở màn cài đặt của Android.
  // Lần đầu Android hỏi "Cho phép cài ứng dụng từ nguồn này" cho CityScan: bật lên rồi quay lại
  static Future<void> _taiVaCai(BuildContext context, BanCapNhat ban) async {
    if (!ban.linkTai.path.toLowerCase().endsWith('.apk')) {
      await _moTrinhDuyet(ban); // release không có file APK: mở trang release
      return;
    }
    final tienDo = ValueNotifier<String>('Đang bắt đầu tải...');
    final phanTram = ValueNotifier<double?>(null);
    var loi = false;
    var dongHop = false;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('Đang tải bản ${ban.phienBan}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<double?>(
              valueListenable: phanTram,
              builder: (_, v, _) => LinearProgressIndicator(value: v),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<String>(
              valueListenable: tienDo,
              builder: (_, chu, _) => Text(chu, style: const TextStyle(color: AppColors.chu2)),
            ),
          ],
        ),
      ),
    ).then((_) => dongHop = true);

    void dong() {
      if (!dongHop && context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }

    try {
      await for (final e in OtaUpdate().execute(ban.linkTai.toString(), destinationFilename: 'cityscan_update.apk')) {
        if (e.status == OtaStatus.DOWNLOADING) {
          final p = double.tryParse(e.value ?? '');
          phanTram.value = p == null ? null : p / 100;
          tienDo.value = p == null ? 'Đang tải...' : 'Đang tải ${p.round()}%';
        } else if (e.status == OtaStatus.INSTALLING) {
          tienDo.value = 'Đã tải xong, đang mở màn cài đặt...';
          break; // Android đã mở màn cài đặt, phần còn lại do người dùng bấm "Cập nhật"
        } else {
          loi = true;
          debugPrint('Tải cập nhật lỗi: ${e.status} ${e.value}');
          break;
        }
      }
    } catch (e) {
      loi = true;
      debugPrint('Tải cập nhật lỗi: $e');
    }
    dong();
    if (loi) await _moTrinhDuyet(ban); // dự phòng: tải bằng trình duyệt như cũ
  }
}
