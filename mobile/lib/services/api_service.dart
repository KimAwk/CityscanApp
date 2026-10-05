import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../config.dart';
import '../app_navigator.dart';
import 'auth_storage.dart';

class ApiService {
  static const String baseUrl = AppConfig.apiUrl;
  static const Duration _timeout = Duration(seconds: 15);
  static const String _loiKetNoi = 'Không kết nối được máy chủ';

  // Header kèm token đăng nhập (nếu có)
  static Future<Map<String, String>> _headers({bool json = true}) async {
    final token = await AuthStorage.getToken();
    return {
      if (json) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static dynamic _decode(http.Response response) {
    try {
      return jsonDecode(response.body);
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  // Token hết hạn hoặc tài khoản không còn tồn tại -> đăng xuất về màn đăng nhập
  static void _checkAuth(http.Response response) {
    if (response.statusCode == 401) {
      AppNavigator.logout(message: 'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại');
    }
  }

  static String _message(dynamic data, String macDinh) {
    if (data is Map && data['message'] != null) return data['message'].toString();
    return macDinh;
  }

  // ĐĂNG NHẬP (thành công thì lưu token + thông tin tài khoản)
  static Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'password': password}),
          )
          .timeout(_timeout);

      final data = _decode(response);
      if (response.statusCode == 200) {
        final user = Map<String, dynamic>.from(data['user']);
        await AuthStorage.saveSession(data['token'], user);
        return {'success': true, 'user': user};
      }
      return {'success': false, 'message': _message(data, 'Đăng nhập thất bại')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // ĐĂNG KÝ (chỉ tạo tài khoản, người dùng tự đăng nhập sau đó)
  static Future<Map<String, dynamic>> register(
      String username, String password, String fullName) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'password': password,
              'full_name': fullName,
            }),
          )
          .timeout(_timeout);

      final data = _decode(response);
      if (response.statusCode == 201) {
        return {'success': true, 'user': Map<String, dynamic>.from(data['user'])};
      }
      return {'success': false, 'message': _message(data, 'Đăng ký thất bại')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // KIỂM TRA PHIÊN ĐĂNG NHẬP khi mở app, đồng thời lấy role mới nhất
  // offline = true nghĩa là không gọi được server (khác với token sai)
  static Future<Map<String, dynamic>> me() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/auth/me'), headers: await _headers())
          .timeout(const Duration(seconds: 6)); // mở app không nên chờ lâu

      if (response.statusCode == 200) {
        final user = Map<String, dynamic>.from(_decode(response)['user']);
        await AuthStorage.saveUser(user);
        return {'success': true, 'user': user};
      }
      return {'success': false, 'offline': false};
    } catch (_) {
      return {'success': false, 'offline': true};
    }
  }

  // GỬI PHẢN ÁNH (kèm ảnh + GPS). Người gửi được backend lấy từ token
  static Future<Map<String, dynamic>> createReport({
    required String categoryCode,
    required String description,
    required double latitude,
    required double longitude,
    required String addressText,
    required String imagePath,
    String? answer, // [PHIÊN 4] câu trả lời theo loại, null nếu loại không có câu hỏi
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/reports');
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(await _headers(json: false));

      request.fields['category_code'] = categoryCode;
      request.fields['description'] = description;
      request.fields['latitude'] = latitude.toString();
      request.fields['longitude'] = longitude.toString();
      request.fields['address_text'] = addressText;
      if (answer != null) request.fields['answer'] = answer;

      request.files.add(await http.MultipartFile.fromPath(
        'images',
        imagePath,
        contentType: MediaType('image', 'jpeg'),
      ));

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      _checkAuth(response);
      final data = _decode(response);

      if (response.statusCode == 201) {
        return {'success': true, 'data': data};
      }
      return {'success': false, 'message': _message(data, 'Gửi thất bại')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // LẤY DANH SÁCH PHẢN ÁNH CHỜ DUYỆT (admin)
  static Future<List<dynamic>> getPendingReports() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/reports/admin/pending'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return [];
  }

  // XÁC NHẬN PHẢN ÁNH (admin)
  static Future<bool> confirmReport(String id, int priority) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/reports/admin/$id/confirm'),
            headers: await _headers(),
            body: jsonEncode({'final_priority': priority}),
          )
          .timeout(_timeout);
      _checkAuth(response);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // TỪ CHỐI PHẢN ÁNH (admin)
  static Future<bool> rejectReport(String id) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/reports/admin/$id/reject'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      _checkAuth(response);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // LẤY PHẢN ÁNH ĐÃ DUYỆT (cho bản đồ)
  static Future<List<dynamic>> getMapReports() async {
    try {
      final response =
          await http.get(Uri.parse('$baseUrl/reports/map')).timeout(_timeout);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return [];
  }

  // DANH SÁCH TÀI KHOẢN (admin)
  static Future<List<dynamic>?> getUsers() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/users'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return null; // null = lỗi, khác với danh sách rỗng
  }

  // ĐỔI QUYỀN TÀI KHOẢN (admin). role: 'admin' hoặc 'user'
  static Future<Map<String, dynamic>> setUserRole(String userId, String role) async {
    try {
      final response = await http
          .patch(
            Uri.parse('$baseUrl/users/$userId/role'),
            headers: await _headers(),
            body: jsonEncode({'role': role}),
          )
          .timeout(_timeout);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, 'Đổi quyền thất bại'),
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }
}
