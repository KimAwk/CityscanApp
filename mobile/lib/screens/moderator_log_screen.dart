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
  bool _chiAiKhac = false; // lọc: chỉ các lần AI không đồng ý

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    setState(() => _loi = null);
    final kq = await ApiService.getModeratorLog(widget.id, from: widget.from, to: widget.to);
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
            Text(nhan, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.chu2)),
          ],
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
                            'AI không đồng ý: AI nhận đúng loại người dân chọn',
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
                  Text('Nhật ký kiểm duyệt ${widget.tenKy}',
                      style: const TextStyle(color: AppColors.chu2, fontSize: 13)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _so('Từ chối', Fmt.so(tom['rejected'])),
                      _so('Ghi vi phạm', Fmt.so(tom['violations'])),
                      _so('Bị thu hồi', Fmt.so(tom['revoked']),
                          mau: Fmt.so(tom['revoked']) > 0 ? AppColors.cam : null),
                      _so('AI không\nđồng ý', Fmt.so(tom['ai_disagree']),
                          mau: Fmt.so(tom['ai_disagree']) > 0 ? AppColors.nguy : null),
                    ],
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
                  Row(
                    children: [
                      Text('Các lần từ chối / ghi vi phạm (${ds.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const Spacer(),
                      FilterChip(
                        label: const Text('AI không đồng ý'),
                        selected: _chiAiKhac,
                        onSelected: (b) => setState(() => _chiAiKhac = b),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (ds.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Không có mục nào trong kỳ này',
                          textAlign: TextAlign.center, style: TextStyle(color: AppColors.chu2)),
                    ),
                  ...ds.map(_the),
                ],
              ),
            ),
    );
  }
}
