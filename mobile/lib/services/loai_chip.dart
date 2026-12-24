import 'dart:ffi' show Abi;

// [PHIÊN 27] Chip của điện thoại -> chọn đúng file APK khi cập nhật (build --split-per-abi ra 3 file).
// Tách riêng vì dart:ffi không có trên web (bản web dùng services/loai_chip_web.dart)
String loaiChip() {
  final abi = Abi.current();
  if (abi == Abi.androidArm) return 'armeabi-v7a';
  if (abi == Abi.androidX64) return 'x86_64';
  return 'arm64-v8a';
}
