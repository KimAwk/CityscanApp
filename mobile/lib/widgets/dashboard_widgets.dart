import 'package:flutter/material.dart';

import '../theme/app_theme.dart'; // [PHIÊN 15]

// [PHIÊN 14] KHỐI GIAO DIỆN DÙNG CHUNG CHO DASHBOARD ĐIỀU HÀNH
// Gồm: bảng màu, hàm định dạng số, khung thẻ có nút "Cách tính", ô KPI, chú thích,
// thanh xếp hạng, thanh chia phần, dòng điểm nổi bật

// ===================== BẢNG MÀU =====================
// Quy tắc: chữ luôn dùng màu chữ (ink), màu series chỉ dùng cho hình vẽ;
// màu gắn với ĐỐI TƯỢNG (vd "Báo cáo" luôn xanh dương) chứ không theo thứ hạng.
// 5 màu series theo thứ tự cố định, đã kiểm tra phân biệt được với người mù màu
class DashColors {
  // [PHIÊN 15] Dùng chung tông màu với bộ giao diện của cả app (theme/app_theme.dart)
  static const Color page = AppColors.nen; // nền trang
  static const Color card = Colors.white;
  static const Color ink = AppColors.nhua; // chữ chính
  static const Color ink2 = AppColors.chu2; // chữ phụ
  static const Color ink3 = AppColors.chu3; // chữ mờ, trục
  static const Color grid = Color(0xFFE3E8ED); // lưới, nền thanh
  static const Color tooltip = AppColors.nhua;

  static const Color s1 = AppColors.xanh; // xanh dương
  static const Color s2 = Color(0xFFEB6834); // cam
  static const Color s3 = Color(0xFF1BAF7A); // xanh ngọc
  static const Color s4 = Color(0xFFEDA100); // vàng
  static const Color s5 = Color(0xFFE87BA4); // hồng
  static const Color neutral = Color(0xFFB4BAC5); // "chưa có / khác"

  // Đối tượng xuất hiện ở nhiều biểu đồ -> giữ 1 màu
  static const Color reports = s1; // Báo cáo
  static const Color incidents = s2; // Sự cố mới
  static const Color resolved = s3; // Đã xử lý

  // Màu theo loại sự cố (cố định theo loại)
  static const Map<String, Color> category = {
    'pothole': s1,
    'land_subsidence': s3,
    'fallen_tree': s4,
    'road_crack': s2, // [PHIÊN 14D]
  };

  // Màu trạng thái: chỉ dùng cho tốt / cảnh báo / nguy cấp, LUÔN đi kèm icon + chữ
  static const Color good = Color(0xFF0CA30C);
  static const Color goodText = Color(0xFF087A08);
  static const Color warning = Color(0xFFFAB219);
  static const Color warningText = Color(0xFF8A5A00);
  static const Color critical = Color(0xFFD03B3B);

  // Thang 1 màu (xanh, nhạt -> đậm) cho phễu, độ tuổi tồn đọng, ma trận
  static const List<Color> ramp = [
    Color(0xFFCDE2FB),
    Color(0xFFB7D3F6),
    Color(0xFF9EC5F4),
    Color(0xFF86B6EF),
    Color(0xFF6DA7EC),
    Color(0xFF5598E7),
    Color(0xFF3987E5),
    Color(0xFF2A78D6),
    Color(0xFF256ABF),
    Color(0xFF1C5CAB),
    Color(0xFF184F95),
    Color(0xFF104281),
  ];

  // Màu trên thang theo tỉ lệ 0..1 (0 = gần như nền)
  static Color rampAt(double t) {
    final i = (t.clamp(0.0, 1.0) * (ramp.length - 1)).round();
    return ramp[i];
  }

  // n bước có thứ tự, bước nhạt nhất vẫn đủ đậm để nhìn rõ trên nền trắng
  static List<Color> ordinal(int n) {
    if (n <= 1) return [ramp[7]];
    return List.generate(n, (i) => ramp[3 + ((ramp.length - 4) * i / (n - 1)).round()]);
  }
}

// Tên ngắn dùng trong biểu đồ hẹp
const Map<String, String> kCategoryShort = {
  'pothole': 'Ổ gà',
  'land_subsidence': 'Sụt lún',
  'fallen_tree': 'Cây đổ',
  'road_crack': 'Nứt',
  'none': 'Không thấy',
};

const Map<String, String> kSeverityShort = {
  'low': 'Thấp',
  'medium': 'TB',
  'high': 'Cao',
  'danger': 'N.hiểm',
};

