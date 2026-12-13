import 'package:geolocator/geolocator.dart';

// [PHIÊN 23] LẤY VỊ TRÍ HIỆN TẠI DÙNG CHUNG CHO CÁC MÀN HÌNH
// Trên điện thoại thật, GPS lúc mới bật (trong nhà, sóng yếu) có khi mất rất lâu mới có tọa độ:
// gọi getCurrentPosition không giới hạn thời gian thì app đứng chờ mãi và bản đồ nằm yên ở vị trí
// mặc định (trung tâm TP.HCM). Nên:
//   1. Chờ GPS tối đa [choToiDa] (mặc định 15 giây)
//   2. Quá thời gian / lỗi thì dùng vị trí gần nhất máy đã biết (getLastKnownPosition)
// Trả về null nếu không có vị trí nào (GPS tắt hẳn, chưa cấp quyền...).
Future<Position?> layViTriHienTai({
  Duration choToiDa = const Duration(seconds: 15),
  LocationAccuracy doChinhXac = LocationAccuracy.high,
}) async {
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: doChinhXac, timeLimit: choToiDa),
    );
  } catch (_) {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }
}

// Người dùng chỉ cho phép "Vị trí gần đúng" (Android 12 trở lên): tọa độ lệch cả km,
// trông như app không lấy đúng chỗ mình đứng. Dùng để nhắc bật "Vị trí chính xác"
Future<bool> chiChoViTriGanDung() async {
  try {
    return await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;
  } catch (_) {
    return false;
  }
}
