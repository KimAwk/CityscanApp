import 'package:flutter/material.dart';

import '../theme/app_motion.dart';
import '../theme/app_theme.dart';

// [PHIÊN 16] THÔNG BÁO / CẢNH BÁO DÙNG CHUNG
// Ba kiểu, cùng một bộ màu và khung viền:
//   - hienHopThoai: hộp thoại giữa màn hình, đầu hộp như biển báo (ô màu + vạch kẻ đường)
//   - hienThongBaoNhanh: thanh nổi ở đáy màn hình, nền nhựa đường, viền theo màu loại thông báo
//   - KhungThongBao: khung nằm ngay trong trang (cảnh báo khi điền, lỗi khi gửi)

enum LoaiThongBao { thanhCong, canhBao, loi, thongTin, ai }

extension MauLoaiThongBao on LoaiThongBao {
  Color get mau => switch (this) {
    LoaiThongBao.thanhCong => AppColors.tot,
    LoaiThongBao.canhBao => AppColors.cam,
    LoaiThongBao.loi => AppColors.nguy,
    LoaiThongBao.thongTin => AppColors.xanh,
    LoaiThongBao.ai => AppColors.ngoc,
  };

  Color get nen => switch (this) {
    LoaiThongBao.thanhCong => AppColors.totNhat,
    LoaiThongBao.canhBao => AppColors.camNhat,
    LoaiThongBao.loi => AppColors.nguyNhat,
    LoaiThongBao.thongTin => AppColors.xanhNhat,
    LoaiThongBao.ai => AppColors.ngocNhat,
  };

  // Chữ đậm hơn màu gốc để đọc rõ trên nền nhạt
  Color get chu => switch (this) {
    LoaiThongBao.thanhCong => const Color(0xFF13693F),
    LoaiThongBao.canhBao => const Color(0xFF8A4A06),
    LoaiThongBao.loi => const Color(0xFFA32626),
    LoaiThongBao.thongTin => AppColors.xanhDam,
    LoaiThongBao.ai => const Color(0xFF0A5F57),
  };

  IconData get icon => switch (this) {
    LoaiThongBao.thanhCong => Icons.check_rounded,
    LoaiThongBao.canhBao => Icons.priority_high_rounded,
    LoaiThongBao.loi => Icons.close_rounded,
    LoaiThongBao.thongTin => Icons.info_outline_rounded,
    LoaiThongBao.ai => Icons.auto_awesome_rounded,
  };
}

// ===================== HỘP THOẠI =====================

class NutHopThoai<T> {
  final String chu;
  final T giaTri;
  final IconData? icon;
  final bool chinh; // nút chính: nền đặc; nút phụ: chữ / viền
  const NutHopThoai(this.chu, this.giaTri, {this.icon, this.chinh = false});
}

// Hộp thoại có đầu hộp kiểu biển báo. Trả về giaTri của nút được bấm (null nếu bấm ra ngoài)
Future<T?> hienHopThoai<T>(
  BuildContext context, {
  required LoaiThongBao loai,
  required String tieuDe,
  String? noiDung,
  List<String> chiTiet = const [], // gạch đầu dòng trong hộp nền xám
  String? tieuDeChiTiet,
  Widget? phanThem, // khung phụ bên dưới (vd: cảnh báo vi phạm)
  required List<NutHopThoai<T>> nut,
  bool bamNgoaiDeDong = true,
  IconData? icon,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: bamNgoaiDeDong,
    barrierLabel: 'Đóng',
    barrierColor: AppColors.nhua.withValues(alpha: 0.55),
    transitionDuration: giamChuyenDong(context) ? Duration.zero : const Duration(milliseconds: 380),
    pageBuilder: (ctx, _, _) => _HopThoai<T>(
      loai: loai,
      tieuDe: tieuDe,
      noiDung: noiDung,
      chiTiet: chiTiet,
      tieuDeChiTiet: tieuDeChiTiet,
      phanThem: phanThem,
      nut: nut,
      icon: icon,
    ),
    transitionBuilder: (ctx, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Nhip.nay, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween(begin: 0.88, end: 1.0).animate(t), child: child),
      );
    },
  );
}

