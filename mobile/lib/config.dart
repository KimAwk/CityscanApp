// Cấu hình địa chỉ backend, chỉ sửa ở MỘT chỗ này
class AppConfig {
  // Máy ảo Android: 10.0.2.2 = localhost của máy tính đang chạy backend
  // Điện thoại thật: đổi thành IP LAN của máy chạy backend, vd 'http://192.168.1.5:3000'
  // (xem IP bằng lệnh ipconfig trên Windows, dòng IPv4 Address)
  // [PHIÊN 23] Mặc định: backend trên máy chủ online (Render), điện thoại dùng mạng nào cũng được.
  // Đổi địa chỉ lúc chạy mà không phải sửa code:
  //   flutter run --dart-define=SERVER_URL=http://192.168.1.27:3000     (backend trên laptop, cùng Wi-Fi)
  //   flutter run --dart-define=SERVER_URL=http://10.0.2.2:3000         (máy ảo Android)
  static const String serverUrl = String.fromEnvironment(
    'SERVER_URL',
    defaultValue: 'https://cityscan-api-4byz.onrender.com',
  );

  static const String apiUrl = '$serverUrl/api';

  // Ghép đường dẫn ảnh backend trả về (vd /uploads/abc.jpg) thành URL đầy đủ
  static String imageUrl(String path) => '$serverUrl$path';
}
