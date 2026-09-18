import 'dart:convert';
import 'package:http/http.dart' as http;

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
}