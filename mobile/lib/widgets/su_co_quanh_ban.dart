import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app_constants.dart';
import '../services/api_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'severity_chip.dart';

// [PHIÊN 19] DANH SÁCH SỰ CỐ QUANH BẠN (dùng chung)
// Mở từ 2 chỗ, cùng một bảng:
//   - Thanh cảnh báo nguy hiểm (services/danger_watcher.dart) -> nút "Xem danh sách"
//   - Viên tóm tắt khu vực trên bản đồ (screens/map_screen.dart) -> bấm vào viên
// Bấm 1 sự cố trong danh sách: chuyển sang bản đồ, đưa tới đúng chỗ và mở thông tin sự cố.

const double kBanKinhQuanhBan = 2000; // mét, giống cảnh báo khi đang di chuyển (backend 2 km)

// Bản đồ đang mở nghe giá trị này: có sự cố được gửi vào thì đưa bản đồ tới và mở thông tin
final ValueNotifier<dynamic> suCoCanXemTrenBanDo = ValueNotifier<dynamic>(null);

// Khoảng cách 2 điểm trên mặt đất (công thức haversine), đơn vị mét
double soMet(LatLng a, LatLng b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

String _mucCua(dynamic s) => (s['severity'] ?? s['ai_severity'] ?? 'none').toString();

// Sự cố chưa xử lý trong bán kính, gần nhất trước: (sự cố, khoảng cách mét)
List<(dynamic, double)> locSuCoQuanh(List<dynamic> ds, LatLng toi) {
  final kq = <(dynamic, double)>[];
  for (final s in ds) {
    if (s['status'] == 'resolved' || s['latitude'] == null || s['longitude'] == null) continue;
    final m = soMet(
      toi,
      LatLng((s['latitude'] as num).toDouble(), (s['longitude'] as num).toDouble()),
    );
    if (m <= kBanKinhQuanhBan) kq.add((s, m));
  }
  kq.sort((a, b) => a.$2.compareTo(b.$2));
  return kq;
}

String khoangCachChu(double m) {
  if (m < 30) return 'Ngay chỗ bạn đang đứng';
  if (m < 1000) return 'Cách bạn ${(m / 10).round() * 10} m';
  return 'Cách bạn ${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

// Mở bảng danh sách. dsCoSan: danh sách sự cố đã tải sẵn (bản đồ), null thì tự tải.
// chiNguyHiem: mở sẵn bộ lọc "Nguy hiểm" (khi mở từ thanh cảnh báo)
Future<void> hienSuCoQuanhBan(
  BuildContext context, {
  required LatLng viTri,
  List<dynamic>? dsCoSan,
  bool chiNguyHiem = false,
  required void Function(dynamic suCo) khiChon,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) =>
        _BangSuCoQuanh(viTri: viTri, dsCoSan: dsCoSan, chiNguyHiem: chiNguyHiem, khiChon: khiChon),
  );
}

class _BangSuCoQuanh extends StatefulWidget {
  final LatLng viTri;
  final List<dynamic>? dsCoSan;
  final bool chiNguyHiem;
  final void Function(dynamic suCo) khiChon;
  const _BangSuCoQuanh({
    required this.viTri,
    this.dsCoSan,
    required this.chiNguyHiem,
    required this.khiChon,
  });

  @override
  State<_BangSuCoQuanh> createState() => _BangSuCoQuanhState();
}

class _BangSuCoQuanhState extends State<_BangSuCoQuanh> {
  List<(dynamic, double)>? _ds; // null = đang tải
  late bool _chiNguy = widget.chiNguyHiem;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final goc = widget.dsCoSan ?? await ApiService.getMapReports();
    if (!mounted) return;
    setState(() => _ds = locSuCoQuanh(goc, widget.viTri));
  }

  @override
  Widget build(BuildContext context) {
    final tatCa = _ds;
    final nguy = tatCa?.where((e) => _mucCua(e.$1) == 'danger').length ?? 0;
    // Lọc "Nguy hiểm" chỉ có tác dụng khi khu vực có sự cố nguy hiểm
    final chiNguy = _chiNguy && nguy > 0;
    final ds = tatCa == null || !chiNguy
        ? tatCa
        : tatCa.where((e) => _mucCua(e.$1) == 'danger').toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sự cố trong 2 km quanh bạn',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                const SizedBox(height: 2),
                Text(
                  tatCa == null
                      ? 'Đang tìm sự cố quanh bạn...'
                      : tatCa.isEmpty
                      ? 'Chưa có sự cố nào đang chờ xử lý quanh bạn'
                      : '${tatCa.length} sự cố chưa xử lý, xếp từ gần tới xa',
                  style: const TextStyle(color: AppColors.chu2),
                ),
                // Lọc nhanh: tất cả / chỉ mức nguy hiểm
                if (tatCa != null && nguy > 0) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text('Tất cả  ${tatCa.length}'),
                        selected: !chiNguy,
                        onSelected: (_) => setState(() => _chiNguy = false),
                      ),
                      ChoiceChip(
                        showCheckmark: false,
                        avatar: const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.nguy,
                        ),
                        label: Text('Nguy hiểm  $nguy'),
                        selected: chiNguy,
                        onSelected: (_) => setState(() => _chiNguy = true),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ds == null
                ? const SizedBox(height: 260, child: DanhSachXuong(anh: 44, soThe: 3))
                : ds.isEmpty
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 36),
                    child: Column(
                      children: [
                        OBieuTuong(Icons.verified_rounded, AppColors.tot, size: 60),
                        SizedBox(height: 12),
                        Text(
                          'Khu vực quanh bạn đang ổn',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: ds.length,
                    itemBuilder: (_, i) => XuatHien.thuTu(
                      i,
                      key: ValueKey('quanh_${chiNguy}_${ds[i].$1['id']}'),
                      doTruot: 12,
                      child: _dong(ds[i].$1, ds[i].$2),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _dong(dynamic s, double m) {
    final muc = _mucCua(s);
    final nguyHiem = muc == 'danger';
    final mau = kSeverityColors[muc] ?? AppColors.chu3;
    final String diaChi = s['address_text'] ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NhanNhun(
        child: Material(
          color: nguyHiem ? AppColors.nguyNhat : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.boThe),
            side: BorderSide(
              color: nguyHiem ? AppColors.nguy.withValues(alpha: 0.45) : AppColors.vien,
              width: nguyHiem ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.boThe),
            onTap: () {
              Navigator.pop(context);
              widget.khiChon(s);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                children: [
                  OBieuTuong(kCategoryIcons[s['category_code']] ?? Icons.report, mau, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                kCategoryNames[s['category_code']] ?? 'Sự cố',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          khoangCachChu(m),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: nguyHiem ? const Color(0xFFA32626) : AppColors.chu,
                          ),
                        ),
                        if (diaChi.isNotEmpty)
                          Text(
                            diaChi,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.chu3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
