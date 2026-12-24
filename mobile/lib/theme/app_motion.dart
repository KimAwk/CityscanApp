import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'app_theme.dart';

// [PHIÊN 16] HOẠT HỌA DÙNG CHUNG CHO CẢ APP
// Nguyên tắc: chuyển động để báo "cái gì vừa thay đổi" (mở, chọn, xong, đang tải), nhanh và êm.
// Máy bật "Giảm chuyển động" (Cài đặt trợ năng) thì mọi hiệu ứng ở đây tự tắt.

class Nhip {
  static const Duration nhanh = Duration(milliseconds: 180);
  static const Duration vua = Duration(milliseconds: 320);
  static const Duration cham = Duration(milliseconds: 520);
  static const Curve ra = Curves.easeOutCubic; // vào màn hình: nhanh rồi chậm dần
  static const Curve nay = Curves.easeOutBack; // bật nhẹ khi xuất hiện (nút, huy hiệu)
}

bool giamChuyenDong(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// ===================== XUẤT HIỆN =====================
// Hiện dần + trượt nhẹ lên. Dùng thuTu để các thẻ trong danh sách hiện lần lượt.
class XuatHien extends StatefulWidget {
  final Widget child;
  final Duration treo; // chờ bao lâu mới bắt đầu
  final Duration thoiGian;
  final double doTruot; // trượt từ dưới lên bao nhiêu px
  final double thuNho; // 0.0 = không phóng; 0.04 = bắt đầu từ 96%

  const XuatHien({
    super.key,
    required this.child,
    this.treo = Duration.zero,
    this.thoiGian = Nhip.cham,
    this.doTruot = 18,
    this.thuNho = 0,
  });

  // Phần tử thứ i trong danh sách: mỗi phần tử trễ hơn 45ms, tối đa 8 phần tử đầu
  factory XuatHien.thuTu(int i, {Key? key, required Widget child, double doTruot = 18}) => XuatHien(
    key: key,
    treo: Duration(milliseconds: 45 * math.min(i, 8)),
    doTruot: doTruot,
    child: child,
  );

  @override
  State<XuatHien> createState() => _XuatHienState();
}

class _XuatHienState extends State<XuatHien> with SingleTickerProviderStateMixin {
  // Phần tử có key đã hiện 1 lần thì cuộn ra rồi cuộn lại không hiện lại từ đầu
  static final Set<Key> _daHien = {};

  late final AnimationController _c = AnimationController(vsync: this, duration: widget.thoiGian);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Nhip.ra);
  bool _daChay = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_daChay) return;
    _daChay = true;
    final k = widget.key;
    if (k != null) {
      if (_daHien.contains(k)) {
        _c.value = 1;
        return;
      }
      if (_daHien.length > 400) _daHien.clear();
      _daHien.add(k);
    }
    if (giamChuyenDong(context)) {
      _c.value = 1;
    } else if (widget.treo == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.treo, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (_, child) {
      final v = _t.value;
      return Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - v) * widget.doTruot),
          child: widget.thuNho == 0
              ? child
              : Transform.scale(scale: 1 - widget.thuNho * (1 - v), child: child),
        ),
      );
    },
  );
}

// ===================== NHẤN NHÚN =====================
// Bấm giữ thì co lại 3% rồi bật ra: cảm giác "bấm thật" cho thẻ và nút lớn.
// Chỉ nghe sự kiện chạm, không chặn InkWell / onTap của widget con.
class NhanNhun extends StatefulWidget {
  final Widget child;
  final double co;
  final bool batTat;
  const NhanNhun({super.key, required this.child, this.co = 0.97, this.batTat = true});

  @override
  State<NhanNhun> createState() => _NhanNhunState();
}

class _NhanNhunState extends State<NhanNhun> {
  bool _dangNhan = false;

  void _dat(bool v) {
    if (_dangNhan != v && mounted) setState(() => _dangNhan = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.batTat || giamChuyenDong(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _dat(true),
      onPointerUp: (_) => _dat(false),
      onPointerCancel: (_) => _dat(false),
      child: AnimatedScale(
        scale: _dangNhan ? widget.co : 1,
        duration: Nhip.nhanh,
        curve: _dangNhan ? Curves.easeOut : Nhip.nay,
        child: widget.child,
      ),
    );
  }
}

// ===================== SỐ CHẠY =====================
// Con số đếm từ giá trị cũ lên giá trị mới (lần đầu đếm từ 0)
class SoChay extends StatelessWidget {
  final num gia;
  final TextStyle? kieu;
  final String Function(num)? dinhDang;
  final Duration thoiGian;
  const SoChay(
    this.gia, {
    super.key,
    this.kieu,
    this.dinhDang,
    this.thoiGian = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    final hien = dinhDang ?? (v) => v.round().toString();
    if (giamChuyenDong(context)) return Text(hien(gia), style: kieu);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: gia.toDouble()),
      duration: thoiGian,
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(hien(v), style: kieu),
    );
  }
}

