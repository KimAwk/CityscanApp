import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../guide_content.dart';

// [PHIÊN 11] Nút "?" trên AppBar: bấm để xem mỗi phần trên màn hình dùng để làm gì
class HelpButton extends StatelessWidget {
  final String manHinh; // ban_do, bao_cao, thong_bao, lich_su, tai_khoan
  const HelpButton({super.key, required this.manHinh});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.help_outline),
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
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        // Cao tối đa 80% màn hình, nhiều mục thì cuộn
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            Row(
              children: [
                const Icon(Icons.help_outline, color: Colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(tieuDe,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...cacMuc.map((m) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue.shade50,
                    child: Icon(m.icon, color: Colors.blue),
                  ),
                  title: Text(m.tieuDe, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(m.moTa),
                )),
            const SizedBox(height: 8),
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