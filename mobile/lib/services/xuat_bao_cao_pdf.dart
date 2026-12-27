import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../app_constants.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/thong_bao_app.dart';

// [PHIÊN 26] XUẤT BÁO CÁO ĐIỀU HÀNH RA PDF (Ban quản lý)
// Lấy đúng số liệu Dashboard đang xem (cùng kỳ, cùng bộ lọc) và dựng thành báo cáo A4 dạng văn bản:
//   tóm tắt chỉ số so với kỳ trước · việc cần xử lý ngay · nhận xét · tình hình xử lý · theo loại ·
//   theo khu vực · sự cố được báo nhiều nhất · nhân viên hiện trường · kiểm duyệt · AI.
// Font Roboto (có đủ dấu tiếng Việt) tải từ Google Fonts lần đầu, cần mạng.
// Mở bằng hộp thoại in của Android: xem trước, "Lưu dưới dạng PDF" hoặc in; hoặc chia sẻ file.

Map<String, dynamic> _m(dynamic x) => x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<Map<String, dynamic>> _ds(dynamic x) => x is List ? x.map(_m).toList() : const [];

/// Các việc gấp, dùng chung cho thẻ "Cần xử lý ngay" và báo cáo PDF.
/// Mỗi dòng: (mức: critical | warning, nội dung, tab Dashboard liên quan)
List<(String, String, int)> viecCanXuLy(Map<String, dynamic> d) {
  final b = _m(d['backlog']);
  final o = _m(d['operations']);
  final q = _m(o['overdue']);
  final p = _m(o['pipeline']);
  final md = _m(d['moderation']);
  final choDuyetLau = (Fmt.thuc(b['oldest_pending_hours']) ?? 0) >= 24;
  return [
    if (Fmt.so(b['overdue_danger']) > 0)
      (
        'critical',
        '${Fmt.so(b['overdue_danger'])} sự cố Nguy hiểm quá '
            '${Fmt.so(_m(b['sla_hours'])['danger'])} giờ chưa xử lý',
        1,
      ),
    if (Fmt.so(q['unassigned']) > 0)
      ('critical', '${Fmt.so(q['unassigned'])} sự cố quá hạn chưa có nhân viên nhận', 1),
    if (Fmt.so(q['in_progress']) > 0)
      ('warning', '${Fmt.so(q['in_progress'])} sự cố quá hạn, nhân viên đang làm', 1),
    if (Fmt.so(p['pending_verification']) > 0)
      ('warning', '${Fmt.so(p['pending_verification'])} việc đã sửa xong, chờ nghiệm thu', 1),
    if (Fmt.so(b['pending_review']) > 0 && choDuyetLau)
      (
        'warning',
        '${Fmt.so(b['pending_review'])} báo cáo chờ duyệt, lâu nhất '
            '${Fmt.thoiGian(b['oldest_pending_hours'])}',
        2,
      ),
    if (Fmt.so(md['flagged_moderators']) > 0)
      (
        'warning',
        '${Fmt.so(md['flagged_moderators'])} kiểm duyệt viên có dấu hiệu từ chối / ghi vi phạm sai',
        2,
      ),
    if (Fmt.so(md['appeals_pending']) > 0)
      ('warning', '${Fmt.so(md['appeals_pending'])} yêu cầu kiểm tra lại tài khoản bị khóa đang chờ', 2),
  ];
}

class XuatBaoCaoPdf {
  static const _tenViPham = {
    'fake_image': 'Ảnh giả / không phải hiện trường',
    'spam': 'Spam',
    'false_location': 'Sai vị trí',
    'wrong_type_warned': 'Sai loại sự cố',
  };

  static const _mauChinh = PdfColor.fromInt(0xFF1F2A37);
  static const _mauPhu = PdfColor.fromInt(0xFF6B7280);
  static const _mauVien = PdfColor.fromInt(0xFFD1D5DB);
  static const _mauNen = PdfColor.fromInt(0xFFF3F4F6);
  static const _mauDo = PdfColor.fromInt(0xFFC62828);
  static const _mauCam = PdfColor.fromInt(0xFFB26A00);

