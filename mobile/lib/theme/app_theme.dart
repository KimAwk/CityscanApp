import 'package:flutter/material.dart';

import 'app_motion.dart'; // [PHIÊN 16]

// [PHIÊN 15] GIAO DIỆN "MẶT ĐƯỜNG"
// Ý tưởng: CityScan là app báo sự cố đường sá, nên giao diện lấy chất liệu từ chính con đường:
//   - Màu nhựa đường cho các mảng tối (đầu màn đăng nhập, thẻ tài khoản)
//   - Vạch kẻ đường màu vàng là điểm nhấn duy nhất (nút Báo cáo, thanh tiến độ, đường kẻ trang trí)
//   - Xanh biển chỉ dẫn cho nút bấm và trạng thái đang chọn
//   - Nền xám bê tông nhạt, thẻ trắng viền mảnh (không đổ bóng), bo góc theo cấp
// Chữ: Be Vietnam Pro (font do người Việt thiết kế, dấu tiếng Việt rõ đẹp), 1 họ chữ cho toàn app.

class AppColors {
  AppColors._();

  static const Color nhua = Color(0xFF1C2630); // nhựa đường: chữ chính, mảng tối
  static const Color nhua2 = Color(0xFF2B3844); // nhựa đường sáng hơn: viền / ô trên nền tối
  static const Color xanh = Color(0xFF1F5FD6); // xanh biển chỉ dẫn: nút, trạng thái chọn
  static const Color xanhNhat = Color(0xFFE5EDFC); // nền nhạt của xanh
  static const Color xanhDam = Color(0xFF123F95); // chữ trên nền xanh nhạt
  static const Color vang = Color(0xFFFFC845); // vạch kẻ đường: điểm nhấn
  static const Color vangNhat = Color(0xFFFFF4D6);
  static const Color vangDam = Color(0xFF7A5600); // chữ trên nền vàng nhạt
  static const Color nen = Color(0xFFEFF2F5); // nền bê tông
  static const Color the = Colors.white; // thẻ, bảng
  static const Color vien = Color(0xFFDCE2E8); // viền, đường kẻ
  static const Color chu = nhua;
  static const Color chu2 = Color(0xFF5A6774);
  static const Color chu3 = Color(0xFF8B97A3);
  static const Color tot = Color(0xFF1E9E62); // đã xử lý, thành công
  static const Color totNhat = Color(0xFFE3F5EC);
  static const Color nguy = Color(0xFFE04848); // lỗi, nguy hiểm, từ chối
  static const Color nguyNhat = Color(0xFFFDECEC);
  static const Color cam = Color(0xFFEE8A1E); // cảnh báo, chờ duyệt
  static const Color camNhat = Color(0xFFFEF1E2);
  static const Color ngoc = Color(0xFF0F8A7E); // xanh ngọc: mọi thứ liên quan tới AI
  static const Color ngocNhat = Color(0xFFE0F3F1);
}

class AppTheme {
  AppTheme._();

  static const String font = 'BeVietnamPro';