class _HopThoai<T> extends StatelessWidget {
  final LoaiThongBao loai;
  final String tieuDe;
  final String? noiDung;
  final List<String> chiTiet;
  final String? tieuDeChiTiet;
  final Widget? phanThem;
  final List<NutHopThoai<T>> nut;
  final IconData? icon;

  const _HopThoai({
    required this.loai,
    required this.tieuDe,
    this.noiDung,
    required this.chiTiet,
    this.tieuDeChiTiet,
    this.phanThem,
    required this.nut,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final mau = loai.mau;
    final chinh = nut.where((n) => n.chinh).toList();
    final phu = nut.where((n) => !n.chinh).toList();

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.boBang),
                side: BorderSide(color: mau.withValues(alpha: 0.55), width: 2),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Đầu hộp: nền nhạt theo loại, ô biểu tượng bật lên, vạch kẻ đường cùng màu
                    Container(
                      color: loai.nen,
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          XuatHien(
                            treo: const Duration(milliseconds: 120),
                            thuNho: 0.4,
                            doTruot: 0,
                            thoiGian: const Duration(milliseconds: 460),
                            child: Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: mau,
                                borderRadius: BorderRadius.circular(17),
                                boxShadow: [
                                  BoxShadow(
                                    color: mau.withValues(alpha: 0.35),
                                    blurRadius: 14,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Icon(icon ?? loai.icon, color: Colors.white, size: 30),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tieuDe,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              height: 1.25,
                              color: loai.chu,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 4,
                            child: VachKeDuong(
                              day: 4,
                              dai: 18,
                              cach: 11,
                              mau: mau.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (noiDung != null)
                            Text(
                              noiDung!,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.5,
                                color: AppColors.chu,
                              ),
                            ),
                          if (chiTiet.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                              decoration: BoxDecoration(
                                color: AppColors.nen,
                                borderRadius: BorderRadius.circular(AppTheme.boO),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (tieuDeChiTiet != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        tieuDeChiTiet!,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ...chiTiet.asMap().entries.map(
                                    (e) => XuatHien(
                                      treo: Duration(milliseconds: 200 + 60 * e.key),
                                      doTruot: 8,
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              margin: const EdgeInsets.only(top: 7, right: 10),
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: mau,
                                                borderRadius: BorderRadius.circular(2),
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                e.value,
                                                style: const TextStyle(fontSize: 14, height: 1.45),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (phanThem != null) ...[const SizedBox(height: 12), phanThem!],
                          const SizedBox(height: 20),
                          // Nút chính rộng hết, nút phụ xếp dưới
                          ...chinh.map(
                            (n) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: NhanNhun(
                                child: ElevatedButton.icon(
                                  onPressed: () => Navigator.pop(context, n.giaTri),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        loai == LoaiThongBao.thanhCong ||
                                            loai == LoaiThongBao.thongTin
                                        ? AppColors.nhua
                                        : mau,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(52),
                                  ),
                                  icon: Icon(n.icon ?? Icons.arrow_forward_rounded, size: 20),
                                  label: Text(n.chu),
                                ),
                              ),
                            ),
                          ),
                          if (phu.isNotEmpty)
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 4,
                              children: phu
                                  .map(
                                    (n) => n.icon == null
                                        ? TextButton(
                                            onPressed: () => Navigator.pop(context, n.giaTri),
                                            style: TextButton.styleFrom(
                                              foregroundColor: AppColors.chu2,
                                            ),
                                            child: Text(n.chu),
                                          )
                                        : TextButton.icon(
                                            onPressed: () => Navigator.pop(context, n.giaTri),
                                            style: TextButton.styleFrom(
                                              foregroundColor: AppColors.chu2,
                                            ),
                                            icon: Icon(n.icon, size: 18),
                                            label: Text(n.chu),
                                          ),
                                  )
                                  .toList(),
                            ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Hộp báo thành công có dấu tích tự vẽ (vd: gửi báo cáo xong)
Future<void> hienThanhCong(
  BuildContext context, {
  required String tieuDe,
  required String noiDung,
  String nut = 'Xem lịch sử',
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng',
    barrierColor: AppColors.nhua.withValues(alpha: 0.55),
    transitionDuration: giamChuyenDong(context) ? Duration.zero : const Duration(milliseconds: 380),
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.boBang),
                side: BorderSide(color: AppColors.tot.withValues(alpha: 0.5), width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const DauTichVe(size: 92),
                    const SizedBox(height: 16),
                    XuatHien(
                      treo: const Duration(milliseconds: 350),
                      child: Text(
                        tieuDe,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    XuatHien(
                      treo: const Duration(milliseconds: 450),
                      child: Text(
                        noiDung,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, height: 1.5, color: AppColors.chu2),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const SizedBox(height: 4, child: VachKeDuong(day: 4, dai: 18, cach: 11)),
                    const SizedBox(height: 18),
                    NhanNhun(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.nhua,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(nut),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: ScaleTransition(
        scale: Tween(begin: 0.88, end: 1.0).animate(CurvedAnimation(parent: a, curve: Nhip.nay)),
        child: child,
      ),
    ),
  );
}

// ===================== THANH THÔNG BÁO NHANH =====================
// Nền nhựa đường, ô biểu tượng màu theo loại, viền cùng màu
void hienThongBaoNhanh(
  BuildContext context,
  String chu, {
  LoaiThongBao loai = LoaiThongBao.thongTin,
  String? tieuDe,
  String? nutHanhDong,
  VoidCallback? khiBam,
  Duration thoiGian = const Duration(seconds: 4),
}) {
  final mau = loai.mau;
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      duration: thoiGian,
      backgroundColor: AppColors.nhua,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: BorderSide(color: mau.withValues(alpha: 0.85), width: 1.5),
      ),
      action: nutHanhDong == null
          ? null
          : SnackBarAction(label: nutHanhDong, onPressed: khiBam ?? () {}),
      content: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: mau, borderRadius: BorderRadius.circular(11)),
            child: Icon(loai.icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tieuDe != null)
                  Text(
                    tieuDe,
                    style: const TextStyle(
                      fontFamily: AppTheme.font,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                    ),
                  ),
                Text(
                  chu,
                  style: const TextStyle(
                    fontFamily: AppTheme.font,
                    color: Color(0xFFD5DDE4),
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ===================== KHUNG THÔNG BÁO TRONG TRANG =====================
// Nền nhạt + viền màu + ô biểu tượng đặc; tự hiện lên mượt khi mới xuất hiện
class KhungThongBao extends StatelessWidget {
  final LoaiThongBao loai;
  final String? tieuDe;
  final String? noiDung;
  final Widget? noiDungRieng; // thay cho noiDung khi cần chữ đậm / nhiều dòng
  final List<Widget> hanhDong;
  final IconData? icon;
  final EdgeInsets margin;

  const KhungThongBao({
    super.key,
    required this.loai,
    this.tieuDe,
    this.noiDung,
    this.noiDungRieng,
    this.hanhDong = const [],
    this.icon,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final mau = loai.mau;
    return XuatHien(
      doTruot: 10,
      thoiGian: Nhip.vua,
      child: Container(
        margin: margin,
        width: double.infinity,
        decoration: BoxDecoration(
          color: loai.nen,
          borderRadius: BorderRadius.circular(AppTheme.boO + 2),
          border: Border.all(color: mau.withValues(alpha: 0.45), width: 1.5),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: mau, borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon ?? loai.icon, color: Colors.white, size: 19),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tieuDe != null)
                          Text(
                            tieuDe!,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: loai.chu,
                              height: 1.3,
                            ),
                          ),
                        if (tieuDe != null && (noiDung != null || noiDungRieng != null))
                          const SizedBox(height: 3),
                        if (noiDungRieng != null)
                          DefaultTextStyle.merge(
                            style: TextStyle(fontSize: 13.5, height: 1.45, color: loai.chu),
                            child: noiDungRieng!,
                          )
                        else if (noiDung != null)
                          Text(
                            noiDung!,
                            style: TextStyle(fontSize: 13.5, height: 1.45, color: loai.chu),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (hanhDong.isNotEmpty) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 43),
                child: Wrap(spacing: 8, runSpacing: 6, children: hanhDong),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
