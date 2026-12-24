import 'package:flutter/material.dart';

// [PHIÊN 27] DANH SÁCH THẺ TRÊN MÀN HÌNH RỘNG (web trên máy tính)
// Điện thoại: 1 cột như cũ. Màn rộng: chia nhiều cột, mỗi cột rộng ít nhất [rongToiThieu],
// thẻ trong cùng 1 hàng canh đầu (cao thấp khác nhau vẫn gọn), để thẻ không bị kéo dài hết bề ngang.
int soCotLuoi(double rong, {double rongToiThieu = 520}) =>
    rong < rongToiThieu * 2 ? 1 : (rong / rongToiThieu).floor().clamp(1, 3);

/// Gom danh sách thẻ thành các hàng nhiều cột (dùng trong children của ListView)
List<Widget> hangLuoi(List<Widget> the, int soCot) {
  if (soCot <= 1) return the;
  return [
    for (var i = 0; i < the.length; i += soCot)
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var j = i; j < i + soCot; j++)
            Expanded(child: j < the.length ? the[j] : const SizedBox()),
        ],
      ),
  ];
}

/// ListView.builder chia cột theo bề ngang: thay cho ListView.builder ở các danh sách thẻ
class LuoiThe extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry? padding;
  final double rongToiThieu;
  const LuoiThe({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding,
    this.rongToiThieu = 520,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cot = soCotLuoi(c.maxWidth, rongToiThieu: rongToiThieu);
        final soHang = (itemCount / cot).ceil();
        return ListView.builder(
          padding: padding,
          physics: const AlwaysScrollableScrollPhysics(), // kéo xuống tải lại kể cả khi ít thẻ
          itemCount: soHang,
          itemBuilder: (ctx, h) {
            if (cot == 1) return itemBuilder(ctx, h);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = h * cot; j < h * cot + cot; j++)
                  Expanded(child: j < itemCount ? itemBuilder(ctx, j) : const SizedBox()),
              ],
            );
          },
        );
      },
    );
  }
}