  // Bo góc theo cấp: bảng trượt 28 · thẻ 18 · ô nhập 14 · nút, chip dạng viên thuốc
  static const double boBang = 28;
  static const double boThe = 18;
  static const double boO = 14;

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.xanh).copyWith(
      primary: AppColors.xanh,
      onPrimary: Colors.white,
      primaryContainer: AppColors.xanhNhat,
      onPrimaryContainer: AppColors.xanhDam,
      secondary: AppColors.nhua,
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE4E9EE),
      onSecondaryContainer: AppColors.nhua,
      tertiary: AppColors.vang,
      onTertiary: AppColors.nhua,
      tertiaryContainer: AppColors.vangNhat,
      onTertiaryContainer: AppColors.vangDam,
      error: AppColors.nguy,
      surface: Colors.white,
      onSurface: AppColors.chu,
      onSurfaceVariant: AppColors.chu2,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF6F8FA),
      surfaceContainer: AppColors.nen,
      surfaceContainerHigh: const Color(0xFFE8EDF1),
      surfaceContainerHighest: const Color(0xFFE1E7EC),
      outline: const Color(0xFFB5C0CA),
      outlineVariant: AppColors.vien,
      surfaceTint: Colors.transparent,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: AppColors.nen,
      splashFactory: InkSparkle.splashFactory,
    );

    // Thang chữ: 28 / 22 / 18 / 16 / 14 / 13 / 12, tiêu đề đậm và khít chữ hơn
    final t = base.textTheme;
    final text = t
        .copyWith(
          headlineMedium: t.headlineMedium?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
          headlineSmall: t.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
          titleLarge: t.titleLarge?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
          titleSmall: t.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
          bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 1.45),
          bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
          bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, height: 1.4, color: AppColors.chu2),
          labelLarge: t.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
        )
        .apply(bodyColor: AppColors.chu, displayColor: AppColors.chu, fontFamily: font);

    final nutVien = RoundedRectangleBorder(borderRadius: BorderRadius.circular(boO));
    OutlineInputBorder oVien(Color mau, [double day = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(boO),
      borderSide: BorderSide(color: mau, width: day),
    );

    return base.copyWith(
      textTheme: text,
      // [PHIÊN 16] Mở màn mới: trượt nhẹ + hiện dần (theme/app_motion.dart)
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ChuyenTrangMuot(),
          TargetPlatform.iOS: ChuyenTrangMuot(),
          TargetPlatform.windows: ChuyenTrangMuot(),
          TargetPlatform.linux: ChuyenTrangMuot(),
          TargetPlatform.macOS: ChuyenTrangMuot(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.nen,
        foregroundColor: AppColors.chu,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: AppColors.chu,
        ),
        iconTheme: IconThemeData(color: AppColors.chu),
        actionsIconTheme: IconThemeData(color: AppColors.chu),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(boThe),
          side: const BorderSide(color: AppColors.vien),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.xanh,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFC9D3DD),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.chu,
          minimumSize: const Size(64, 44),
          side: const BorderSide(color: AppColors.vien, width: 1.4),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.xanh,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: AppColors.chu),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: oVien(AppColors.vien),
        enabledBorder: oVien(AppColors.vien),
        focusedBorder: oVien(AppColors.xanh, 1.8),
        errorBorder: oVien(AppColors.nguy),
        focusedErrorBorder: oVien(AppColors.nguy, 1.8),
        labelStyle: const TextStyle(color: AppColors.chu2, fontWeight: FontWeight.w500),
        floatingLabelStyle: const TextStyle(color: AppColors.xanh, fontWeight: FontWeight.w600),
        hintStyle: const TextStyle(color: AppColors.chu3),
        helperStyle: const TextStyle(color: AppColors.chu2, fontSize: 12),
        prefixIconColor: AppColors.chu2,
        suffixIconColor: AppColors.chu2,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.xanhNhat,
        disabledColor: AppColors.nen,
        side: const BorderSide(color: AppColors.vien),
        shape: const StadiumBorder(),
        labelStyle: const TextStyle(
          fontFamily: font,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.chu,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: font,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.xanhDam,
        ),
        checkmarkColor: AppColors.xanh,
        iconTheme: const IconThemeData(color: AppColors.chu2, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.xanhNhat,
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: font,
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? AppColors.xanhDam : AppColors.chu2,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 24,
            color: s.contains(WidgetState.selected) ? AppColors.xanh : AppColors.chu2,
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.chu,
        unselectedLabelColor: AppColors.chu3,
        indicatorColor: AppColors.xanh,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: AppColors.vien,
        labelStyle: TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.nhua,
        foregroundColor: AppColors.vang,
        elevation: 3,
        highlightElevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.nhua,
        actionTextColor: AppColors.vang,
        contentTextStyle: const TextStyle(
          fontFamily: font,
          fontSize: 14,
          color: Colors.white,
          height: 1.35,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(boO)),
        elevation: 2,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
          fontFamily: font,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: AppColors.chu,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: font,
          fontSize: 14.5,
          height: 1.45,
          color: AppColors.chu,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.white,
        dragHandleColor: AppColors.vien,
        dragHandleSize: Size(40, 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(boBang)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: font, fontSize: 14, color: AppColors.chu),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.chu2,
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.chu,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 13,
          color: AppColors.chu2,
          height: 1.35,
        ),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.vien, thickness: 1, space: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.xanh,
        linearTrackColor: AppColors.vien,
        circularTrackColor: Colors.transparent,
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.nguy,
        textStyle: TextStyle(fontFamily: font, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(nutVien),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontFamily: font, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.xanh : null,
        ),
      ),
    );
  }
}

