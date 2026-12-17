import 'package:flutter/material.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard_widgets.dart' show Fmt;
import '../widgets/thong_bao_app.dart';

// [PHIÊN 25] NHẬT KÝ KIỂM DUYỆT VIÊN (Ban quản lý, mở từ Dashboard > Kiểm tra chéo kiểm duyệt viên)
// Các lần từ chối + ghi vi phạm trong kỳ đang xem: ảnh, loại người dân chọn, loại AI thấy,
// "AI không đồng ý", vi phạm còn hiệu lực hay đã bị thu hồi. Thu hồi vi phạm sai ngay tại đây,
// hoặc gửi cảnh cáo cho kiểm duyệt viên
// [PHIÊN 26] - Chọn khoảng xem ngay tại màn này: kỳ đang xem trên Dashboard · chọn 1 tháng bất kỳ ·
//              3 tháng qua · tất cả (không còn bị giới hạn trong tháng đang xem)
//            - Đổi "AI không đồng ý" thành "Ngược với AI", có nút giải thích riêng
//            - Ô số liệu và bộ lọc không còn bị che chữ trên màn hình hẹp
class ModeratorLogScreen extends StatefulWidget {
  final String id;
  final String ten;
  final String tenKy;
  final String? from;
  final String? to;
  const ModeratorLogScreen({
    super.key,
    required this.id,
    required this.ten,
    required this.tenKy,
    this.from,
    this.to,
  });

  @override
  State<ModeratorLogScreen> createState() => _ModeratorLogScreenState();
}

class _ModeratorLogScreenState extends State<ModeratorLogScreen> {
  Map<String, dynamic>? _d;
  String? _loi;
  bool _chiAiKhac = false; // lọc: chỉ các lần từ chối ngược với AI
  // [PHIÊN 26] ky: kỳ Dashboard · thang: 1 tháng chọn · 3t: 3 tháng qua · all: từ trước đến nay
  String _khoang = 'ky';
  DateTime? _thangChon; // tháng đang chọn (chế độ 'thang'), theo giờ Việt Nam

  static String _hai(int n) => n.toString().padLeft(2, '0');
  static String _tenThang(DateTime t) => 'tháng ${_hai(t.month)}/${t.year}';

  String get _tenKhoang => switch (_khoang) {
    'thang' => _tenThang(_thangChon!),
    '3t' => '3 tháng qua',
    'all' => 'từ trước đến nay',
    _ => widget.tenKy,
  };

  // Mốc đầu tháng theo giờ Việt Nam (UTC+7), đổi ra UTC
  static DateTime _dauThangVN(int nam, int thang) =>
      DateTime.utc(nam, thang, 1).subtract(const Duration(hours: 7));

  (String?, String?) get _tuDen {
    final nay = DateTime.now();
    final t = _thangChon;
    return switch (_khoang) {
      'thang' => (
          _dauThangVN(t!.year, t.month).toIso8601String(),
          _dauThangVN(t.year, t.month + 1).subtract(const Duration(milliseconds: 1)).toIso8601String(),
        ),
      '3t' => (nay.subtract(const Duration(days: 90)).toUtc().toIso8601String(), nay.toUtc().toIso8601String()),
      'all' => (DateTime.utc(2024).toIso8601String(), nay.toUtc().toIso8601String()),
      _ => (widget.from, widget.to),
    };
  }

