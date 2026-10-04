// Cấu hình địa chỉ backend, chỉ sửa ở MỘT chỗ này
class AppConfig {
  // Máy ảo Android: 10.0.2.2 = localhost của máy tính đang chạy backend
  // Điện thoại thật: đổi thành IP LAN của máy chạy backend, vd 'http://192.168.1.5:3000'
  // (xem IP bằng lệnh ipconfig trên Windows, dòng IPv4 Address)
  static const String serverUrl = 'http://10.0.2.2:3000';

  static const String apiUrl = '$serverUrl/api';

  // Ghép đường dẫn ảnh backend trả về (vd /uploads/abc.jpg) thành URL đầy đủ
  static String imageUrl(String path) => '$serverUrl$path';
}