// ===================== KHUNG XƯƠNG (đang tải) =====================
// Các khối xám có vệt sáng chạy qua, giữ đúng bố cục thật trong lúc chờ dữ liệu
class LopLapLanh extends StatefulWidget {
  final Widget child;
  const LopLapLanh({super.key, required this.child});

  @override
  State<LopLapLanh> createState() => _LopLapLanhState();
}

class _LopLapLanhState extends State<LopLapLanh> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (r) {
        final x = -1.0 + 3.0 * _c.value; // vệt sáng đi từ trái sang phải
        return LinearGradient(
          begin: Alignment(x - 1, 0),
          end: Alignment(x, 0),
          colors: const [Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)],
        ).createShader(r);
      },
      child: child,
    ),
  );
}

class KhoiXuong extends StatelessWidget {
  final double? rong;
  final double cao;
  final double bo;
  const KhoiXuong({super.key, this.rong, this.cao = 12, this.bo = 6});

  @override
  Widget build(BuildContext context) => Container(
    width: rong,
    height: cao,
    decoration: BoxDecoration(
      color: const Color(0xFFE2E7EC),
      borderRadius: BorderRadius.circular(bo),
    ),
  );
}

// Danh sách thẻ đang tải: ô ảnh vuông + 3 dòng chữ (dùng cho lịch sử, thông báo, danh sách duyệt)
class DanhSachXuong extends StatelessWidget {
  final int soThe;
  final double anh; // cạnh ô ảnh, 0 = không có ảnh
  final EdgeInsets padding;
  const DanhSachXuong({
    super.key,
    this.soThe = 5,
    this.anh = 78,
    this.padding = const EdgeInsets.fromLTRB(14, 8, 14, 20),
  });

  @override
  Widget build(BuildContext context) => LopLapLanh(
    child: ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: soThe,
      itemBuilder: (_, i) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTheme.boThe),
          border: Border.all(color: AppColors.vien),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (anh > 0) ...[
              KhoiXuong(rong: anh, cao: anh, bo: AppTheme.boO),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KhoiXuong(rong: 120 + (i % 3) * 30.0, cao: 15),
                  const SizedBox(height: 10),
                  const KhoiXuong(rong: 90, cao: 20, bo: 10),
                  const SizedBox(height: 10),
                  const KhoiXuong(cao: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ===================== CHUYỂN TRANG =====================
// Mở màn mới: trượt nhẹ từ phải + hiện dần; màn cũ lùi nhẹ sang trái và mờ đi
class ChuyenTrangMuot extends PageTransitionsBuilder {
  const ChuyenTrangMuot();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final vao = CurvedAnimation(
      parent: animation,
      curve: Nhip.ra,
      reverseCurve: Curves.easeInCubic,
    );
    final lui = CurvedAnimation(parent: secondaryAnimation, curve: Nhip.ra);
    // [PHIÊN 27] Web, màn hình rộng: trang mở thêm (chi tiết sự cố, nhật ký, thông báo...) rộng tối đa
    // 1200 cho dễ đọc, nền 2 bên cùng màu nền trang (không dùng dải xám).
    // Màn toàn màn hình (mở app, đăng nhập, đăng ký, màn khung) là route có tên: không thu hẹp
    if (kIsWeb && route.settings.name == null && MediaQuery.sizeOf(context).width >= 1000) {
      child = ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1200), child: child),
        ),
      );
    }
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-0.06, 0)).animate(lui),
      child: FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.6).animate(lui),
        child: SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(vao),
          child: FadeTransition(opacity: vao, child: child),
        ),
      ),
    );
  }
}

// ===================== NHỊP THỞ =====================
// Vòng tròn lan ra rồi mờ dần, lặp lại: báo "đang hoạt động" (vị trí của bạn, AI đang xem ảnh)
class VongLan extends StatefulWidget {
  final Color mau;
  final double size;
  final Widget? child;
  const VongLan({super.key, required this.mau, this.size = 48, this.child});