// ===================== VẠCH KẺ ĐƯỜNG =====================
// Đường đứt nét màu vàng như vạch giữa đường: điểm nhấn riêng của CityScan
// doc = true: vạch dọc; dich: dịch các đoạn vạch (0..1) để làm hiệu ứng xe đang chạy
class VachKeDuong extends StatelessWidget {
  final bool doc;
  final double day; // độ dày vạch
  final double dai; // độ dài 1 đoạn vạch
  final double cach; // khoảng cách giữa 2 đoạn
  final Color mau;
  final double dich;

  const VachKeDuong({
    super.key,
    this.doc = false,
    this.day = 4,
    this.dai = 18,
    this.cach = 12,
    this.mau = AppColors.vang,
    this.dich = 0,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: doc ? Size(day, double.infinity) : Size(double.infinity, day),
    painter: _VeVach(doc: doc, day: day, dai: dai, cach: cach, mau: mau, dich: dich),
  );
}

class _VeVach extends CustomPainter {
  final bool doc;
  final double day;
  final double dai;
  final double cach;
  final Color mau;
  final double dich;

  _VeVach({
    required this.doc,
    required this.day,
    required this.dai,
    required this.cach,
    required this.mau,
    required this.dich,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final but = Paint()..color = mau;
    final chuKy = dai + cach;
    final tong = doc ? size.height : size.width;
    final r = Radius.circular(day / 2);
    for (var x = -chuKy + (dich % 1) * chuKy; x < tong; x += chuKy) {
      final a = x.clamp(0.0, tong);
      final b = (x + dai).clamp(0.0, tong);
      if (b <= a) continue;
      final hop = doc
          ? Rect.fromLTWH((size.width - day) / 2, a, day, b - a)
          : Rect.fromLTWH(a, (size.height - day) / 2, b - a, day);
      canvas.drawRRect(RRect.fromRectAndRadius(hop, r), but);
    }
  }

  @override
  bool shouldRepaint(covariant _VeVach old) =>
      old.dich != dich || old.mau != mau || old.doc != doc || old.day != day;
}

// ===================== LOGO =====================
// Ô vàng bo góc như biển báo, trong là ghim vị trí màu nhựa đường
class LogoCityScan extends StatelessWidget {
  final double size;
  const LogoCityScan({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.vang,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Icon(Icons.location_on_rounded, color: AppColors.nhua, size: size * 0.62),
  );
}

// ===================== NHÃN TRẠNG THÁI =====================
// Viên thuốc nhỏ: nền nhạt + chữ đậm cùng màu (đọc được cả khi không phân biệt màu nhờ chữ)
class NhanTrangThai extends StatelessWidget {
  final String chu;
  final Color mau;
  final IconData? icon;
  const NhanTrangThai(this.chu, this.mau, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: mau.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: mau), const SizedBox(width: 4)],
        Text(
          chu,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: mau, height: 1.2),
        ),
      ],
    ),
  );
}

// ===================== Ô BIỂU TƯỢNG =====================
// Biểu tượng trong ô vuông bo góc nền nhạt (dùng cho đầu dòng danh sách, thông báo...)
class OBieuTuong extends StatelessWidget {
  final IconData icon;
  final Color mau;
  final double size;
  const OBieuTuong(this.icon, this.mau, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: mau.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    child: Icon(icon, color: mau, size: size * 0.55),
  );
}
