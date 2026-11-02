import 'package:flutter/material.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../app_constants.dart';
import '../guide_content.dart';

// [PHIÊN 11] Nút "?" trên AppBar: bấm để xem mỗi phần trên màn hình dùng để làm gì
class HelpButton extends StatelessWidget {
  final String manHinh; // ban_do, bao_cao, thong_bao, lich_su, tai_khoan
  const HelpButton({super.key, required this.manHinh});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.help_outline_rounded),
      tooltip: 'Hướng dẫn',
      onPressed: () {
        final hd = kHuongDanManHinh[manHinh];
        if (hd != null) hienBangHuongDan(context, hd.tieuDe, hd.cacMuc);
      },
    );
  }
}

// Bảng giới thiệu các loại vấn đề (dấu ? cạnh "Loại vấn đề" ở màn Báo cáo)
void hienMoTaLoai(BuildContext context) {
  final cacMuc = kCategoryNames.entries
      .map((e) => MucHuongDan(
            kCategoryIcons[e.key] ?? Icons.report,
            e.value,
            kMoTaLoai[e.key] ?? '',
          ))
      .toList();
  hienBangHuongDan(context, 'Các loại vấn đề', cacMuc);
}

// Bảng trượt từ dưới lên: tiêu đề + danh sách (biểu tượng, tên, giải thích)
void hienBangHuongDan(BuildContext context, String tieuDe, List<MucHuongDan> cacMuc) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true, // [PHIÊN 15] bo góc lấy theo theme chung
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        // Cao tối đa 80% màn hình, nhiều mục thì cuộn
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          children: [
            Text(
              tieuDe,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            const SizedBox(height: 10),
            ...cacMuc.map((m) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OBieuTuong(m.icon, AppColors.xanh, size: 40),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.tieuDe,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(m.moTa,
                                style: const TextStyle(
                                    fontSize: 13.5, height: 1.4, color: AppColors.chu2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đã hiểu'),
            ),
          ],
        ),
      ),
    ),
  );
}