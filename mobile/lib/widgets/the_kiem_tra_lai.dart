import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'thong_bao_app.dart';

// [PHIÊN 25] KHUNG "YÊU CẦU KIỂM TRA LẠI" trên màn bị khóa quyền gửi báo cáo
// - Mỗi lần bị khóa được gửi tối đa 2 yêu cầu: lần 1 do kiểm duyệt viên khác xem, lần 2 do Ban quản lý xem
// - Đang chờ thì hiện trạng thái; hết lượt thì hiện kết luận lần cuối
class TheKiemTraLai extends StatefulWidget {
  final VoidCallback? khiDuocMoKhoa; // kết quả trả về đã mở khóa -> màn cha tải lại
  const TheKiemTraLai({super.key, this.khiDuocMoKhoa});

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
      return KhungThongBao(
        loai: LoaiThongBao.thongTin,
        coIcon: false,
        tieuDe: 'Muốn được xem lại?',
        noiDung: 'Chưa tải được thông tin yêu cầu kiểm tra lại. Kiểm tra mạng rồi thử lại.',
        hanhDong: [TextButton(onPressed: _tai, child: const Text('Thử lại'))],
      );
    }

    final max = (tt['max'] as num?)?.toInt() ?? 2;
    final daDung = (tt['used'] as num?)?.toInt() ?? 0;
    final dangCho = tt['pending'] as Map?;
    final lanTruoc = tt['last'] as Map?;
    final ketLuanTruoc = lanTruoc == null
        ? ''
        : 'Lần ${lanTruoc['attempt']}: ${lanTruoc['status'] == 'accepted' ? 'đã thu hồi một số vi phạm' : 'giữ nguyên vi phạm'}'
            '${(lanTruoc['decision_note'] ?? '').toString().isEmpty ? '' : '. Kết luận: ${lanTruoc['decision_note']}'}';

    if (dangCho != null) {
      return KhungThongBao(
        loai: LoaiThongBao.canhBao,
        coIcon: false,
        tieuDe: 'Đang chờ xem lại (lần ${dangCho['attempt']}/$max)',
        noiDung: '${_ai(dangCho['level'])} sẽ xem lại các vi phạm của bạn. '
            'Bạn sẽ nhận thông báo khi có kết quả.',
        hanhDong: [TextButton(onPressed: _tai, child: const Text('Tải lại'))],
      );
    }

    if (tt['can_appeal'] == true) {
      final conLai = max - daDung;
      return KhungThongBao(
        loai: LoaiThongBao.thongTin,
        coIcon: false,
        tieuDe: 'Thấy bị khóa chưa đúng?',
        noiDung: 'Bạn được gửi tối đa $max yêu cầu kiểm tra lại cho lần khóa này (còn $conLai lần). '
            'Lần 1 do một kiểm duyệt viên khác xem, lần 2 do Ban quản lý xem. '
            'Vi phạm nào ghi sai sẽ được thu hồi, đủ điều kiện thì tự mở khóa.'
            '${ketLuanTruoc.isEmpty ? '' : '\n$ketLuanTruoc'}',
        hanhDong: [
          ElevatedButton(
            onPressed: _dangGui ? null : _guiYeuCau,
            child: Text(_dangGui ? 'Đang gửi...' : 'Yêu cầu kiểm tra lại'),
          ),
        ],
      );
    }

    return KhungThongBao(
      loai: LoaiThongBao.loi,
      coIcon: false,
      tieuDe: 'Đã dùng hết $max lần yêu cầu kiểm tra lại',
      noiDung: '${ketLuanTruoc.isEmpty ? '' : '$ketLuanTruoc\n'}'
          'Lần khóa này cần Ban quản lý mở khóa trực tiếp.',
    );
  }
}