  @override
  State<VongLan> createState() => _VongLanState();
}

class _VongLanState extends State<VongLan> with SingleTickerProviderStateMixin {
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
    width: widget.size,
    height: widget.size,
    child: AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: widget.size * (0.45 + 0.55 * _c.value),
            height: widget.size * (0.45 + 0.55 * _c.value),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.mau.withValues(alpha: 0.28 * (1 - _c.value)),
            ),
          ),
          ?child,
        ],
      ),
    ),
  );
}

// ===================== DẤU TÍCH TỰ VẼ =====================
// Vòng tròn + dấu tích được vẽ ra từng nét: dùng khi gửi báo cáo thành công
class DauTichVe extends StatefulWidget {
  final Color mau;
  final double size;
  const DauTichVe({super.key, this.mau = AppColors.tot, this.size = 84});

  @override
  State<DauTichVe> createState() => _DauTichVeState();
}

class _DauTichVeState extends State<DauTichVe> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (giamChuyenDong(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) =>
        CustomPaint(size: Size.square(widget.size), painter: _VeDauTich(_c.value, widget.mau)),
  );
}

class _VeDauTich extends CustomPainter {
  final double t;
  final Color mau;
  _VeDauTich(this.t, this.mau);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    // Nền tròn phóng ra (0 -> 0.45), vòng viền chạy (0.1 -> 0.6), dấu tích vẽ (0.5 -> 1)
    final nen = Curves.easeOutBack.transform((t / 0.45).clamp(0.0, 1.0));
    canvas.drawCircle(c, r * 0.92 * nen, Paint()..color = mau.withValues(alpha: 0.14));
    final vong = ((t - 0.1) / 0.5).clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.92),
      -math.pi / 2,
      2 * math.pi * Curves.easeInOut.transform(vong),
      false,
      Paint()
        ..color = mau
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.06
        ..strokeCap = StrokeCap.round,
    );
    final tich = ((t - 0.5) / 0.5).clamp(0.0, 1.0);
    if (tich == 0) return;
    final p1 = Offset(size.width * 0.30, size.height * 0.52);
    final p2 = Offset(size.width * 0.44, size.height * 0.66);
    final p3 = Offset(size.width * 0.71, size.height * 0.38);
    final duong = Path()..moveTo(p1.dx, p1.dy);
    final d1 = (p2 - p1).distance;
    final d2 = (p3 - p2).distance;
    final dai = (d1 + d2) * Curves.easeOut.transform(tich);
    if (dai <= d1) {
      final q = p1 + (p2 - p1) * (dai / d1);
      duong.lineTo(q.dx, q.dy);
    } else {
      duong.lineTo(p2.dx, p2.dy);
      final q = p2 + (p3 - p2) * ((dai - d1) / d2);
      duong.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(
      duong,
      Paint()
        ..color = mau
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.085
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_VeDauTich old) => old.t != t || old.mau != mau;
}

// ===================== VIỀN NÉT ĐỨT =====================
// Khung nét đứt bo góc (ô "thêm ảnh"), nét chạy chậm quanh khung để mời bấm
class VienNetDut extends StatefulWidget {
  final Widget child;
  final Color mau;
  final double bo;
  final bool chay;
  const VienNetDut({
    super.key,
    required this.child,
    this.mau = AppColors.chu3,
    this.bo = AppTheme.boO,
    this.chay = true,
  });

  @override
  State<VienNetDut> createState() => _VienNetDutState();
}

class _VienNetDutState extends State<VienNetDut> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.chay && !giamChuyenDong(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) =>
        CustomPaint(foregroundPainter: _VeNetDut(widget.mau, widget.bo, _c.value), child: child),
  );
}

class _VeNetDut extends CustomPainter {
  final Color mau;
  final double bo;
  final double dich;
  _VeNetDut(this.mau, this.bo, this.dich);

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(bo));
    final but = Paint()
      ..color = mau
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    const dai = 9.0;
    const cach = 7.0;
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      var x = -(dai + cach) + dich * (dai + cach) * 6 % (dai + cach);
      while (x < m.length) {
        final a = x.clamp(0.0, m.length);
        final b = (x + dai).clamp(0.0, m.length);
        if (b > a) canvas.drawPath(m.extractPath(a, b), but);
        x += dai + cach;
      }
    }
  }

  @override
  bool shouldRepaint(_VeNetDut old) => old.dich != dich || old.mau != mau;
}
