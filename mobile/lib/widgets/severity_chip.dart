import 'package:flutter/material.dart';

import '../app_constants.dart';

// Nhãn mức độ:
// - Admin đã chốt: nền nhạt cùng màu, có chấm tròn, chữ đậm (VD: "Cao")
// - Mới có AI gợi ý: nền trắng, chỉ viền màu (VD: "AI: Cao")
// [PHIÊN 15] Đổi kiểu cho hợp bộ giao diện mới: bo tròn hẳn, chữ màu đậm dễ đọc hơn chữ trắng
class SeverityChip extends StatelessWidget {
  final String? severity; // mức admin chốt
  final String? aiSeverity; // mức AI gợi ý

  const SeverityChip({super.key, this.severity, this.aiSeverity});

  // Chữ đậm hơn màu gốc một chút để đọc rõ trên nền nhạt (nhất là màu vàng)
  static Color _chuDam(Color mau) {
    final hsl = HSLColor.fromColor(mau);
    return hsl.withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final muc = severity ?? aiSeverity;
    final daChot = severity != null;
    final mau = kSeverityColors[muc] ?? const Color(0xFF8B97A3);
    final ten = kSeverityNames[muc];
    final chu = ten == null ? 'Chưa có mức' : (daChot ? ten : 'AI: $ten');
    final mauChu = _chuDam(mau);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: daChot ? mau.withValues(alpha: 0.14) : Colors.white,
        border: Border.all(color: daChot ? Colors.transparent : mau.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: mau, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            chu,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: mauChu),
          ),
        ],
      ),
    );
  }
}