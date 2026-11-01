import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'dashboard_widgets.dart';

// [PHIÊN 14] BIỂU ĐỒ CHO DASHBOARD ĐIỀU HÀNH (dùng thư viện fl_chart)
// - TrendLineChart  : biểu đồ đường theo thời gian (báo cáo nhận / đã xử lý theo tháng)
// - SimpleBarChart  : biểu đồ cột 1 series (khung giờ, thứ trong tuần)
// - DonutChart      : biểu đồ tròn có lỗ giữa, chạm để xem từng phần [PHIÊN 14B]
// - MatrixHeatmap   : ma trận nhầm lẫn tô màu (vẽ bằng Table)
// Chạm vào điểm/cột để xem số chính xác

// 1 đường / 1 nhóm cột: tên, màu, các giá trị
class ChartSeries {
  final String name;
  final Color color;
  final List<num> values;
  const ChartSeries(this.name, this.color, this.values);
}

// Trục Y "tròn số": chọn bước 1-2-5-10-20-50... sao cho có tối đa 5 vạch
({double maxY, double interval}) thangDoY(num lonNhat) {
  final m = lonNhat <= 0 ? 1.0 : lonNhat.toDouble();
  double heSo = 1;
  while (true) {
    for (final b in const [1, 2, 5]) {
      final buoc = b * heSo;
      if (m / buoc <= 5) return (maxY: (m / buoc).ceil() * buoc, interval: buoc);
    }
    heSo *= 10;
  }
}

const TextStyle _chuTruc = TextStyle(fontSize: 10, color: DashColors.ink3);
const TextStyle _chuTooltipDam = TextStyle(
  color: Colors.white,
  fontWeight: FontWeight.bold,
  fontSize: 12,
);
const TextStyle _chuTooltip = TextStyle(color: Colors.white, fontSize: 12);

FlTitlesData _cacTruc({
  required List<String> labels,
  required double interval,
  int soNhanToiDa = 6,
}) {
  final buocNhan = (labels.length / soNhanToiDa).ceil().clamp(1, 1000);
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 30,
        interval: interval,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          child: Text(value.toInt().toString(), style: _chuTruc),
        ),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 24,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final i = value.toInt();
          if (i < 0 || i >= labels.length || value != i.toDouble()) return const SizedBox.shrink();
          // Thưa nhãn để không chồng chữ; luôn hiện nhãn cuối (hôm nay / tháng này)
          final cuoi = labels.length - 1;
          final hien = i == cuoi || (i % buocNhan == 0 && cuoi - i >= buocNhan);
          if (!hien) return const SizedBox.shrink();
          return SideTitleWidget(
            meta: meta,
            child: Text(labels[i], style: _chuTruc),
          );
        },
      ),
    ),
  );
}

FlGridData _luoi(double interval) => FlGridData(
  show: true,
  drawVerticalLine: false,
  horizontalInterval: interval,
  getDrawingHorizontalLine: (_) => const FlLine(color: DashColors.grid, strokeWidth: 1),
);

// ===================== BIỂU ĐỒ ĐƯỜNG =====================
class TrendLineChart extends StatelessWidget {
  final List<String> labels;
  final List<ChartSeries> series;
  final double height;