  /// Hỏi cách xuất (xem / in / lưu PDF, hoặc chia sẻ) rồi dựng file.
  static Future<void> moMenu(BuildContext context, Map<String, dynamic> d) async {
    final chon = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Xuất báo cáo PDF theo đúng kỳ đang xem trên Dashboard',
                style: TextStyle(fontSize: 13, color: DashColors.ink2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('Xem trước, in hoặc lưu PDF'),
              subtitle: const Text('Chọn "Lưu dưới dạng PDF" trong hộp thoại in'),
              onTap: () => Navigator.pop(ctx, 'in'),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Chia sẻ file PDF'),
              subtitle: const Text('Gửi qua Zalo, Gmail, Drive...'),
              onTap: () => Navigator.pop(ctx, 'chia_se'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chon == null || !context.mounted) return;

    final tenFile = 'CityScan_bao_cao_${_m(d['period'])['key'] ?? 'ky'}.pdf'.replaceAll(':', '-');
    try {
      hienThongBaoNhanh(context, 'Đang tạo báo cáo PDF...');
      // [DF_15] Dựng xong file rồi mới mở hộp thoại in / chia sẻ: lỗi khi dựng thì báo được ngay
      final bytes = await taoPdf(d);
      if (chon == 'in') {
        await Printing.layoutPdf(name: tenFile, onLayout: (_) => bytes);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: tenFile);
      }
    } catch (e) {
      if (context.mounted) {
        hienThongBaoNhanh(
          context,
          'Không tạo được PDF. Kiểm tra kết nối mạng rồi thử lại.',
          loai: LoaiThongBao.loi,
        );
      }
    }
  }

  // ---------- Định dạng ----------
  static String _so(dynamic x) => x == null ? '—' : '${Fmt.so(x)}';

  // Thay đổi so với kỳ trước: số lượng / giờ -> %, tỉ lệ -> điểm %
  static String _doi(dynamic nay, dynamic truoc, int kieu) {
    final a = Fmt.thuc(nay);
    final b = Fmt.thuc(truoc);
    if (a == null || b == null) return '—';
    if (kieu == 1) {
      final diem = ((a - b) * 100).round();
      return diem == 0 ? 'không đổi' : '${diem > 0 ? '+' : ''}$diem điểm %';
    }
    if (b == 0) return a == 0 ? 'không đổi' : 'mới có';
    final pt = ((a - b) / b * 100).round();
    return pt == 0 ? 'không đổi' : '${pt > 0 ? '+' : ''}$pt%';
  }

  static String _giaTri(dynamic x, int kieu) => switch (kieu) {
    1 => Fmt.phanTram(x),
    2 => Fmt.thoiGian(x),
    _ => _so(x),
  };

