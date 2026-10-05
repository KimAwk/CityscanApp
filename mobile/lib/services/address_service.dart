import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

// Đổi qua lại giữa địa chỉ (chữ) và tọa độ
// Dùng dịch vụ có sẵn của Android/iOS: miễn phí, không cần key
class AddressService {
  static final Geocoding _geocoding = Geocoding(locale: const Locale('vi', 'VN'));

  // Địa chỉ -> tọa độ. Không tìm thấy thì trả về null
  static Future<LatLng?> timToaDo(String diaChi) async {
    try {
      // Thêm "Việt Nam" để không nhảy sang nước khác có đường trùng tên
      final cauTim = diaChi.toLowerCase().contains('việt nam')
          ? diaChi
          : '$diaChi, Việt Nam';
      final ketQua = await _geocoding.locationFromAddress(cauTim);
      if (ketQua.isEmpty) return null;
      return LatLng(ketQua.first.latitude, ketQua.first.longitude);
    } catch (e) {
      return null;
    }
  }

  // Tọa độ -> tên địa chỉ. Không đọc được thì trả về null
  static Future<String?> timTenDiaChi(LatLng diem) async {
    try {
      final ketQua = await _geocoding.placemarkFromCoordinates(
        diem.latitude,
        diem.longitude,
      );
      if (ketQua.isEmpty) return null;
      final p = ketQua.first;

      // Ghép: số nhà + đường, phường, quận, thành phố. Bỏ phần rỗng và phần bị trùng
      final cacPhan = <String>[];
      for (final phan in [
        p.street,
        p.subLocality,
        p.subAdministrativeArea,
        p.locality,
        p.administrativeArea,
      ]) {
        final s = (phan ?? '').trim();
        if (s.isNotEmpty && !cacPhan.contains(s)) cacPhan.add(s);
      }
      return cacPhan.isEmpty ? null : cacPhan.join(', ');
    } catch (e) {
      return null;
    }
  }
}