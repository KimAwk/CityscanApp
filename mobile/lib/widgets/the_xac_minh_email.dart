import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'thong_bao_app.dart';

// [PHIÊN 24] NHẮC XÁC MINH EMAIL. Chưa bấm link xác minh trong email thì chưa gửi được báo cáo
// - TheXacMinhEmail: khung nhỏ (màn Tài khoản)
// - TheXacMinhEmail.trang: cả màn (tab Gửi báo cáo), chữ + nút, không biểu tượng
class TheXacMinhEmail extends StatefulWidget {
  final String email;
  final VoidCallback? khiDaXacMinh; // gọi khi kiểm tra lại thấy đã xác minh
  final EdgeInsets margin;
  final bool caTrang;

  const TheXacMinhEmail({
    super.key,
    required this.email,
    this.khiDaXacMinh,
    this.margin = EdgeInsets.zero,
  }) : caTrang = false;

  const TheXacMinhEmail.trang({super.key, required this.email, this.khiDaXacMinh})
      : margin = EdgeInsets.zero,
        caTrang = true;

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

  Widget _vongNho(Color mau) => SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: mau),
      );

  // Cả màn: tiêu đề, email nằm trong ô riêng, hướng dẫn 1 câu, nút chính + nút phụ
  Widget _caTrang() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
      children: [
        // Vạch vàng ngắn như vạch kẻ đường, cùng kiểu với các màn khác của app
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 36,
            height: 5,
            decoration: BoxDecoration(
              color: AppColors.vang,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Xác minh email để gửi báo cáo',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.25),
        ),
        const SizedBox(height: 10),
        const Text(
          'Mỗi tài khoản gửi báo cáo cần một email thật, để báo cáo đáng tin và chống tài khoản rác. '
          'CityScan đã gửi link xác minh tới:',
          style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.chu2),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppTheme.boO),
            border: Border.all(color: AppColors.vien),
          ),
          child: Text(
            widget.email,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Mở thư, bấm vào link trong thư rồi quay lại đây. Không thấy thư thì xem mục Spam.',
          style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.chu2),
        ),
        const SizedBox(height: 28),
        ElevatedButton(
          onPressed: _dangKiemTra ? null : _kiemTra,
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: _dangKiemTra ? _vongNho(Colors.white) : const Text('Tôi đã xác minh'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _dangGui ? null : _guiLai,
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: _dangGui ? _vongNho(AppColors.xanh) : const Text('Gửi lại email'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.caTrang) return _caTrang();
    return KhungThongBao(
      loai: LoaiThongBao.canhBao,
      coIcon: false,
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