  /// Dựng file PDF từ dữ liệu Dashboard.
  static Future<Uint8List> taoPdf(Map<String, dynamic> d) async {
    final thuong = await PdfGoogleFonts.robotoRegular();
    final dam = await PdfGoogleFonts.robotoBold();
    final nghieng = await PdfGoogleFonts.robotoItalic();
    // [DF_15] Mất mạng thì thư viện lặng lẽ thay bằng Helvetica (không có dấu tiếng Việt).
    // Gặp trường hợp đó thì dừng, không xuất file lỗi chữ
    if ([thuong, dam, nghieng].any((f) => f is! pw.TtfFont)) {
      throw Exception('Không tải được phông chữ tiếng Việt');
    }

    final ky = _m(d['period']);
    final tenKy = '${ky['label'] ?? ''}';
    final soVoi = '${ky['previous_label'] ?? 'kỳ trước'}';
    final lap = '${Fmt.gioPhut(d['generated_at'])} ${Fmt.ngay(d['generated_at'])}';

    final doc = pw.Document(
      title: 'Báo cáo điều hành CityScan - $tenKy',
      author: 'CityScan',
      theme: pw.ThemeData.withFont(base: thuong, bold: dam, italic: nghieng),
    );

    const co = 10.0;
    final chuPhu = pw.TextStyle(fontSize: 9, color: _mauPhu);

    pw.Widget muc(String so, String ten) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(
        '$so. $ten',
        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _mauChinh),
      ),
    );

    pw.Widget ghiChu(String s) =>
        pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text(s, style: chuPhu));

    pw.Widget bang(List<String> dau, List<List<String>> dong, {Map<int, double>? rong}) {
      if (dong.isEmpty) return pw.Text('Không có dữ liệu trong kỳ.', style: chuPhu);
      return pw.TableHelper.fromTextArray(
        headers: dau,
        data: dong,
        border: const pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _mauVien, width: 0.5),
          bottom: pw.BorderSide(color: _mauVien, width: 0.5),
        ),
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _mauChinh),
        headerDecoration: const pw.BoxDecoration(color: _mauNen),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        cellAlignment: pw.Alignment.centerRight,
        cellAlignments: {0: pw.Alignment.centerLeft},
        headerAlignments: {0: pw.Alignment.centerLeft},
        columnWidths: rong?.map((k, v) => MapEntry(k, pw.FlexColumnWidth(v))),
      );
    }

    pw.Widget dongCo(String muc, String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 6,
            height: 6,
            margin: const pw.EdgeInsets.only(top: 4, right: 6),
            decoration: pw.BoxDecoration(
              shape: pw.BoxShape.circle,
              color: switch (muc) {
                'critical' => _mauDo,
                'warning' => _mauCam,
                'good' => const PdfColor.fromInt(0xFF2E7D32),
                _ => _mauPhu,
              },
            ),
          ),
          pw.Expanded(child: pw.Text(text, style: const pw.TextStyle(fontSize: co))),
        ],
      ),
    );

    // ---------- Số liệu ----------
    final c = _m(d['compare']);
    final nay = _m(c['current']);
    final truoc = _m(c['previous']);
    final o = _m(d['operations']);
    final p = _m(o['pipeline']);
    final q = _m(o['overdue']);
    final han = _m(o['sla_hours']);
    final v = _m(o['verification']);
    final md = _m(d['moderation']);
    final ai = _m(d['ai']);
    final tu = _m(ai['auto_approval']);
    final ton = _m(d['open_reports']);
    final viec = viecCanXuLy(d);
    final nhanXet = _ds(d['highlights']).where((h) => h['action'] != true).toList();

    // (tên, khóa, kiểu: 0 số · 1 tỉ lệ · 2 giờ)
    const chiSo = [
      ('Báo cáo nhận', 'reports', 0),
      ('Báo cáo đã xử lý', 'reports_resolved', 0),
      ('Sự cố mới', 'incidents', 0),
      ('Sự cố Nguy hiểm mới', 'danger', 0),
      ('Sự cố đã khắc phục', 'incidents_resolved', 0),
      ('Xử lý đúng hạn', 'on_time_rate', 1),
      ('Thời gian xử lý trung bình', 'avg_resolve_hours', 2),
      ('Tỉ lệ báo cáo được duyệt', 'approval_rate', 1),
      ('Thời gian kiểm duyệt (trung vị)', 'median_review_hours', 2),
      ('AI nhận diện đúng loại', 'ai_accuracy', 1),
      ('AI tự động duyệt', 'auto_rate', 1),
      ('Hoàn tất gửi báo cáo', 'submission_rate', 1),
      ('Người dân tham gia', 'active_reporters', 0),
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Text('Báo cáo điều hành CityScan · $tenKy', style: chuPhu),
              ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Số liệu lấy lúc $lap (giờ Việt Nam)', style: chuPhu),
            pw.Text('Trang ${ctx.pageNumber}/${ctx.pagesCount}', style: chuPhu),
          ],
        ),
        build: (ctx) => [
          // ----- Tiêu đề -----
          pw.Text(
            'BÁO CÁO ĐIỀU HÀNH',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _mauChinh),
          ),
          pw.Text(
            'Hệ thống phản ánh sự cố đô thị CityScan',
            style: const pw.TextStyle(fontSize: 11, color: _mauPhu),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: const pw.BoxDecoration(color: _mauNen),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Kỳ báo cáo: $tenKy', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text('So sánh với: $soVoi', style: const pw.TextStyle(fontSize: co)),
                pw.Text('Lập lúc: $lap', style: const pw.TextStyle(fontSize: co)),
              ],
            ),
          ),

          // ----- 1. Tóm tắt -----
          muc('1', 'Chỉ số chính'),
          bang(
            ['Chỉ số', 'Kỳ này', 'Kỳ trước', 'Thay đổi'],
            [
              for (final (ten, khoa, kieu) in chiSo)
                [ten, _giaTri(nay[khoa], kieu), _giaTri(truoc[khoa], kieu), _doi(nay[khoa], truoc[khoa], kieu)],
            ],
            rong: {0: 3, 1: 1.3, 2: 1.3, 3: 1.4},
          ),
          ghiChu(
            'Báo cáo: mỗi lần người dân gửi. Sự cố: các báo cáo cùng chỗ, cùng loại được gộp làm một. '
            'Tỉ lệ thay đổi theo điểm phần trăm.',
          ),

          // ----- 2. Cần xử lý ngay -----
          muc('2', 'Việc cần xử lý ngay (tại lúc lập báo cáo)'),
          if (viec.isEmpty)
            dongCo('good', 'Không có việc gấp, mọi sự cố đều trong hạn.')
          else
            for (final (lv, text, _) in viec) dongCo(lv, text),
          dongCo(
            'info',
            'Đang tồn ${_so(ton['total'])} báo cáo chưa xử lý: ${_so(ton['pending_review'])} chờ duyệt, '
            '${_so(ton['waiting'])} đã duyệt và chờ xử lý.',
          ),

          // ----- 3. Nhận xét -----
          if (nhanXet.isNotEmpty) ...[
            muc('3', 'Nhận xét chính'),
            for (final h in nhanXet) dongCo('${h['type']}', '${h['text']}'),
          ],

          // ----- 4. Xử lý -----
          muc('4', 'Tình hình xử lý sự cố'),
          bang(
            ['Chờ duyệt', 'Chờ nhận việc', 'Đang xử lý', 'Chờ nghiệm thu', 'Đã xử lý trong kỳ'],
            [
              [
                _so(p['pending_review']),
                _so(p['unassigned']),
                _so(p['in_progress']),
                _so(p['pending_verification']),
                _so(p['resolved_in_period']),
              ],
            ],
          ),
          pw.SizedBox(height: 6),
          bang(
            ['Chỉ số', 'Giá trị'],
            [
              ['Thời gian từ duyệt đến có người nhận (trung vị)', Fmt.thoiGian(o['median_claim_hours'])],
              ['Thời gian sửa: nhận đến nghiệm thu đạt (trung vị)', Fmt.thoiGian(o['median_work_hours'])],
              ['Tổng thời gian: duyệt đến đóng (trung vị)', Fmt.thoiGian(o['median_total_hours'])],
              ['Xử lý đúng hạn', '${Fmt.phanTram(o['on_time_rate'])} (trên ${_so(o['on_time_samples'])} việc)'],
              ['Nghiệm thu đạt', '${Fmt.phanTram(v['pass_rate'])} (${_so(v['passed'])} đạt, ${_so(v['failed'])} chưa đạt)'],
              ['Đạt ngay lần đầu', Fmt.phanTram(v['first_pass_rate'])],
              [
                'Đang quá hạn',
                '${_so(q['total'])} sự cố (${_so(q['unassigned'])} chưa ai nhận, ${_so(q['in_progress'])} đang làm)',
              ],
            ],
            rong: {0: 3, 1: 2},
          ),
          ghiChu(
            'Hạn xử lý tính từ lúc duyệt: Nguy hiểm ${_so(han['danger'])} giờ, Cao ${_so(han['high'])} giờ, '
            'Trung bình ${_so(han['medium'])} giờ, Thấp ${_so(han['low'])} giờ.',
          ),

          // ----- 5. Theo loại -----
          muc('5', 'Báo cáo theo loại sự cố'),
          bang(
            ['Loại sự cố', 'Báo cáo nhận', 'Đã xử lý', 'Tỉ lệ xử lý'],
            [
              for (final x in _ds(d['by_category']))
                [
                  kCategoryNames['${x['code']}'] ?? '${x['code']}',
                  _so(x['received']),
                  _so(x['resolved']),
                  Fmt.so(x['received']) == 0
                      ? '—'
                      : Fmt.phanTram(Fmt.so(x['resolved']) / Fmt.so(x['received'])),
                ],
            ],
            rong: {0: 3, 1: 1.3, 2: 1.3, 3: 1.3},
          ),

          // ----- 6. Theo khu vực -----
          muc('6', 'Báo cáo theo khu vực'),
          bang(
            ['Khu vực', 'Báo cáo nhận', 'Đã xử lý', 'Đang mở'],
            [
              for (final x in _ds(d['areas']).take(12))
                ['${x['area']}', _so(x['received']), _so(x['resolved']), _so(x['open'])],
            ],
            rong: {0: 3, 1: 1.3, 2: 1.3, 3: 1.3},
          ),

          // ----- 7. Sự cố được báo nhiều -----
          muc('7', 'Sự cố được báo nhiều nhất'),
          bang(
            ['Địa điểm', 'Loại', 'Mức độ', 'Số báo cáo', 'Trạng thái'],
            [
              for (final x in _ds(d['top_incidents']))
                [
                  '${x['address_text'] ?? ''}'.isEmpty ? '(chưa có địa chỉ)' : '${x['address_text']}',
                  kCategoryNames['${x['category_code']}'] ?? '${x['category_code']}',
                  kSeverityNames['${x['severity'] ?? x['ai_severity']}'] ?? '—',
                  _so(x['report_count']),
                  kIncidentStatusNames['${x['status']}'] ?? '${x['status']}',
                ],
            ],
            rong: {0: 3.4, 1: 1.2, 2: 1.2, 3: 1, 4: 1.4},
          ),

          // ----- 8. Nhân viên -----
          muc('8', 'Nhân viên hiện trường'),
          bang(
            ['Nhân viên', 'Xong trong kỳ', 'Đang làm', 'Quá hạn', 'Đạt lần đầu', 'TG sửa TB'],
            [
              for (final x in _ds(o['officers']))
                [
                  '${x['name']}',
                  _so(x['completed']),
                  _so(x['in_progress']),
                  _so(x['overdue']),
                  Fmt.phanTram(x['first_pass_rate']),
                  Fmt.thoiGian(x['avg_hours']),
                ],
            ],
            rong: {0: 2.6, 1: 1, 2: 1, 3: 1, 4: 1.1, 5: 1.1},
          ),

          // ----- 9. Kiểm duyệt -----
          muc('9', 'Kiểm duyệt và vi phạm'),
          bang(
            ['Chỉ số', 'Giá trị'],
            [
              ['Vi phạm ghi trong kỳ', '${_so(md['violations'])} (${_so(md['revoked'])} bị thu hồi)'],
              for (final e in _tenViPham.entries)
                if (Fmt.so(_m(md['violations_by_reason'])[e.key]) > 0)
                  ['  · ${e.value}', _so(_m(md['violations_by_reason'])[e.key])],
              ['Tài khoản đang bị khóa quyền gửi báo cáo', '${_so(md['locked_accounts'])} (${_so(md['newly_locked'])} khóa trong kỳ)'],
              ['Sắp bị khóa (còn 1 vi phạm)', _so(md['near_lock'])],
              ['Từ chối không tính vi phạm', _so(md['rejected_not_counted'])],
            ],
            rong: {0: 3, 1: 2},
          ),
          pw.SizedBox(height: 6),
          bang(
            ['Kiểm duyệt viên', 'Duyệt', 'Từ chối', 'Tỉ lệ từ chối', 'Ghi vi phạm', 'Bị thu hồi', 'Ghi chú'],
            [
              for (final x in _ds(md['moderators']))
                [
                  '${x['name']}',
                  _so(x['approved']),
                  _so(x['rejected']),
                  Fmt.phanTram(x['reject_rate']),
                  _so(x['violations']),
                  _so(x['overturned']),
                  (x['flags'] is List && (x['flags'] as List).isNotEmpty)
                      ? (x['flags'] as List).join('; ')
                      : '',
                ],
            ],
            rong: {0: 2, 1: 0.8, 2: 0.8, 3: 1, 4: 0.9, 5: 0.9, 6: 2.6},
          ),

          // ----- 10. AI -----
          muc('10', 'Hiệu quả AI'),
          bang(
            ['Chỉ số', 'Giá trị'],
            [
              ['AI nhận diện đúng loại (so với kiểm duyệt viên)', '${Fmt.phanTram(_m(ai['category'])['accuracy'])} (trên ${_so(_m(ai['category'])['samples'])} báo cáo)'],
              ['AI đánh giá đúng mức độ', Fmt.phanTram(_m(ai['severity'])['exact_rate'])],
              ['AI đánh giá nhẹ hơn thực tế', Fmt.phanTram(_m(ai['severity'])['under_rate'])],
              ['Báo cáo AI tự duyệt', '${Fmt.phanTram(tu['auto_rate'])} (${_so(tu['auto'])}/${_so(tu['decided'])})'],
              ['AI tự duyệt bị kiểm duyệt viên lật lại', _so(tu['overturned'])],
            ],
            rong: {0: 3, 1: 2},
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Báo cáo được tạo tự động từ Dashboard điều hành CityScan. Cách tính từng chỉ số xem ở nút (i) '
            'trên Dashboard.',
            style: pw.TextStyle(fontSize: 9, color: _mauPhu, fontStyle: pw.FontStyle.italic),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
