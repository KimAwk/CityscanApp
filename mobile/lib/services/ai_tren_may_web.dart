// [PHIÊN 27] BẢN WEB: không chạy được AI trên máy (TensorFlow Lite cần dart:ffi, web không có).
// Bản web chỉ dành cho Kiểm duyệt viên và Ban quản lý, không ai chụp ảnh gửi báo cáo trên web,
// nên lớp này chỉ để code dùng chung biên dịch được. Điện thoại dùng services/ai_tren_may.dart
class AiTrenMay {
  AiTrenMay._();

  static String? loiKhoiDong = 'Bản web không chạy AI trên máy';

  static Future<bool> khoiDong() async => false;

  static Future<Map<String, dynamic>?> phanTich(String duongDanAnh) async => null;

  static Map<String, dynamic> xemTruoc(Map<String, dynamic>? kq) => {
    'status': 'error',
    'message': 'Bản web không nhận diện ảnh. Hãy gửi báo cáo bằng app trên điện thoại',
  };
}