// ===================== ĐỊNH DẠNG SỐ =====================
class Fmt {
  static int so(dynamic x) => (x as num?)?.toInt() ?? 0;

  static double? thuc(dynamic x) => (x as num?)?.toDouble();

  // 0.8432 -> "84%"; null -> "—"
  static String phanTram(dynamic x, {int le = 0}) {
    final v = thuc(x);
    return v == null ? '—' : '${(v * 100).toStringAsFixed(le)}%';
  }

  static String thoiGian(dynamic gio) {
    final h = thuc(gio);
    if (h == null) return '—';
    if (h < 1) return '${(h * 60).round()} phút';
    if (h < 48) return '${h.toStringAsFixed(1)} giờ';
    return '${(h / 24).toStringAsFixed(1)} ngày';
  }

  static String hai(int n) => n.toString().padLeft(2, '0');

  static DateTime? ngayGio(dynamic iso) => DateTime.tryParse(iso?.toString() ?? '')?.toLocal();

  // "03/10/2026"
  static String ngay(dynamic iso, {bool coNam = true}) {
    final t = ngayGio(iso);
    if (t == null) return '';
    return coNam ? '${hai(t.day)}/${hai(t.month)}/${t.year}' : '${hai(t.day)}/${hai(t.month)}';
  }

  static String gioPhut(dynamic iso) {
    final t = ngayGio(iso);
    return t == null ? '' : '${hai(t.hour)}:${hai(t.minute)}';
  }
}

// ===================== CÁCH TÍNH =====================
// Bảng trượt từ dưới lên, giải thích công thức của 1 chỉ số (dùng khi thuyết trình / bị hỏi)
void showFormulaSheet(BuildContext context, String title, String info) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.functions, color: DashColors.s1),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cách tính · $title',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(info, style: const TextStyle(fontSize: 14, height: 1.5, color: DashColors.ink)),
            ],
          ),
        ),
      ),
    ),
  );
}

// ===================== KHUNG THẺ =====================
// Thẻ cho mỗi phần của dashboard. Có [info] thì hiện nút (i) mở phần "Cách tính"
class DashCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? info;
  final Widget? trailing;
  final Widget child;

  const DashCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.info,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: DashColors.card,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: const BorderSide(color: AppColors.vien),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: DashColors.ink,
                          ),
                        ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                ?trailing,
                if (info != null)
                  IconButton(
                    tooltip: 'Cách tính',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.info_outline, size: 20, color: DashColors.ink3),
                    onPressed: () => showFormulaSheet(context, title, info!),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

// Dòng tiêu đề nhỏ bên trong 1 thẻ
class DashSubtitle extends StatelessWidget {
  final String text;
  const DashSubtitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DashColors.ink2),
    ),
  );
}

// Khi 1 phần chưa có dữ liệu trong kỳ
class DashEmpty extends StatelessWidget {
  final String text;
  const DashEmpty([this.text = 'Chưa có dữ liệu trong kỳ này', Key? key]) : super(key: key);

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 24),
    alignment: Alignment.center,
    child: Column(
      children: [
        const Icon(Icons.inbox_outlined, color: DashColors.ink3),
        const SizedBox(height: 6),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: DashColors.ink3, fontSize: 13),
        ),
      ],
    ),
  );
}

// ===================== THAY ĐỔI SO VỚI KỲ TRƯỚC =====================
// better: 1 = tăng là tốt, -1 = giảm là tốt, 0 = trung tính (chỉ báo tăng/giảm)
// laTiLe: số là tỉ lệ -> thay đổi tính bằng điểm % thay vì %
class DeltaText extends StatelessWidget {
  final Map<String, dynamic> kpi;
  final int better;
  final bool laTiLe;
  final bool compact; // true: bỏ chữ "so với kỳ trước" (dùng trong bảng)