  const TrendLineChart({super.key, required this.labels, required this.series, this.height = 220});

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const DashEmpty();
    final lonNhat = series.expand((s) => s.values).fold<num>(0, (a, b) => b > a ? b : a);
    final truc = thangDoY(lonNhat);
    final itDiem = labels.length <= 14; // ít điểm thì vẽ chấm tròn

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (labels.length - 1).toDouble(),
          minY: 0,
          maxY: truc.maxY,
          gridData: _luoi(truc.interval),
          borderData: FlBorderData(
            show: true,
            border: const Border(bottom: BorderSide(color: DashColors.grid)),
          ),
          titlesData: _cacTruc(labels: labels, interval: truc.interval),
          lineBarsData: series
              .map(
                (s) => LineChartBarData(
                  spots: [
                    for (var i = 0; i < s.values.length; i++)
                      FlSpot(i.toDouble(), s.values[i].toDouble()),
                  ],
                  isCurved: true,
                  curveSmoothness: 0.2,
                  preventCurveOverShooting: true,
                  color: s.color,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: itDiem,
                    getDotPainter: (spot, pct, bar, index) => FlDotCirclePainter(
                      radius: 3,
                      color: s.color,
                      strokeWidth: 1.5,
                      strokeColor: Colors.white,
                    ),
                  ),
                  // 1 đường thì tô nhạt phía dưới cho dễ nhìn xu hướng
                  belowBarData: BarAreaData(
                    show: series.length == 1,
                    color: s.color.withValues(alpha: 0.10),
                  ),
                ),
              )
              .toList(),
          lineTouchData: LineTouchData(
            getTouchedSpotIndicator: (bar, indexes) => indexes
                .map(
                  (_) => TouchedSpotIndicatorData(
                    const FlLine(color: DashColors.ink3, strokeWidth: 1, dashArray: [4, 4]),
                    FlDotData(
                      getDotPainter: (spot, pct, bar, index) => FlDotCirclePainter(
                        radius: 4,
                        color: bar.color ?? DashColors.s1,
                        strokeWidth: 2,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
                )
                .toList(),
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => DashColors.tooltip,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              getTooltipItems: (spots) {
                return [
                  for (var k = 0; k < spots.length; k++)
                    LineTooltipItem(
                      k == 0 ? '${labels[spots[k].x.toInt()]}\n' : '',
                      _chuTooltipDam,
                      textAlign: TextAlign.left,
                      children: [
                        TextSpan(
                          text: '● ',
                          style: TextStyle(color: series[spots[k].barIndex].color, fontSize: 12),
                        ),
                        TextSpan(
                          text: '${series[spots[k].barIndex].name}: ${spots[k].y.toInt()}',
                          style: _chuTooltip,
                        ),
                      ],
                    ),
                ];
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ===================== BIỂU ĐỒ CỘT 1 SERIES =====================
class SimpleBarChart extends StatelessWidget {
  final List<String> labels;
  final List<num> values;
  final String name; // tên hiện trong tooltip
  final Color color;
  final double height;
  final int maxLabels;

  const SimpleBarChart({
    super.key,
    required this.labels,
    required this.values,
    required this.name,
    this.color = DashColors.s1,
    this.height = 170,
    this.maxLabels = 8,
  });

  @override
  Widget build(BuildContext context) {
    final lonNhat = values.fold<num>(0, (a, b) => b > a ? b : a);
    if (lonNhat == 0) return const DashEmpty();
    final truc = thangDoY(lonNhat);

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, c) {
          final rongCot = ((c.maxWidth - 40) / values.length * 0.65).clamp(3.0, 22.0);
          return BarChart(
            BarChartData(
              maxY: truc.maxY,
              alignment: BarChartAlignment.spaceAround,
              gridData: _luoi(truc.interval),
              borderData: FlBorderData(
                show: true,
                border: const Border(bottom: BorderSide(color: DashColors.grid)),
              ),
              titlesData: _cacTruc(labels: labels, interval: truc.interval, soNhanToiDa: maxLabels),
              barGroups: [
                for (var i = 0; i < values.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: values[i].toDouble(),
                        color: color,
                        width: rongCot,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ],
                  ),
              ],
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => DashColors.tooltip,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
                    '${labels[group.x]}\n',
                    _chuTooltipDam,
                    children: [TextSpan(text: '$name: ${rod.toY.toInt()}', style: _chuTooltip)],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ===================== BIỂU ĐỒ TRÒN (DONUT) =====================
// [PHIÊN 14B] Chạm vào 1 phần: phần đó nổi lên, giữa vòng hiện tên + số + %
class DonutSlice {
  final String label;
  final num value;
  final Color color;
  const DonutSlice(this.label, this.value, this.color);
}

class DonutChart extends StatefulWidget {
  final List<DonutSlice> slices;
  final double size;
  final String centerValue;
  final String centerLabel;

  const DonutChart({
    super.key,
    required this.slices,
    this.size = 128,
    required this.centerValue,
    this.centerLabel = '',
  });

  @override
  State<DonutChart> createState() => _DonutChartState();
}

class _DonutChartState extends State<DonutChart> {
  int? _chon; // phần đang được chạm

  @override
  Widget build(BuildContext context) {
    final coGiaTri = widget.slices.where((s) => s.value > 0).toList();
    final tong = coGiaTri.fold<num>(0, (a, s) => a + s.value);
    final doDay = widget.size * 0.17;
    final lo = widget.size / 2 - doDay - 4; // bán kính lỗ giữa
    final chon = _chon != null && _chon! < coGiaTri.length ? coGiaTri[_chon!] : null;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              startDegreeOffset: -90,
              sectionsSpace: coGiaTri.length > 1 ? 2 : 0,
              centerSpaceRadius: lo,
              sections: tong == 0
                  ? [
                      PieChartSectionData(
                        value: 1,
                        color: DashColors.grid,
                        radius: doDay,
                        showTitle: false,
                      ),
                    ]
                  : [
                      for (var i = 0; i < coGiaTri.length; i++)
                        PieChartSectionData(
                          value: coGiaTri[i].value.toDouble(),
                          color: coGiaTri[i].color,
                          radius: i == _chon ? doDay + 4 : doDay,
                          showTitle: false,
                        ),
                    ],
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  final i = response?.touchedSection?.touchedSectionIndex;
                  if (!event.isInterestedForInteractions || i == null || i < 0) {
                    if (_chon != null) setState(() => _chon = null);
                    return;
                  }
                  if (i != _chon) setState(() => _chon = i);
                },
              ),
            ),
          ),
          SizedBox(
            width: lo * 2 - 6,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  chon == null ? widget.centerValue : '${chon.value}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: DashColors.ink,
                  ),
                ),
                Text(
                  chon == null
                      ? widget.centerLabel
                      : '${chon.label} · ${(chon.value * 100 / tong).round()}%',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: DashColors.ink2, height: 1.15),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Chú thích cho biểu đồ tròn: chấm màu · tên · số · %
class DonutLegend extends StatelessWidget {
  final List<DonutSlice> slices;
  final bool hideZero;
  const DonutLegend(this.slices, {super.key, this.hideZero = false});

  @override
  Widget build(BuildContext context) {
    final tong = slices.fold<num>(0, (a, s) => a + s.value);
    final ds = hideZero ? slices.where((s) => s.value > 0).toList() : slices;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: ds
          .map(
            (s) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 5),
                Text(
                  '${s.label}: ${s.value}'
                  '${tong > 0 ? ' (${(s.value * 100 / tong).round()}%)' : ''}',
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                ),
              ],
            ),
          )
          .toList(),
    );
  }
}

// ===================== MA TRẬN TÔ MÀU =====================
// Hàng = giá trị thật, cột = dự đoán. Màu ô theo tỉ lệ trong HÀNG (đọc được độ phủ từng loại).
// Ô đường chéo (đoán đúng) có viền đậm
class MatrixHeatmap extends StatelessWidget {
  final List<String> rowLabels;
  final List<String> colLabels;
  final List<List<int>> matrix;
  final String cornerLabel;

  const MatrixHeatmap({
    super.key,
    required this.rowLabels,
    required this.colLabels,
    required this.matrix,
    this.cornerLabel = 'Thật \\ Đoán',
  });

  @override
  Widget build(BuildContext context) {
    final tong = matrix.fold<int>(0, (a, h) => a + h.fold<int>(0, (x, y) => x + y));
    if (tong == 0) return const DashEmpty();

    Widget o(Widget child, {Color? nen, bool vien = false}) => Container(
      height: 36,
      margin: const EdgeInsets.all(1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: nen,
        borderRadius: BorderRadius.circular(4),
        border: vien ? Border.all(color: DashColors.ink, width: 1.5) : null,
      ),
      child: child,
    );

    return Table(
      columnWidths: const {0: FixedColumnWidth(62)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            o(
              Text(
                cornerLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9, color: DashColors.ink3),
              ),
            ),
            for (final c in colLabels)
              o(
                Text(
                  c,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: DashColors.ink2,
                  ),
                ),
              ),
          ],
        ),
        for (var r = 0; r < rowLabels.length; r++)
          TableRow(
            children: [
              o(
                Text(
                  rowLabels[r],
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: DashColors.ink2,
                  ),
                ),
              ),
              for (var c = 0; c < colLabels.length; c++)
                Builder(
                  builder: (_) {
                    final tongHang = matrix[r].fold<int>(0, (a, b) => a + b);
                    final v = matrix[r][c];
                    final t = tongHang == 0 ? 0.0 : v / tongHang;
                    final nen = v == 0 ? DashColors.page : DashColors.rampAt(0.15 + t * 0.85);
                    final chuTrang = v > 0 && t > 0.45;
                    return o(
                      Text(
                        '$v',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: r == c ? FontWeight.bold : FontWeight.w500,
                          color: v == 0
                              ? DashColors.ink3
                              : (chuTrang ? Colors.white : DashColors.ink),
                        ),
                      ),
                      nen: nen,
                      vien: r == c,
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}
