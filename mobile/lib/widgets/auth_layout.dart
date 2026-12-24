import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../theme/app_theme.dart';
import 'thong_bao_app.dart'; // [PHIÊN 16]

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

  // [PHIÊN 27] Màn hình rộng (trình duyệt máy tính): mảng nhựa đường bên trái, biểu mẫu bên phải
  Widget _manRong(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          Expanded(
            child: Container(
              color: AppColors.nhua,
              padding: const EdgeInsets.fromLTRB(56, 48, 56, 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      LogoCityScan(size: 56),
                      SizedBox(width: 14),
                      Text(
                        'CityScan',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: const Text(
                      'Duyệt báo cáo của người dân, điều phối nhân viên hiện trường và theo dõi '
                      'tình hình sự cố đô thị trên một màn hình.',
                      style: TextStyle(fontSize: 17, height: 1.5, color: Color(0xFFB7C2CC)),
                    ),
                  ),
                  const SizedBox(height: 30),
                  const SizedBox(width: 460, child: _VachChay()),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 520,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (coNutQuayLai)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                          tooltip: 'Quay lại',
                        ),
                      ),
                    Text(tieuDe, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(moTa, style: const TextStyle(fontSize: 14, color: AppColors.chu2)),
                    const SizedBox(height: 22),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 900) return _manRong(context); // [PHIÊN 27]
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
                    // [PHIÊN 16] Logo bật lên, lời giới thiệu và vạch kẻ hiện lần lượt
                    const XuatHien(
                      thuNho: 0.2,
                      child: Row(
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
                    ),
                    const SizedBox(height: 14),
                    const XuatHien(
                      treo: Duration(milliseconds: 120),
                      child: Text(
                        'Thấy ổ gà, cây đổ hay đường nứt? Chụp một tấm ảnh để cả phố cùng biết '
                        'và được xử lý sớm.',
                        style: TextStyle(fontSize: 15, height: 1.45, color: Color(0xFFB7C2CC)),
                      ),
                    ),
                    const SizedBox(height: 26),
                    // Vạch kẻ đường: điểm nhấn của CityScan
                    const _VachChay(),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -28),
                child: XuatHien(
                  treo: const Duration(milliseconds: 180),
                  doTruot: 36,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Hộp thông báo dưới biểu mẫu: đỏ nhạt khi lỗi, xanh lá nhạt khi thành công
// [PHIÊN 16] Dùng khung thông báo chung (có viền màu, ô biểu tượng, hiện lên mượt)
// [PHIÊN 22] Tự ẩn sau 3 giây (mờ dần + thu lại), không nằm mãi trên màn.
//   lan: màn hình tăng số này mỗi lần báo, để báo lại đúng câu cũ (vd bấm Đăng nhập
//   khi vẫn để trống) thì hộp hiện lại và đếm lại 3 giây
class HopThongBao extends StatefulWidget {
  final String chu;
  final bool thanhCong;
  final int lan;
  final Duration thoiGian;
  const HopThongBao(
    this.chu, {
    super.key,
    this.thanhCong = false,
    this.lan = 0,
    this.thoiGian = const Duration(seconds: 3),
  });

  @override
  State<HopThongBao> createState() => _HopThongBaoState();
}

class _HopThongBaoState extends State<HopThongBao> {
  bool _hien = false;
  Timer? _hen;

  @override
  void initState() {
    super.initState();
    _batDau();
  }

  @override
  void didUpdateWidget(HopThongBao cu) {
    super.didUpdateWidget(cu);
    if (cu.chu != widget.chu || cu.lan != widget.lan) _batDau();
  }

  // Hiện câu mới và hẹn giờ ẩn; câu rỗng thì ẩn luôn
  void _batDau() {
    _hen?.cancel();
    _hien = widget.chu.isNotEmpty;
    if (_hien) {
      _hen = Timer(widget.thoiGian, () {
        if (mounted) setState(() => _hien = false);
      });
    }
  }

  @override
  void dispose() {
    _hen?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Nhip.vua,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, hieuUng) => FadeTransition(
        opacity: hieuUng,
        child: SizeTransition(sizeFactor: hieuUng, child: child),
      ),
      child: _hien
          ? KhungThongBao(
              key: ValueKey('${widget.lan}_${widget.chu}'),
              loai: widget.thanhCong ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
              noiDung: widget.chu,
              coIcon: false, // [PHIÊN 24] chỉ chữ + khung màu, không icon X / dấu tích
              margin: const EdgeInsets.only(top: 14),
            )
          : const SizedBox.shrink(key: ValueKey('an')),
    );
  }
}

// [PHIÊN 16] Vạch kẻ đường chạy chậm sang trái như đang lái xe trên đường
class _VachChay extends StatefulWidget {
  const _VachChay();

  @override
  State<_VachChay> createState() => _VachChayState();
}

class _VachChayState extends State<_VachChay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!giamChuyenDong(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 5,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => VachKeDuong(day: 5, dai: 26, cach: 16, dich: 1 - _c.value),
    ),
  );
}
