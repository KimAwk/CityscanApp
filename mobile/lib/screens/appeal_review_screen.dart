import 'package:flutter/material.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard_widgets.dart' show Fmt;
import '../widgets/thong_bao_app.dart';

// [PHIÊN 25] XÉT YÊU CẦU KIỂM TRA LẠI (Kiểm duyệt viên / Ban quản lý)
// Người dân bị khóa quyền gửi báo cáo gửi yêu cầu kèm lời giải thích. Người xét xem từng vi phạm
// (ảnh, loại đã chọn, loại AI thấy, ai ghi, lý do), tick vi phạm nào GHI SAI để thu hồi, ghi kết luận.
// Kiểm duyệt viên đã ghi các vi phạm đó không thấy yêu cầu này (backend lọc sẵn)
class AppealReviewScreen extends StatefulWidget {
  final Map<String, dynamic> appeal;
  const AppealReviewScreen({super.key, required this.appeal});

  @override
  State<AppealReviewScreen> createState() => _AppealReviewScreenState();
}

class _AppealReviewScreenState extends State<AppealReviewScreen> {
  final Set<String> _thuHoi = {};
  final _ketLuan = TextEditingController();
  bool _dangGui = false;

  Map<String, dynamic> get _yc => widget.appeal;
  List<Map<String, dynamic>> get _viPham =>
      ((_yc['violations'] as List?) ?? []).map((v) => Map<String, dynamic>.from(v as Map)).toList();

  @override
  void dispose() {
    _ketLuan.dispose();
    super.dispose();
  }

  Future<void> _gui() async {
    final note = _ketLuan.text.trim();
    if (note.length < 5) {
      hienThongBaoNhanh(context, 'Ghi kết luận cho người dân (ít nhất 5 ký tự)', loai: LoaiThongBao.canhBao);
      return;
    }
    final giuNguyen = _thuHoi.isEmpty;
    final dongY = await hienHopThoai<bool>(
      context,
      loai: giuNguyen ? LoaiThongBao.canhBao : LoaiThongBao.thanhCong,
      tieuDe: giuNguyen ? 'Giữ nguyên các vi phạm?' : 'Thu hồi ${_thuHoi.length} vi phạm?',
      noiDung: giuNguyen
          ? 'Người dân vẫn bị khóa quyền gửi báo cáo và nhận kết luận của bạn.'
          : 'Các vi phạm đã chọn bị thu hồi. Nếu số vi phạm còn dưới mức khóa, người dân được mở khóa ngay.',
      nut: [
        const NutHopThoai('Xem lại', false),
        NutHopThoai(giuNguyen ? 'Giữ nguyên' : 'Thu hồi', true, chinh: true),
      ],
    );
    if (dongY != true || !mounted) return;

    setState(() => _dangGui = true);
    final kq = await ApiService.decideAppeal('${_yc['id']}', _thuHoi.toList(), note);
    if (!mounted) return;
    setState(() => _dangGui = false);
    hienThongBaoNhanh(
      context,
      '${kq['message']}',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
    );
    if (kq['success'] == true) Navigator.pop(context, true);
  }

  Widget _dong(String nhan, String giaTri, {Color? mau}) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$nhan: ', style: const TextStyle(color: AppColors.chu2)),
            TextSpan(text: giaTri, style: TextStyle(fontWeight: FontWeight.w600, color: mau)),
          ]),
          style: const TextStyle(fontSize: 13.5, height: 1.35),
        ),
      );

  Widget _theViPham(Map<String, dynamic> v) {
    final id = '${v['id']}';
    final bc = v['report'] as Map?;
    final anh = ((bc?['images'] as List?) ?? []).map((e) => '$e').toList();
    final daThuHoi = v['revoked'] == true;
    final chon = _thuHoi.contains(id);
    final aiKhac = bc != null && bc['ai_category'] != null && bc['ai_category'] != bc['category'];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: BorderSide(color: chon ? AppColors.tot : AppColors.vien, width: chon ? 1.6 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (anh.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.boO),
                    child: Image.network(
                      AppConfig.imageUrl(anh.first),
                      width: 92,
                      height: 92,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 92,
                        height: 92,
                        color: AppColors.nen,
                        child: const Icon(Icons.broken_image_outlined, color: AppColors.chu3),
                      ),
                    ),
                  ),
                if (anh.isNotEmpty) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${v['reason']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ((v['note'] ?? '').toString().isNotEmpty) _dong('Ghi chú', '${v['note']}'),
                      if (bc != null) _dong('Người dân chọn', '${bc['category']}'),
                      if (bc != null)
                        _dong(
                          'AI nhận ra',
                          bc['ai_category'] == null
                              ? 'không thấy sự cố'
                              : '${bc['ai_category']}'
                                  '${bc['ai_confidence'] == null ? '' : ' (${Fmt.phanTram(bc['ai_confidence'])})'}',
                          mau: aiKhac ? AppColors.cam : null,
                        ),
                      _dong('Ghi bởi', '${v['moderator'] ?? ''} · ${Fmt.ngay(v['created_at'])}'),
                    ],
                  ),
                ),
              ],
            ),
            if (bc != null && (bc['description'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Mô tả: ${bc['description']}',
                    style: const TextStyle(fontSize: 13, color: AppColors.chu2, height: 1.4)),
              ),
            const SizedBox(height: 6),
            if (daThuHoi)
              const Text('Đã được thu hồi trước đó', style: TextStyle(color: AppColors.tot, fontSize: 13))
            else
              CheckboxListTile(
                value: chon,
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Vi phạm này ghi sai, thu hồi'),
                onChanged: _dangGui
                    ? null
                    : (b) => setState(() => b == true ? _thuHoi.add(id) : _thuHoi.remove(id)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = _yc['user'] as Map?;
    final dsViPham = _viPham;
    return Scaffold(
      appBar: AppBar(title: Text('Kiểm tra lại · lần ${_yc['attempt']}/2')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(
            '${u?['name'] ?? 'Người dân'}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
          Text(
            '@${u?['username'] ?? ''} · gửi lúc ${Fmt.gioPhut(_yc['created_at'])} ${Fmt.ngay(_yc['created_at'])}',
            style: const TextStyle(color: AppColors.chu2, fontSize: 13),
          ),
          const SizedBox(height: 14),
          KhungThongBao(
            loai: LoaiThongBao.thongTin,
            coIcon: false,
            tieuDe: 'Người dân giải thích',
            noiDung: '${_yc['message'] ?? ''}',
          ),
          const SizedBox(height: 16),
          Text(
            'Các vi phạm dẫn tới khóa (${dsViPham.length})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tick vi phạm nào ghi sai để thu hồi. Không tick vi phạm nào là giữ nguyên.',
            style: TextStyle(color: AppColors.chu2, fontSize: 13),
          ),
          const SizedBox(height: 10),
          ...dsViPham.map(_theViPham),
          const SizedBox(height: 6),
          TextField(
            controller: _ketLuan,
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Kết luận gửi người dân',
              hintText: 'VD: Ảnh chụp thật tại hiện trường, vi phạm "ảnh giả" ghi nhầm',
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _dangGui ? null : _gui,
            style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: _dangGui
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(_thuHoi.isEmpty ? 'Giữ nguyên vi phạm' : 'Thu hồi ${_thuHoi.length} vi phạm'),
          ),
        ],
      ),
    );
  }
}
