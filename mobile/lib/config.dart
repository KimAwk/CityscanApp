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

  // [PHIÊN 25] Repo GitHub CÔNG KHAI chứa các bản phát hành (Releases) của app.
  // App hỏi bản mới nhất ở đây để hiện nút "Cập nhật". Rỗng = tắt kiểm tra cập nhật
  static const String releaseRepo = String.fromEnvironment(
    'RELEASE_REPO',
    defaultValue: 'KimAwk/CityscanApp',
  );

  // [PHIÊN 24] Mã "Web client" (client_type 3) trong android/app/google-services.json,
  // Firebase tự tạo khi bật đăng nhập Google. Rỗng thì nút "Đăng nhập bằng Google" báo chưa cấu hình
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '1065630661772-ji0kprod8s8ujlkmkmn4fae56ttmk0m4.apps.googleusercontent.com',
  );

  // Ghép đường dẫn ảnh backend trả về (vd /uploads/abc.jpg) thành URL đầy đủ
  static String imageUrl(String path) => '$serverUrl$path';
}
