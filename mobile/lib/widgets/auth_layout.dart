import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

// [PHIÊN 15] KHUNG MÀN ĐĂNG NHẬP / ĐĂNG KÝ
// Phía trên: mảng nhựa đường có logo, lời giới thiệu và vạch kẻ đường màu vàng.
// Phía dưới: tấm trắng bo góc trượt lên che một phần mảng tối, chứa biểu mẫu.
class KhungXacThuc extends StatelessWidget {
  final String tieuDe;
  final String moTa;
  final Widget child;
  final bool coNutQuayLai;

  const KhungXacThuc({
    super.key,
    required this.tieuDe,
    required this.moTa,
    required this.child,
    this.coNutQuayLai = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // chữ thanh trạng thái màu trắng trên nền tối
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppColors.nhua,
                padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 12, 24, 52),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 40,
                      child: coNutQuayLai
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                              tooltip: 'Quay lại',
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        LogoCityScan(size: 48),
                        SizedBox(width: 12),
                        Text(
                          'CityScan',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Thấy ổ gà, cây đổ hay đường nứt? Chụp một tấm ảnh để cả phố cùng biết '
                      'và được xử lý sớm.',
                      style: TextStyle(fontSize: 15, height: 1.45, color: Color(0xFFB7C2CC)),
                    ),
                    const SizedBox(height: 26),
                    // Vạch kẻ đường: điểm nhấn của CityScan
                    const SizedBox(height: 5, child: VachKeDuong(day: 5, dai: 26, cach: 16)),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -28),
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.boBang)),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(tieuDe, style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(moTa, style: const TextStyle(fontSize: 14, color: AppColors.chu2)),
                      const SizedBox(height: 22),
                      child,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Hộp thông báo dưới biểu mẫu: đỏ nhạt khi lỗi, xanh lá nhạt khi thành công
class HopThongBao extends StatelessWidget {
  final String chu;
  final bool thanhCong;
  const HopThongBao(this.chu, {super.key, this.thanhCong = false});

  @override
  Widget build(BuildContext context) {
    if (chu.isEmpty) return const SizedBox.shrink();
    final mau = thanhCong ? AppColors.tot : AppColors.nguy;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: thanhCong ? AppColors.totNhat : AppColors.nguyNhat,
        borderRadius: BorderRadius.circular(AppTheme.boO),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            thanhCong ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 20,
            color: mau,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              chu,
              style: TextStyle(fontSize: 14, height: 1.4, color: mau, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
