import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'thong_bao_app.dart';

// [PHIÊN 24] KHUNG NHẮC XÁC MINH EMAIL (màn Gửi báo cáo, màn Tài khoản)
// Chưa bấm link xác minh trong email thì chưa gửi được báo cáo
class TheXacMinhEmail extends StatefulWidget {
  final String email;
  final VoidCallback? khiDaXacMinh; // gọi khi kiểm tra lại thấy đã xác minh
  final EdgeInsets margin;
  const TheXacMinhEmail({
    super.key,
    required this.email,
    this.khiDaXacMinh,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<TheXacMinhEmail> createState() => _TheXacMinhEmailState();
}

class _TheXacMinhEmailState extends State<TheXacMinhEmail> {
  bool _dangGui = false;
  bool _dangKiemTra = false;

  Future<void> _guiLai() async {
    setState(() => _dangGui = true);
    final kq = await ApiService.resendVerification();
    if (!mounted) return;
    setState(() => _dangGui = false);
    hienThongBaoNhanh(
      context,
      '${kq['message']}',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
    );
    if (kq['verified'] == true) widget.khiDaXacMinh?.call();
  }

  Future<void> _kiemTra() async {
    setState(() => _dangKiemTra = true);
    final kq = await ApiService.me();
    if (!mounted) return;
    setState(() => _dangKiemTra = false);
    final daXong = kq['success'] == true && kq['user']?['email_verified'] == true;
    if (daXong) {
      hienThongBaoNhanh(context, 'Email đã được xác minh', loai: LoaiThongBao.thanhCong);
      widget.khiDaXacMinh?.call();
    } else {
      hienThongBaoNhanh(
        context,
        'Chưa thấy xác minh. Mở thư CityScan gửi tới ${widget.email} và bấm vào link trong thư',
        loai: LoaiThongBao.canhBao,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return KhungThongBao(
      loai: LoaiThongBao.canhBao,
      icon: Icons.mark_email_unread_outlined,
      margin: widget.margin,
      tieuDe: 'Xác minh email để gửi báo cáo',
      noiDung: 'Mở thư CityScan gửi tới ${widget.email} và bấm vào link xác minh. '
          'Không thấy thư thì xem mục Spam hoặc bấm "Gửi lại email".',
      hanhDong: [
        TextButton(
          onPressed: _dangGui ? null : _guiLai,
          child: Text(_dangGui ? 'Đang gửi...' : 'Gửi lại email'),
        ),
        TextButton(
          onPressed: _dangKiemTra ? null : _kiemTra,
          child: Text(_dangKiemTra ? 'Đang kiểm tra...' : 'Tôi đã xác minh'),
        ),
      ],
    );
  }
}
