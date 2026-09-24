import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ApiService {
  // Địa chỉ backend: 10.0.2.2 = localhost của máy tính, nhìn từ máy ảo Android
  static const String baseUrl = 'http://10.0.2.2:3000/api';

  // ĐĂNG NHẬP
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      return {'success': true, 'data': data};
    } else {
      return {'success': false, 'message': data['message'] ?? 'Đăng nhập thất bại'};
    }
  }

  // ĐĂNG KÝ
  static Future<Map<String, dynamic>> register(String username, String password, String fullName) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': password,
        'full_name': fullName,
      }),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 201) {
      return {'success': true, 'data': data};
    } else {
      return {'success': false, 'message': data['message'] ?? 'Đăng ký thất bại'};
    }
  }
      // GỬI PHẢN ÁNH (kèm ảnh + GPS)
  static Future<Map<String, dynamic>> createReport({
    required String categoryCode,
    required String description,
    required double latitude,
    required double longitude,
    required String addressText,
    required String userId,
    required String imagePath,
  }) async {
    final uri = Uri.parse('$baseUrl/reports');
    final request = http.MultipartRequest('POST', uri);

    request.fields['category_code'] = categoryCode;
    request.fields['description'] = description;
    request.fields['latitude'] = latitude.toString();
    request.fields['longitude'] = longitude.toString();
    request.fields['address_text'] = addressText;
    request.fields['user_id'] = userId;

    request.files.add(await http.MultipartFile.fromPath(
      'images',
      imagePath,
      contentType: MediaType('image', 'jpeg'),
    ));

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    final data = jsonDecode(response.body);

    if (response.statusCode == 201) {
      return {'success': true, 'data': data};
    } else {
      return {'success': false, 'message': data['message'] ?? 'Gửi thất bại'};
    }
  }
    // LẤY DANH SÁCH PHẢN ÁNH CHỜ DUYỆT
  static Future<List<dynamic>> getPendingReports() async {
    final response = await http.get(Uri.parse('$baseUrl/reports/admin/pending'));
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      return [];
    }
  }

  // XÁC NHẬN PHẢN ÁNH
  static Future<bool> confirmReport(String id, int priority) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reports/admin/$id/confirm'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'final_priority': priority}),
    );
    return response.statusCode == 200;
  }

  // TỪ CHỐI PHẢN ÁNH
  static Future<bool> rejectReport(String id) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reports/admin/$id/reject'),
      headers: {'Content-Type': 'application/json'},
    );
    return response.statusCode == 200;
  }

    // LẤY PHẢN ÁNH ĐÃ DUYỆT (cho bản đồ)
  static Future<List<dynamic>> getMapReports() async {
    final response = await http.get(Uri.parse('$baseUrl/reports/map'));
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      return [];
    }
  }
}