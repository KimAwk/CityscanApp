import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'thong_bao_app.dart';

// [PHIÊN 25] KHUNG "YÊU CẦU KIỂM TRA LẠI" trên màn bị khóa quyền gửi báo cáo
// - Mỗi lần bị khóa được gửi tối đa 2 yêu cầu: lần 1 do kiểm duyệt viên khác xem, lần 2 do Ban quản lý xem
// - Đang chờ thì hiện trạng thái; hết lượt thì hiện kết luận lần cuối
class TheKiemTraLai extends StatefulWidget {
  final VoidCallback? khiDuocMoKhoa; // kết quả trả về đã mở khóa -> màn cha tải lại
  final VoidCallback? khiTaiLai; // [PHIÊN 27] bấm "Tải lại" -> màn cha kiểm tra lại tình trạng khóa
  const TheKiemTraLai({super.key, this.khiDuocMoKhoa, this.khiTaiLai});

  @override
  State<TheKiemTraLai> createState() => _TheKiemTraLaiState();
}

class _TheKiemTraLaiState extends State<TheKiemTraLai> {
  Map<String, dynamic>? _tt; // tình trạng từ máy chủ
  bool _dangTai = true;
  bool _dangGui = false;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    setState(() => _dangTai = true);
    final tt = await ApiService.getMyAppeal();
    if (!mounted) return;
    setState(() {
      _tt = tt;
      _dangTai = false;
    });
    if (tt != null && tt['locked'] == false) widget.khiDuocMoKhoa?.call();
  }

  Future<void> _guiYeuCau() async {
    final o = TextEditingController();
    final noiDung = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yêu cầu kiểm tra lại'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ghi rõ vì sao bạn thấy các vi phạm chưa đúng, ví dụ ảnh chụp thật tại hiện trường, '
              'vị trí đúng, hoặc đã chọn đúng loại sự cố.',
              style: TextStyle(color: AppColors.chu2, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: o,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              decoration: const InputDecoration(hintText: 'Lý do bạn muốn được xem lại'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, o.text.trim()),
            child: const Text('Gửi yêu cầu'),
          ),
        ],
      ),
    );
    o.dispose();
    if (noiDung == null || !mounted) return;
    if (noiDung.length < 10) {
      hienThongBaoNhanh(context, 'Hãy ghi lý do rõ hơn (ít nhất 10 ký tự)', loai: LoaiThongBao.canhBao);
      return;
    }
    setState(() => _dangGui = true);
    final kq = await ApiService.createAppeal(noiDung);
    if (!mounted) return;
    setState(() => _dangGui = false);
    hienThongBaoNhanh(
      context,
      '${kq['message']}',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
    );
    _tai();
  }

  String _ai(dynamic level) => level == 'manager' ? 'Ban quản lý' : 'Một kiểm duyệt viên khác';

  // [PHIÊN 27] Thẻ thông tin + 1 nút duy nhất bên dưới (bỏ nút xanh trong thẻ cho đỡ trùng)
  Widget _voiNut(Widget the, {required String nhan, required IconData icon, VoidCallback? khiBam}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          the,
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: khiBam, icon: Icon(icon), label: Text(nhan)),
        ],
      );

  void _taiLai() {
    _tai();
    widget.khiTaiLai?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_dangTai) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
      );
    }
    final tt = _tt;
    if (tt == null) {
      return _voiNut(
        const KhungThongBao(
          loai: LoaiThongBao.thongTin,
          coIcon: false,
          tieuDe: 'Xem lại vi phạm',
          noiDung: 'Chưa tải được thông tin yêu cầu kiểm tra lại. Kiểm tra mạng rồi thử lại.',
        ),
        nhan: 'Thử lại',
        icon: Icons.refresh_rounded,
        khiBam: _taiLai,
      );
    }

    final max = (tt['max'] as num?)?.toInt() ?? 2;
    final daDung = (tt['used'] as num?)?.toInt() ?? 0;
    final dangCho = tt['pending'] as Map?;
    // [DF_10] Kết quả của MỌI lần đã gửi, mỗi lần 1 dòng (trước đây chỉ hiện lần gần nhất)
    final daXet = (tt['results'] as List?) ?? [if (tt['last'] != null) tt['last']];
    final ketLuanTruoc = [
      for (final k in daXet.whereType<Map>())
        'Lần ${k['attempt']}: ${k['status'] == 'accepted' ? 'đã thu hồi một số vi phạm' : 'giữ nguyên vi phạm'}'
            '${(k['decision_note'] ?? '').toString().isEmpty ? '' : '. Kết luận: ${k['decision_note']}'}',
    ].join('\n');

    if (dangCho != null) {
      return _voiNut(
        KhungThongBao(
          loai: LoaiThongBao.canhBao,
          coIcon: false,
          tieuDe: 'Đang chờ xem lại (lần ${dangCho['attempt']}/$max)',
          noiDung: '${_ai(dangCho['level'])} sẽ xem lại các vi phạm của bạn. '
              'Bạn sẽ nhận thông báo khi có kết quả.'
              '${ketLuanTruoc.isEmpty ? '' : '\n$ketLuanTruoc'}',
        ),
        nhan: 'Tải lại',
        icon: Icons.refresh_rounded,
        khiBam: _taiLai,
      );
    }

    if (tt['can_appeal'] == true) {
      final conLai = max - daDung;
      return _voiNut(
        KhungThongBao(
          loai: LoaiThongBao.thongTin,
          coIcon: false,
          tieuDe: 'Xem lại vi phạm',
          noiDung: 'Bạn còn $conLai/$max lần gửi yêu cầu kiểm tra lại. '
              'Vi phạm nào ghi sai sẽ được thu hồi và bạn được mở khóa nếu đủ điều kiện.'
              '${ketLuanTruoc.isEmpty ? '' : '\n$ketLuanTruoc'}',
        ),
        nhan: _dangGui ? 'Đang gửi...' : 'Yêu cầu kiểm tra lại',
        icon: Icons.rate_review_outlined,
        khiBam: _dangGui ? null : _guiYeuCau,
      );
    }

    return _voiNut(
      KhungThongBao(
        loai: LoaiThongBao.loi,
        coIcon: false,
        tieuDe: 'Đã dùng hết $max lần yêu cầu kiểm tra lại',
        noiDung: '${ketLuanTruoc.isEmpty ? '' : '$ketLuanTruoc\n'}'
            'Lần khóa này cần Ban quản lý mở khóa trực tiếp.',
      ),
      nhan: 'Tải lại',
      icon: Icons.refresh_rounded,
      khiBam: _taiLai,
    );
  }
}
