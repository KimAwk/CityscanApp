import 'package:flutter/material.dart';
import '../app_constants.dart';

// Nhãn mức độ:
// - Admin đã chốt: nền tô màu, chữ trắng (VD: "Cao")
// - Mới có AI gợi ý: chỉ viền màu (VD: "AI: Cao")
class SeverityChip extends StatelessWidget {
  final String? severity;   // mức admin chốt
  final String? aiSeverity; // mức AI gợi ý

  const SeverityChip({super.key, this.severity, this.aiSeverity});

  @override
  Widget build(BuildContext context) {
    final muc = severity ?? aiSeverity;
    final daChot = severity != null;
    final mau = kSeverityColors[muc] ?? Colors.grey;
    final ten = kSeverityNames[muc];
    final chu = ten == null ? 'Chưa có mức' : (daChot ? ten : 'AI: $ten');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: daChot ? mau : Colors.transparent,
        border: Border.all(color: mau),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        chu,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: daChot ? Colors.white : mau,
        ),
      ),
    );
  }
}