  const DeltaText({
    super.key,
    required this.kpi,
    this.better = 0,
    this.laTiLe = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final doi = Fmt.thuc(laTiLe ? kpi['delta'] : kpi['delta_pct']);
    if (doi == null) {
      return Text(
        compact ? '—' : 'Kỳ trước chưa có số liệu',
        style: const TextStyle(fontSize: 11, color: DashColors.ink3),
      );
    }
    final huong = doi > 0.0005 ? 1 : (doi < -0.0005 ? -1 : 0);
    final tot = huong * better;
    final mau = tot > 0
        ? DashColors.goodText
        : tot < 0
        ? DashColors.critical
        : DashColors.ink2;
    final icon = huong > 0
        ? Icons.trending_up
        : huong < 0
        ? Icons.trending_down
        : Icons.trending_flat;
    final chu = laTiLe
        ? '${doi >= 0 ? '+' : '−'}${(doi.abs() * 100).toStringAsFixed(1)} điểm %'
        : '${doi >= 0 ? '+' : '−'}${(doi.abs() * 100).toStringAsFixed(0)}%';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: mau),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            compact ? chu : '$chu so với kỳ trước',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: mau, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

// ===================== Ô KPI =====================
// Ô số liệu phụ (2 cột). [PHIÊN 14B] ratio (0..1) khác null thì hiện vòng tròn % thay cho icon;
// previous null thì không hiện dòng "Kỳ trước" (vd: số liệu tính tại thời điểm hiện tại)
class KpiTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? previous; // giá trị kỳ trước, đã định dạng
  final Widget? delta;
  final String? caption;
  final double? ratio;

  const KpiTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.previous,
    this.delta,
    this.caption,
    this.ratio,
  });

  @override
  Widget build(BuildContext context) {
    final Widget bieuTuong = ratio == null
        ? Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          )
        : SizedBox(
            width: 30,
            height: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: ratio!.clamp(0.0, 1.0),
                    strokeWidth: 4,
                    color: iconColor,
                    backgroundColor: DashColors.grid,
                  ),
                ),
                Icon(icon, size: 13, color: iconColor),
              ],
            ),
          );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        border: Border.all(color: AppColors.vien),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              bieuTuong,
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2, height: 1.2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: DashColors.ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          ?delta,
          if (previous != null)
            Text(
              'Kỳ trước: $previous',
              style: const TextStyle(fontSize: 11, color: DashColors.ink3),
            ),
          if (caption != null)
            Text(
              caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: DashColors.ink3),
            ),
        ],
      ),
    );
  }
}

// ===================== THẺ CHÍNH (TO, CÓ BIỂU ĐỒ TRÒN) =====================
// Bên trái: tên, con số lớn, thay đổi, chú thích. Bên phải: biểu đồ tròn. Dưới: chú thích màu
class MainKpiCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;
  final Widget? delta;
  final String? caption;
  final Widget chart; // biểu đồ tròn
  final Widget? legend;
  final String? info;

  const MainKpiCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.chart,
    this.delta,
    this.caption,
    this.legend,
    this.info,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DashColors.grid),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: iconColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(icon, size: 18, color: iconColor),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: DashColors.ink2,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: DashColors.ink,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ?delta,
                    if (caption != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          caption!,
                          style: const TextStyle(fontSize: 12, color: DashColors.ink2, height: 1.3),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              chart,
              if (info != null)
                SizedBox(
                  width: 28,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: 'Cách tính',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.info_outline, size: 18, color: DashColors.ink3),
                    onPressed: () => showFormulaSheet(context, title, info!),
                  ),
                ),
            ],
          ),
          if (legend != null) ...[const SizedBox(height: 12), legend!],
        ],
      ),
    );
  }
}

// ===================== THANH 2 LỚP =====================
// Thanh nền = tổng (vd đã nhận), phần đậm bên trong = phần con (vd đã xử lý)
class DualBar extends StatelessWidget {
  final Widget? leading;
  final String label;
  final num total;
  final num part;
  final num max;
  final Color color;
  final String trailing;