  // Chọn 1 trong 12 tháng gần nhất
  Future<void> _chonThang() async {
    final nay = DateTime.now();
    final cacThang = [for (var i = 0; i < 12; i++) DateTime(nay.year, nay.month - i)];
    final chon = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Xem nhật ký của tháng', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            for (final t in cacThang)
              ListTile(
                title: Text(_tenThang(t)),
                trailing: _khoang == 'thang' && _thangChon?.year == t.year && _thangChon?.month == t.month
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(ctx, t),
              ),
          ],
        ),
      ),
    );
    if (chon == null || !mounted) return;
    setState(() {
      _khoang = 'thang';
      _thangChon = chon;
      _d = null;
    });
    _tai();
  }

  void _doiKhoang(String k) {
    if (k == _khoang) return;
    setState(() {
      _khoang = k;
      _d = null;
    });
    _tai();
  }

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    setState(() => _loi = null);
    final (tu, den) = _tuDen;
    final kq = await ApiService.getModeratorLog(widget.id, from: tu, to: den);
    if (!mounted) return;
    setState(() {
      if (kq['success'] == true && kq['data'] is Map) {
        _d = Map<String, dynamic>.from(kq['data'] as Map);
      } else {
        _loi = '${kq['message']}';
      }
    });
  }

  Future<String?> _hoiLyDo({required String tieuDe, required String goiY, required String nut}) async {
    final o = TextEditingController();
    final kq = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tieuDe),
        content: TextField(
          controller: o,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: InputDecoration(hintText: goiY),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, o.text.trim()), child: Text(nut)),
        ],
      ),
    );
    o.dispose();
    if (kq == null) return null;
    if (kq.length < 5) {
      if (mounted) hienThongBaoNhanh(context, 'Ghi lý do rõ hơn (ít nhất 5 ký tự)', loai: LoaiThongBao.canhBao);
      return null;
    }
    return kq;
  }

  Future<void> _canhCao() async {
    final lyDo = await _hoiLyDo(
      tieuDe: 'Cảnh cáo ${widget.ten}',
      goiY: 'VD: Từ chối nhiều báo cáo AI nhận đúng loại, ghi vi phạm "ảnh giả" khi ảnh là thật',
      nut: 'Gửi cảnh cáo',
    );
    if (lyDo == null || !mounted) return;
    final kq = await ApiService.warnModerator(widget.id, lyDo);
    if (!mounted) return;
    hienThongBaoNhanh(context, '${kq['message']}',
        loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
    if (kq['success'] == true) _tai();
  }

  Future<void> _thuHoi(Map vp) async {
    final lyDo = await _hoiLyDo(
      tieuDe: 'Thu hồi vi phạm này?',
      goiY: 'VD: Ảnh chụp thật tại hiện trường, AI cũng nhận đúng loại',
      nut: 'Thu hồi',
    );
    if (lyDo == null || !mounted) return;
    final kq = await ApiService.revokeViolation('${vp['id']}', lyDo);
    if (!mounted) return;
    hienThongBaoNhanh(context, '${kq['message']}',
        loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
    if (kq['success'] == true) _tai();
  }

  Widget _so(String nhan, int so, {Color? mau}) => Expanded(
        child: Column(
          children: [
            Text('$so', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: mau)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(nhan, maxLines: 1, style: const TextStyle(fontSize: 12, color: AppColors.chu2)),
            ),
          ],
        ),
      );

  void _giaiThichNguocAI() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Từ chối ngược với AI'),
          content: const Text(
            'Kiểm duyệt viên từ chối báo cáo với lý do ảnh giả, sai loại hoặc spam, '
            'trong khi AI nhận ra trong ảnh đúng loại sự cố người dân đã chọn '
            '(độ tin cậy từ 60%).\n\n'
            'Không có nghĩa kiểm duyệt viên sai, chỉ là trường hợp nên xem lại ảnh. '
            'Nếu đúng là từ chối nhầm, bấm "Thu hồi" ở vi phạm đó.\n\n'
            'Từ 3 lần trong kỳ, kiểm duyệt viên bị gắn cờ trên Dashboard.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
        ),
      );

  Widget _the(Map<String, dynamic> x) {
    final anh = ((x['images'] as List?) ?? []).map((e) => '$e').toList();
    final vp = x['violation'] as Map?;
    final aiKhac = x['ai_disagree'] == true;
    final duyetNhungViPham = x['kind'] == 'approved_with_violation';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: BorderSide(color: aiKhac ? AppColors.nguy : AppColors.vien, width: aiKhac ? 1.4 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (anh.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.boO),
                    child: Image.network(
                      AppConfig.imageUrl(anh.first),
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 84,
                        height: 84,
                        color: AppColors.nen,
                        child: const Icon(Icons.broken_image_outlined, color: AppColors.chu3),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        duyetNhungViPham ? 'Duyệt, sửa loại và ghi vi phạm' : 'Từ chối',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${x['user'] ?? ''} · ${Fmt.gioPhut(x['at'])} ${Fmt.ngay(x['at'])}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Chọn: ${x['category'] ?? '—'} · AI: ${x['ai_category'] ?? 'không thấy'}'
                        '${x['ai_confidence'] == null ? '' : ' (${Fmt.phanTram(x['ai_confidence'])})'}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      if ((x['reject_reason'] ?? '').toString().isNotEmpty)
                        Text('Lý do: ${x['reject_reason']}', style: const TextStyle(fontSize: 13)),
                      if (aiKhac)
                        const Padding(
                          padding: EdgeInsets.only(top: 3),
                          child: Text(
                            'Ngược với AI: AI thấy đúng loại người dân chọn',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.nguy),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (vp != null) ...[
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      vp['revoked'] == true
                          ? 'Vi phạm "${vp['reason']}" đã thu hồi'
                              '${(vp['revoked_by'] ?? '').toString().isEmpty ? '' : ' bởi ${vp['revoked_by']}'}'
                              '${vp['revoked_kind'] == 'unlock' ? ' (khi mở khóa)' : ''}'
                          : 'Vi phạm "${vp['reason']}" đang tính',
                      style: TextStyle(
                        fontSize: 13,
                        color: vp['revoked'] == true ? AppColors.tot : AppColors.chu,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (vp['revoked'] != true)
                    TextButton(onPressed: () => _thuHoi(vp), child: const Text('Thu hồi')),
                ],
              ),
            ] else if (!duyetNhungViPham)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Không tính vi phạm', style: TextStyle(fontSize: 12.5, color: AppColors.chu3)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final tom = (d?['summary'] as Map?) ?? {};
    final canhCao = ((d?['moderator'] as Map?)?['warnings'] as List?) ?? [];
    final tatCa = ((d?['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final ds = _chiAiKhac ? tatCa.where((x) => x['ai_disagree'] == true).toList() : tatCa;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ten),
        actions: [IconButton(onPressed: _tai, icon: const Icon(Icons.refresh_rounded), tooltip: 'Tải lại')],
      ),
      body: d == null
          ? Center(
              child: _loi == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loi!),
                        TextButton(onPressed: _tai, child: const Text('Thử lại')),
                      ],
                    ),
            )
          : RefreshIndicator(
              onRefresh: _tai,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  // [PHIÊN 26] Chọn khoảng xem: cuộn ngang, không bị che chữ
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (ma, ten) in [
                          ('ky', widget.tenKy.isEmpty ? 'Kỳ đang xem' : widget.tenKy),
                          ('3t', '3 tháng qua'),
                          ('all', 'Tất cả'),
                        ]) ...[
                          ChoiceChip(
                            label: Text(ten),
                            selected: _khoang == ma,
                            onSelected: (_) => _doiKhoang(ma),
                          ),
                          const SizedBox(width: 8),
                        ],
                        ChoiceChip(
                          avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                          label: Text(_khoang == 'thang' ? _tenThang(_thangChon!) : 'Chọn tháng'),
                          selected: _khoang == 'thang',
                          onSelected: (_) => _chonThang(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                    decoration: BoxDecoration(
                      color: AppColors.nen,
                      borderRadius: BorderRadius.circular(AppTheme.boThe),
                      border: Border.all(color: AppColors.vien),
                    ),
                    child: Column(
                      children: [
                        Text('Nhật ký kiểm duyệt $_tenKhoang',
                            style: const TextStyle(color: AppColors.chu2, fontSize: 13)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _so('Từ chối', Fmt.so(tom['rejected'])),
                            _so('Ghi vi phạm', Fmt.so(tom['violations'])),
                            _so('Bị thu hồi', Fmt.so(tom['revoked']),
                                mau: Fmt.so(tom['revoked']) > 0 ? AppColors.cam : null),
                            _so('Ngược với AI', Fmt.so(tom['ai_disagree']),
                                mau: Fmt.so(tom['ai_disagree']) > 0 ? AppColors.nguy : null),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: _giaiThichNguocAI,
                          icon: const Icon(Icons.info_outline, size: 16),
                          label: const Text('"Ngược với AI" là gì?', style: TextStyle(fontSize: 12.5)),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.chu2,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _canhCao,
                    icon: const Icon(Icons.report_gmailerrorred_rounded),
                    label: Text(canhCao.isEmpty ? 'Gửi cảnh cáo' : 'Gửi cảnh cáo (đã có ${canhCao.length} lần)'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.nguy),
                  ),
                  if (canhCao.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...canhCao.take(3).map((w) => Text(
                          '• ${Fmt.ngay((w as Map)['at'])}: ${w['reason']}${(w['by'] ?? '').toString().isEmpty ? '' : ' (${w['by']})'}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                        )),
                  ],
                  const SizedBox(height: 14),
                  const Text('Các lần từ chối / ghi vi phạm',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 6),
                  // [PHIÊN 26] Lọc danh sách: 2 nút ngắn, tự xuống dòng nếu màn hẹp
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: Text('Tất cả (${tatCa.length})'),
                        selected: !_chiAiKhac,
                        onSelected: (_) => setState(() => _chiAiKhac = false),
                      ),
                      ChoiceChip(
                        label: Text('Ngược với AI (${tatCa.where((x) => x['ai_disagree'] == true).length})'),
                        selected: _chiAiKhac,
                        onSelected: (_) => setState(() => _chiAiKhac = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (ds.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Không có mục nào trong khoảng này',
                          textAlign: TextAlign.center, style: TextStyle(color: AppColors.chu2)),
                    ),
                  ...ds.map(_the),
                ],
              ),
            ),
    );
  }
}