  const DualBar({
    super.key,
    required this.label,
    required this.total,
    required this.part,
    required this.max,
    required this.color,
    required this.trailing,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final tiLeTong = max <= 0 ? 0.0 : (total / max).clamp(0.0, 1.0).toDouble();
    final tiLeCon = max <= 0 ? 0.0 : (part / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          SizedBox(
            width: 82,
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: DashColors.ink),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Container(height: 14, color: Colors.transparent),
                  Container(
                    height: 14,
                    width: c.maxWidth * tiLeTong,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Container(
                    height: 14,
                    width: c.maxWidth * tiLeCon,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(
              trailing,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: DashColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== THANH TIẾN TRÌNH 1 BƯỚC =====================
// "1. Chụp / chọn ảnh ........ 95%" + thanh chạy như thanh loading
class StepBar extends StatelessWidget {
  final int index;
  final String label;
  final double? rate; // 0..1
  final String? detail;
  final Color color;

  const StepBar({
    super.key,
    required this.index,
    required this.label,
    required this.rate,
    this.detail,
    this.color = DashColors.s1,
  });

  @override
  Widget build(BuildContext context) {
    final v = (rate ?? 0).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 10,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Text(
                  '$index',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13, color: DashColors.ink)),
              ),
              if (detail != null)
                Text('$detail  ', style: const TextStyle(fontSize: 11, color: DashColors.ink3)),
              Text(
                Fmt.phanTram(rate),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: DashColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: v),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, x, _) => ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: x,
                minHeight: 9,
                color: color,
                backgroundColor: DashColors.grid,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== CHÚ THÍCH MÀU =====================
class LegendItem {
  final Color color;
  final String label;
  const LegendItem(this.color, this.label);
}

class DashLegend extends StatelessWidget {
  final List<LegendItem> items;
  const DashLegend(this.items, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 14,
    runSpacing: 6,
    children: items
        .map(
          (e) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: e.color, borderRadius: BorderRadius.circular(3)),
              ),
              const SizedBox(width: 5),
              Text(e.label, style: const TextStyle(fontSize: 12, color: DashColors.ink2)),
            ],
          ),
        )
        .toList(),
  );
}

// ===================== THANH XẾP HẠNG =====================
// 1 dòng: biểu tượng · tên · thanh ngang · con số (+ phần trăm)
class RankBar extends StatelessWidget {
  final Widget? leading;
  final String label;
  final num value;
  final num max;
  final Color color;
  final String? trailing;

  const RankBar({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.color,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final tiLe = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          SizedBox(
            width: 100,
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: DashColors.ink),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: DashColors.grid,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Container(
                    height: 10,
                    width: c.maxWidth * tiLe,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 80,
            child: Text(
              trailing ?? '$value',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: DashColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== THANH CHIA PHẦN (100%) =====================
// Một thanh dài chia thành các đoạn theo tỉ lệ, khe trắng 2px giữa các đoạn
class SegmentPart {
  final num value;
  final Color color;
  final String label;
  const SegmentPart(this.value, this.color, this.label);
}

class SegmentBar extends StatelessWidget {
  final List<SegmentPart> parts;
  final double height;
  final bool showLegend;

  const SegmentBar(this.parts, {super.key, this.height = 14, this.showLegend = true});

  @override
  Widget build(BuildContext context) {
    final tong = parts.fold<num>(0, (a, p) => a + p.value);
    final coGiaTri = parts.where((p) => p.value > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: height,
            child: tong == 0
                ? Container(color: DashColors.grid)
                : Row(
                    children: [
                      for (var i = 0; i < coGiaTri.length; i++)
                        Expanded(
                          flex: (coGiaTri[i].value * 1000 ~/ tong).clamp(1, 1000),
                          child: Container(
                            margin: EdgeInsets.only(right: i == coGiaTri.length - 1 ? 0 : 2),
                            color: coGiaTri[i].color,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
        if (showLegend) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: parts.map((p) {
              final pct = tong == 0 ? '' : ' (${(p.value * 100 / tong).round()}%)';
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: p.color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${p.label}: ${p.value}$pct',
                    style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

// ===================== CHỈ SỐ LỚN + GIẢI THÍCH =====================
class BigMetric extends StatelessWidget {
  final String value;
  final String label;
  final String? caption;
  final Color? accent; // vạch màu bên trái (tùy chọn)

  const BigMetric({super.key, required this.value, required this.label, this.caption, this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: DashColors.page,
        borderRadius: BorderRadius.circular(10),
        border: accent == null ? null : Border(left: BorderSide(color: accent!, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: DashColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: DashColors.ink,
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                caption!,
                style: const TextStyle(fontSize: 11, color: DashColors.ink2, height: 1.3),
              ),
            ),
        ],
      ),
    );
  }
}

// Lưới 2 cột tự co theo bề ngang màn hình
class TwoColumnGrid extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const TwoColumnGrid({super.key, required this.children, this.gap = 10});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // [PHIÊN 27] Màn rộng (web): tối đa 4 ô / hàng
        final cot = c.maxWidth >= 900 ? children.length.clamp(2, 4) : 2;
        final rong = (c.maxWidth - gap * (cot - 1)) / cot;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children.map((w) => SizedBox(width: rong, child: w)).toList(),
        );
      },
    );
  }
}

// ===================== ĐIỂM NỔI BẬT =====================
// type: good | warning | critical | info. Màu luôn đi kèm icon để không phụ thuộc màu
class HighlightRow extends StatelessWidget {
  final String type;
  final String text;
  const HighlightRow({super.key, required this.type, required this.text});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color mau) = switch (type) {
      'good' => (Icons.check_circle, DashColors.good),
      'warning' => (Icons.warning_amber_rounded, DashColors.warning),
      'critical' => (Icons.error, DashColors.critical),
      _ => (Icons.insights, DashColors.s1),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: mau),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, color: DashColors.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
