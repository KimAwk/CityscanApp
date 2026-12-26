import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../config.dart';
import '../app_navigator.dart';
import 'auth_storage.dart';
import 'package:flutter/foundation.dart';

class ApiService {
  static const String baseUrl = AppConfig.apiUrl;
  static const Duration _timeout = Duration(seconds: 15);
  static const String _loiKetNoi = 'Không kết nối được máy chủ';

  // [PHIÊN 23] Máy chủ online gói miễn phí "ngủ" khi lâu không ai dùng, lần gọi đầu mất khoảng
  // 30 - 60 giây để thức dậy (các API thường chỉ chờ 15 giây). Gọi trang gốc với thời gian chờ dài
  // trước khi đăng nhập / kiểm tra phiên. Đã thức thì trả về ngay (nhớ kết quả)
  static Future<bool>? _dangDanhThuc;
  static Future<bool> danhThucMayChu() => _dangDanhThuc ??= _danhThuc();
  static Future<bool> _danhThuc() async {
    try {
      final r = await http.get(Uri.parse(AppConfig.serverUrl)).timeout(const Duration(seconds: 75));
      if (r.statusCode < 500) return true;
    } catch (_) {}
    _dangDanhThuc = null; // lần sau thử lại
    return false;
  }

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
    // [PHIÊN 13D] Bị admin khóa tài khoản trong lúc đang dùng -> đăng xuất kèm lý do
    if (response.statusCode == 403) {
      final data = _decode(response);
      if (data is Map && data['code'] == 'ACCOUNT_LOCKED') {
        AppNavigator.logout(message: _message(data, 'Tài khoản của bạn đã bị khóa'));
      }
    }
  }

  static String _message(dynamic data, String macDinh) {
    if (data is Map && data['message'] != null) return data['message'].toString();
    return macDinh;
  }

  // ĐĂNG NHẬP (thành công thì lưu token + thông tin tài khoản)
  static Future<Map<String, dynamic>> login(String username, String password) async {
    await danhThucMayChu(); // [PHIÊN 23]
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
  // [PHIÊN 24] Bắt buộc email: máy chủ gửi link xác minh tới email này
  static Future<Map<String, dynamic>> register(
      String username, String password, String fullName, String phone) async {
    await danhThucMayChu(); // [PHIÊN 23]
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'password': password,
              'full_name': fullName,
              'phone': phone, // [PHIÊN 27] đăng ký bằng số điện thoại thay email
            }),
          )
          .timeout(_timeout);

      final data = _decode(response);
      if (response.statusCode == 201) {
        return {
          'success': true,
          'user': Map<String, dynamic>.from(data['user']),
          'message': _message(data, ''),
        };
      }
      return {'success': false, 'message': _message(data, 'Đăng ký thất bại')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // [PHIÊN 24] ĐĂNG NHẬP BẰNG GOOGLE: gửi idToken của Google, lần đầu máy chủ tự tạo tài khoản
  static Future<Map<String, dynamic>> loginGoogle(String idToken) async {
    await danhThucMayChu();
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/google'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'id_token': idToken}),
          )
          .timeout(_timeout);
      final data = _decode(response);
      if (response.statusCode == 200) {
        final user = Map<String, dynamic>.from(data['user']);
        await AuthStorage.saveSession(data['token'], user);
        return {'success': true, 'user': user};
      }
      return {'success': false, 'message': _message(data, 'Đăng nhập Google thất bại')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // [PHIÊN 24] QUÊN MẬT KHẨU: nhập tên đăng nhập hoặc email, máy chủ gửi link đặt lại mật khẩu
  static Future<Map<String, dynamic>> forgotPassword(String identifier) async {
    await danhThucMayChu();
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/forgot-password'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'identifier': identifier}),
          )
          .timeout(_timeout);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, 'Không gửi được email đặt lại mật khẩu'),
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // [PHIÊN 24] GỬI LẠI EMAIL XÁC MINH (đang đăng nhập)
  static Future<Map<String, dynamic>> resendVerification() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/auth/resend-verification'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'verified': data is Map && data['verified'] == true,
        'message': _message(data, 'Không gửi được email xác minh'),
      };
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
      // [PHIÊN 13D] Bị khóa thì trả kèm lý do để màn khởi động hiện ra
      return {'success': false, 'offline': false, 'message': _message(_decode(response), '')};
    } catch (_) {
      return {'success': false, 'offline': true};
    }
  }

  // [PHIÊN 28] Tải ảnh lên trước, ngay khi vừa chọn ảnh. Trả về mã ảnh để lúc gửi khỏi chờ tải ảnh.
  // Lỗi thì trả null: lúc gửi app tự gửi kèm ảnh như trước
  static Future<String?> taiAnhTruoc(String imagePath) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/reports/image'));
      request.headers.addAll(await _headers(json: false));
      request.files.add(await http.MultipartFile.fromPath(
        'image',
        imagePath,
        contentType: MediaType('image', 'jpeg'),
      ));
      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 201) return null;
      final data = _decode(response);
      return data is Map ? data['image_id']?.toString() : null;
    } catch (_) {
      return null;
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
    String? sessionKey, // [PHIÊN 14B] mã phiên điền phản ánh, để server đánh dấu đã gửi (100%)
    Map<String, dynamic>? aiResult, // [PHIÊN 22] kết quả AI chạy trên điện thoại (null: không có)
    String? imageId, // [PHIÊN 28] mã ảnh đã tải lên trước (null: gửi kèm ảnh)
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/reports');
      final truong = <String, String>{
        'category_code': categoryCode,
        'description': description,
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'address_text': addressText,
        if (answer != null) 'answer': answer,
        if (sessionKey != null) 'session_key': sessionKey,
        if (aiResult != null) 'ai_result': jsonEncode(aiResult),
      };

      // [PHIÊN 28] Ảnh đã lên server từ trước: chỉ gửi chữ. Mã ảnh hết hạn (410) thì gửi kèm ảnh ở dưới
      if (imageId != null) {
        final r = await http
            .post(uri, headers: await _headers(), body: jsonEncode({...truong, 'image_id': imageId}))
            .timeout(const Duration(seconds: 60));
        if (r.statusCode != 410) return _ketQuaGui(r);
      }

      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(await _headers(json: false));
      request.fields.addAll(truong);
      request.files.add(await http.MultipartFile.fromPath(
        'images',
        imagePath,
        contentType: MediaType('image', 'jpeg'),
      ));

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      return _ketQuaGui(await http.Response.fromStream(streamed));
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // Đọc câu trả lời của server khi gửi phản ánh
  static Map<String, dynamic> _ketQuaGui(http.Response response) {
    _checkAuth(response);
    final data = _decode(response);
    if (response.statusCode == 201) {
      return {'success': true, 'data': data};
    }
    return {
      'success': false,
      'message': _message(data, 'Gửi thất bại'),
      'code': data is Map ? data['code'] : null, // [PHIÊN 21] REPORT_LOCKED: bị khóa quyền gửi
    };
  }

  // ===== [PHIÊN 5] ADMIN: DUYỆT THEO SỰ CỐ =====

  // Danh sách sự cố. tab: 'pending' (chờ duyệt) hoặc 'approved' (đang chờ xử lý)
  // Trả null nếu lỗi (khác với danh sách rỗng)
  static Future<List<dynamic>?> getAdminIncidents(String tab) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/incidents/admin?tab=$tab'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return null;
  }

  // Chi tiết 1 sự cố: { incident: {...}, reports: [...] }
  static Future<Map<String, dynamic>?> getIncidentDetail(String id) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/incidents/admin/$id'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(_decode(response));
      }
    } catch (_) {}
    return null;
  }

  // Gọi 1 thao tác của admin (POST), trả về { success, message }
  static Future<Map<String, dynamic>> _postAdmin(
      String duongDan, Map<String, dynamic> body, String loiMacDinh) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl$duongDan'),
            headers: await _headers(),
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, loiMacDinh),
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // ================= [PHIÊN 25] YÊU CẦU KIỂM TRA LẠI KHI BỊ KHÓA =================

  // Người dân: tình trạng yêu cầu { locked, max, used, can_appeal, pending, last }. null = lỗi mạng
  static Future<Map<String, dynamic>?> getMyAppeal() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/appeals/mine'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return Map<String, dynamic>.from(_decode(response));
    } catch (_) {}
    return null;
  }

  // Người dân gửi yêu cầu kiểm tra lại (kèm lời giải thích)
  static Future<Map<String, dynamic>> createAppeal(String message) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/appeals'),
            headers: await _headers(),
            body: jsonEncode({'message': message}),
          )
          .timeout(_timeout);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 201,
        'message': _message(data, 'Không gửi được yêu cầu'),
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // Kiểm duyệt viên / Ban quản lý: các yêu cầu đang chờ mình xem. null = lỗi
  static Future<List<dynamic>?> getAppeals() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/appeals'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return (_decode(response)['appeals'] as List?) ?? [];
    } catch (_) {}
    return null;
  }

  // Xét yêu cầu: thu hồi các vi phạm ghi sai (rỗng = giữ nguyên) + kết luận
  static Future<Map<String, dynamic>> decideAppeal(String id, List<String> revokeIds, String note) =>
      _postAdmin('/appeals/$id/decide', {'revoke_ids': revokeIds, 'note': note}, 'Không gửi được kết quả');

  // Duyệt sự cố: chốt mức độ, sửa loại nếu cần
  static Future<Map<String, dynamic>> approveIncident(
          String id, String severity, String? categoryCode) =>
      _postAdmin(
        '/incidents/admin/$id/approve',
        {'severity': severity, if (categoryCode != null) 'category_code': categoryCode},
        'Duyệt thất bại',
      );

  // Từ chối cả sự cố (bắt buộc lý do)
  // [PHIÊN 21] Lý do chuẩn: reasonCode (fake_image, spam, ...) + ghi chú (không bắt buộc)
  static Future<Map<String, dynamic>> rejectIncident(String id, String reasonCode, String note) =>
      _postAdmin('/incidents/admin/$id/reject', {'reason_code': reasonCode, 'note': note},
          'Từ chối thất bại');

  // Đánh dấu đã xử lý
  // [PHIÊN 21] Chỉ khi chưa có nhân viên nhận (đóng không cần ra hiện trường), kèm ghi chú
  static Future<Map<String, dynamic>> resolveIncident(String id, {String note = ''}) =>
      _postAdmin('/incidents/admin/$id/resolve', {'note': note}, 'Cập nhật thất bại');

  // [PHIÊN 8] Người dùng xác nhận "Vẫn còn" (still) / "Đã hết" (gone)
  static Future<Map<String, dynamic>> voteIncident(String id, String value) =>
      _postAdmin('/incidents/$id/vote', {'value': value}, 'Gửi xác nhận thất bại');
  // Loại 1 báo cáo trong sự cố (bắt buộc lý do). [PHIÊN 21] lý do chuẩn + ghi chú
  static Future<Map<String, dynamic>> rejectReport(String id, String reasonCode, String note) =>
      _postAdmin('/reports/admin/$id/reject', {'reason_code': reasonCode, 'note': note},
          'Loại báo cáo thất bại');

  // LẤY PHẢN ÁNH ĐÃ DUYỆT (cho bản đồ)
  static Future<List<dynamic>> getMapReports() async {
    try {
      final response =
          await http.get(Uri.parse('$baseUrl/reports/map')).timeout(_timeout);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return [];
  }
  
  // [PHIÊN 6] BÁO CÁO CỦA TÔI. Trả null nếu lỗi
  static Future<List<dynamic>?> getMyReports() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/reports/mine'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return null;
  }


  // ===== [PHIÊN 7] THÔNG BÁO =====

  // Danh sách thông báo của tôi. null = lỗi
  static Future<List<dynamic>?> getNotifications() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/notifications'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) return _decode(response);
    } catch (_) {}
    return null;
  }

  // Số thông báo chưa đọc. null = lỗi
  static Future<int?> getUnreadCount() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/notifications/unread-count'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) {
        return (_decode(response)['count'] as num).toInt();
      }
    } catch (_) {}
    return null;
  }

  // Đánh dấu đã đọc hết
  static Future<void> markAllNotificationsRead() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/notifications/read-all'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
    } catch (_) {}
  }

  // Gửi vị trí hiện tại lên server (để nhận cảnh báo sự cố nguy hiểm ở gần)
  // Lỗi thì bỏ qua, không làm phiền người dùng
  static Future<void> updateMyLocation(double latitude, double longitude) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/notifications/location'),
            headers: await _headers(),
            body: jsonEncode({'latitude': latitude, 'longitude': longitude}),
          )
          .timeout(_timeout);
      _checkAuth(response);
    } catch (_) {}
  }
  
  // [PHIÊN 7B] Đăng ký thiết bị nhận thông báo đẩy. Lỗi thì bỏ qua
  static Future<void> saveFcmToken(String token) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/notifications/fcm-token'),
            headers: await _headers(),
            body: jsonEncode({'token': token}),
          )
          .timeout(_timeout);
      _checkAuth(response);
    } catch (_) {}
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

  // ĐỔI QUYỀN TÀI KHOẢN. [PHIÊN 21] role: 'citizen' | 'moderator' | 'field_officer' | 'manager'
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
  
  // ===== [PHIÊN 9] HỒ SƠ CỦA TÔI =====

  // Thông tin tài khoản + thống kê + địa chỉ nhà + sự cố quanh nhà. null = lỗi
  static Future<Map<String, dynamic>?> getProfile() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/profile'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(_decode(response));
      }
    } catch (_) {}
    return null;
  }

  // Gửi 1 yêu cầu PUT / DELETE / POST tới /profile..., trả về { success, message, data }
  static Future<Map<String, dynamic>> _guiHoSo(
      String method, String duongDan, Map<String, dynamic>? body, String loiMacDinh) async {
    try {
      final request = http.Request(method, Uri.parse('$baseUrl/profile$duongDan'));
      request.headers.addAll(await _headers());
      if (body != null) request.body = jsonEncode(body);

      final response = await http.Response.fromStream(await request.send().timeout(_timeout));
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, loiMacDinh),
        'data': data,
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // Sửa họ tên
  static Future<Map<String, dynamic>> updateFullName(String fullName) =>
      _guiHoSo('PUT', '', {'full_name': fullName}, 'Cập nhật thất bại');

  // [PHIÊN 27] Sửa họ tên và / hoặc ngày sinh (yyyy-MM-dd, null = xóa): chỉ gửi trường cần sửa
  static Future<Map<String, dynamic>> updateProfileInfo(Map<String, dynamic> truong) =>
      _guiHoSo('PUT', '', truong, 'Cập nhật thất bại');

  // [PHIÊN 27] Đổi tên đăng nhập (3 tháng 1 lần, không trùng người khác)
  static Future<Map<String, dynamic>> changeUsername(String username) =>
      _guiHoSo('PUT', '/username', {'username': username}, 'Đổi tên đăng nhập thất bại');

  // [PHIÊN 27] Đổi mật khẩu (tài khoản Google: đặt mật khẩu lần đầu, không cần mật khẩu cũ)
  static Future<Map<String, dynamic>> changePassword(String matKhauCu, String matKhauMoi) =>
      _guiHoSo('PUT', '/password', {'current_password': matKhauCu, 'new_password': matKhauMoi},
          'Đổi mật khẩu thất bại');

  // [PHIÊN 27] Số điện thoại (rỗng = xóa) và đổi / thêm email (cần mật khẩu hiện tại)
  static Future<Map<String, dynamic>> changePhone(String phone) =>
      _guiHoSo('PUT', '/phone', {'phone': phone}, 'Lưu số điện thoại thất bại');

  static Future<Map<String, dynamic>> changeEmail(String email, String matKhau) =>
      _guiHoSo('PUT', '/email', {'email': email, 'current_password': matKhau}, 'Đổi email thất bại');

  // Lưu địa chỉ nhà. alertRadius tính bằng mét: 1000, 2000 hoặc 5000
  static Future<Map<String, dynamic>> saveHome(
          double latitude, double longitude, String addressText, int alertRadius) =>
      _guiHoSo('PUT', '/home', {
        'latitude': latitude,
        'longitude': longitude,
        'address_text': addressText,
        'alert_radius': alertRadius,
      }, 'Lưu địa chỉ thất bại');

  // Xóa địa chỉ nhà
  static Future<Map<String, dynamic>> deleteHome() =>
      _guiHoSo('DELETE', '/home', null, 'Xóa địa chỉ thất bại');

  // Đang di chuyển: gửi vị trí, nhận các sự cố Nguy hiểm trong 2 km. null = lỗi
  static Future<List<dynamic>?> checkNearbyDangers(double latitude, double longitude) async {
    final kq = await _guiHoSo(
        'POST', '/nearby-dangers', {'latitude': latitude, 'longitude': longitude}, '');
    if (kq['success'] != true) return null;
    return (kq['data']['dangers'] as List?) ?? [];
  }
  
  // ===== [PHIÊN 12] ẢNH ĐẠI DIỆN =====

  // Gửi ảnh đại diện mới (đã thu nhỏ ở app). Trả về { success, message }
  static Future<Map<String, dynamic>> uploadAvatar(String imagePath) async {
    try {
      final request = http.MultipartRequest('PUT', Uri.parse('$baseUrl/profile/avatar'));
      request.headers.addAll(await _headers(json: false));
      request.files.add(await http.MultipartFile.fromPath(
        'avatar',
        imagePath,
        contentType: MediaType('image', 'jpeg'),
      ));

      // [PHIÊN 12] Giới hạn thời gian cho CẢ lúc gửi lẫn lúc đọc trả lời, không chờ mãi
      final streamed = await request.send().timeout(const Duration(seconds: 30));
      final response =
          await http.Response.fromStream(streamed).timeout(const Duration(seconds: 30));
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, 'Đổi ảnh thất bại'),
        'avatar_url': data is Map ? data['avatar_url'] : null, // để app hiện ảnh mới ngay
      };
    } catch (e) {
      debugPrint('Lỗi gửi ảnh đại diện: $e');
      return {'success': false, 'message': 'Gửi ảnh thất bại, thử lại sau'};
    }
  }

  // Xóa ảnh đại diện
  static Future<Map<String, dynamic>> deleteAvatar() =>
      _guiHoSo('DELETE', '/avatar', null, 'Xóa ảnh thất bại');
  
  
  // [PHIÊN 13] Số liệu tổng quan cho admin. null = lỗi
  static Future<Map<String, dynamic>?> getAdminStats() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/incidents/admin/stats'), headers: await _headers())
          .timeout(_timeout);
      _checkAuth(response);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(_decode(response));
      }
    } catch (_) {}
    return null;
  }
  
  // [PHIÊN 14] DASHBOARD ĐIỀU HÀNH (chỉ Ban quản lý)
  // [PHIÊN 14B] month: 'YYYY-MM' (xem theo tháng) HOẶC range: '7d' | '30d' (xem nhanh)
  // Trả về { success: true, data: {...} } hoặc { success: false, message } để màn hình hiện đúng lỗi
  // [PHIÊN 14D] Thêm compare (so sánh 2 tháng) và from/to (khoảng ngày tùy chọn, dạng YYYY-MM-DD)
  static Future<Map<String, dynamic>> getDashboard({
    String? month,
    String? range,
    String? compare,
    String? from,
    String? to,
  }) async {
    try {
      final query = from != null && to != null
          ? 'from=$from&to=$to'
          : month != null
              ? 'month=$month${compare != null ? '&compare=$compare' : ''}'
              : 'range=${range ?? '30d'}';
      final response = await http
          .get(Uri.parse('$baseUrl/dashboard?$query'), headers: await _headers())
          .timeout(const Duration(seconds: 20));
      _checkAuth(response);
      final data = _decode(response);
      if (response.statusCode == 200 && data is Map) {
        return {'success': true, 'data': Map<String, dynamic>.from(data)};
      }
      return {'success': false, 'message': _message(data, 'Không tải được dashboard')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // ===== [PHIÊN 14E] TRỢ LÝ ĐIỀU HÀNH AI (Ban quản lý) =====
  // ky: tham số kỳ đang xem ở Dashboard (month, compare, from, to, range) để trợ lý đọc đúng số liệu

  // Việc cần chú ý, điểm nóng, ưu tiên, câu hỏi gợi ý (server tự tính, không gọi AI)
  static Future<Map<String, dynamic>> getAssistantInsights(Map<String, String> ky) async {
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/assistant/insights').replace(queryParameters: ky),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 20));
      _checkAuth(response);
      final data = _decode(response);
      if (response.statusCode == 200 && data is Map) {
        return {'success': true, 'data': Map<String, dynamic>.from(data)};
      }
      return {'success': false, 'message': _message(data, 'Không tải được gợi ý')};
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // Hỏi trợ lý. history: [{role: 'user' | 'model', text}]
  // Trả về { success, answer, source: 'gemini' | 'rules', model, note }
  static Future<Map<String, dynamic>> chatAssistant(
    String message,
    List<Map<String, String>> history,
    Map<String, String> ky,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/assistant/chat').replace(queryParameters: ky),
            headers: await _headers(),
            body: jsonEncode({'message': message, 'history': history}),
          )
          .timeout(const Duration(seconds: 60)); // AI có thể trả lời chậm
      _checkAuth(response);
      final data = _decode(response);
      if (response.statusCode == 200 && data is Map) {
        return {'success': true, ...Map<String, dynamic>.from(data)};
      }
      return {'success': false, 'message': _message(data, 'Trợ lý chưa trả lời được')};
    } catch (_) {
      return {'success': false, 'message': 'Trợ lý phản hồi quá lâu hoặc mất kết nối, vui lòng thử lại'};
    }
  }

  // ===== [PHIÊN 14B] GỬI PHẢN ÁNH THEO BƯỚC =====

  // [PHIÊN 22] Đã bỏ previewAI (gửi ảnh lên server để AI xem trước): AI chạy ngay trên điện thoại,
  // xem services/ai_tren_may.dart. Kết quả gửi kèm báo cáo trong createReport(aiResult: ...)

  // Báo tiến độ điền phản ánh lên server (để Ban quản lý thống kê). Lỗi thì bỏ qua, không làm phiền
  // steps: các bước đã xong trong 'photo' | 'ai' | 'category' | 'location'
  static Future<void> updateReportSession(
    String key, {
    required List<String> steps,
    String? aiStatus,
    String? aiLabel,
    double? aiConfidence,
    String? categoryCode,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/report-sessions/$key'),
            headers: await _headers(),
            body: jsonEncode({
              'steps': steps,
              'ai_status': ?aiStatus,
              'ai_label': ?aiLabel,
              'ai_confidence': ?aiConfidence,
              'category_code': ?categoryCode,
            }),
          )
          .timeout(_timeout);
      _checkAuth(response);
    } catch (_) {}
  }

  // [PHIÊN 13D] Khóa / mở khóa tài khoản (admin). Trả về { success, message }
  static Future<Map<String, dynamic>> setUserLock(
      String userId, bool locked, String reason) async {
    try {
      final response = await http
          .patch(
            Uri.parse('$baseUrl/users/$userId/lock'),
            headers: await _headers(),
            body: jsonEncode({'locked': locked, 'reason': reason}),
          )
          .timeout(_timeout);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'message': _message(data, 'Thao tác thất bại'),
      };
    } catch (_) {
      return {'success': false, 'message': _loiKetNoi};
    }
  }

  // ===================== [PHIÊN 21] LUỒNG XỬ LÝ + NGHIỆM THU + VI PHẠM =====================

  // Gọi API trả JSON. Trả về { success, status, message, code, data }
  static Future<Map<String, dynamic>> _goi(
    String method,
    String duongDan, {
    Map<String, dynamic>? body,
    String loiMacDinh = 'Thao tác thất bại',
  }) async {
    try {
      final request = http.Request(method, Uri.parse('$baseUrl$duongDan'));
      request.headers.addAll(await _headers());
      if (body != null) request.body = jsonEncode(body);
      final response = await http.Response.fromStream(await request.send().timeout(_timeout));
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode >= 200 && response.statusCode < 300,
        'status': response.statusCode,
        'message': _message(data, loiMacDinh),
        'code': data is Map ? data['code'] : null,
        'data': data,
      };
    } catch (_) {
      return {'success': false, 'status': 0, 'message': _loiKetNoi, 'data': null};
    }
  }

  // ----- Nhân viên hiện trường -----

  // Danh sách việc. tab: 'open' (chờ nhận) | 'mine' (của tôi) | 'done' (đã xong 30 ngày)
  // data: { items, counts: {open, mine, done}, radius_m, sla_hours }
  static Future<Map<String, dynamic>> getTasks(String tab) =>
      _goi('GET', '/tasks?tab=$tab', loiMacDinh: 'Không tải được danh sách việc');

  // Chi tiết 1 việc: { incident, reports, can_claim, is_mine, radius_m }
  static Future<Map<String, dynamic>> getTask(String id) =>
      _goi('GET', '/tasks/$id', loiMacDinh: 'Không tải được việc');

  // Nhận việc (chỉ 1 người nhận được, người chậm hơn nhận lỗi 409 ALREADY_CLAIMED)
  static Future<Map<String, dynamic>> claimTask(String id) =>
      _goi('POST', '/tasks/$id/claim', loiMacDinh: 'Nhận việc thất bại');

  // Tổng kết công việc của tôi
  static Future<Map<String, dynamic>> getMyTaskStats() =>
      _goi('GET', '/tasks/me/stats', loiMacDinh: 'Không tải được thống kê');

  // Gửi ảnh sau khi sửa (chụp bằng camera tại chỗ) + vị trí GPS lúc chụp
  // Lỗi TOO_FAR: data.distance_m = khoảng cách tới sự cố
  static Future<Map<String, dynamic>> completeTask(
    String id, {
    required List<String> imagePaths,
    required double latitude,
    required double longitude,
    double? accuracy,
    String note = '',
    Map<String, dynamic>? aiResult, // [PHIÊN 22] kết quả AI trên điện thoại cho ảnh đầu tiên
  }) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/tasks/$id/complete'));
      request.headers.addAll(await _headers(json: false));
      request.fields['latitude'] = latitude.toString();
      request.fields['longitude'] = longitude.toString();
      if (accuracy != null) request.fields['accuracy'] = accuracy.toStringAsFixed(1);
      request.fields['note'] = note;
      if (aiResult != null) request.fields['ai_result'] = jsonEncode(aiResult);
      for (final p in imagePaths) {
        request.files.add(await http.MultipartFile.fromPath(
          'images',
          p,
          contentType: MediaType('image', 'jpeg'),
        ));
      }
      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      _checkAuth(response);
      final data = _decode(response);
      return {
        'success': response.statusCode == 200,
        'status': response.statusCode,
        'message': _message(data, 'Gửi nghiệm thu thất bại'),
        'code': data is Map ? data['code'] : null,
        'data': data,
      };
    } catch (_) {
      return {'success': false, 'status': 0, 'message': 'Gửi ảnh thất bại (mạng chậm), thử lại'};
    }
  }

  // ----- Kiểm duyệt viên: nghiệm thu -----

  // result: 'pass' | 'fail' (fail bắt buộc lý do)
  static Future<Map<String, dynamic>> verifyIncident(String id, String result, {String reason = ''}) =>
      _postAdmin('/incidents/admin/$id/verify', {'result': result, 'reason': reason},
          'Nghiệm thu thất bại');

  // Lý do từ chối chuẩn: { reasons: [{code, label, counted}], strike_limit }
  static Future<Map<String, dynamic>> getRejectReasons() =>
      _goi('GET', '/reports/reject-reasons', loiMacDinh: 'Không tải được lý do');

  // ----- Kiểm duyệt viên: điều phối -----

  static Future<Map<String, dynamic>> revokeIncident(String id, String reason) =>
      _postAdmin('/incidents/admin/$id/revoke', {'reason': reason}, 'Thu hồi thất bại');

  static Future<Map<String, dynamic>> assignIncident(String id, String userId) =>
      _postAdmin('/incidents/admin/$id/assign', {'user_id': userId}, 'Giao việc thất bại');

  // Nhân viên hiện trường + khối lượng việc. null = lỗi
  static Future<List<dynamic>?> getFieldOfficers() async {
    final kq = await _goi('GET', '/users/field-officers');
    return kq['success'] == true && kq['data'] is List ? kq['data'] as List : null;
  }

  // ----- Ban quản lý: vi phạm, khóa quyền gửi báo cáo -----

  static Future<Map<String, dynamic>> getUserViolations(String userId) =>
      _goi('GET', '/users/$userId/violations', loiMacDinh: 'Không tải được lịch sử vi phạm');

  static Future<Map<String, dynamic>> revokeViolation(String violationId, String reason) =>
      _goi('POST', '/users/violations/$violationId/revoke',
          body: {'reason': reason}, loiMacDinh: 'Thu hồi vi phạm thất bại');

  // [PHIÊN 25] Ban quản lý soát kiểm duyệt viên: nhật ký từ chối / ghi vi phạm trong kỳ đang xem
  // from / to: mốc ISO lấy từ period của Dashboard
  static Future<Map<String, dynamic>> getModeratorLog(String id, {String? from, String? to}) {
    final q = [
      if (from != null) 'from=${Uri.encodeQueryComponent(from)}',
      if (to != null) 'to=${Uri.encodeQueryComponent(to)}',
    ].join('&');
    return _goi('GET', '/dashboard/moderators/$id${q.isEmpty ? '' : '?$q'}',
        loiMacDinh: 'Không tải được nhật ký kiểm duyệt');
  }

  static Future<Map<String, dynamic>> warnModerator(String id, String reason) =>
      _goi('POST', '/dashboard/moderators/$id/warn',
          body: {'reason': reason}, loiMacDinh: 'Gửi cảnh cáo thất bại');

  static Future<Map<String, dynamic>> unlockReport(String userId, String reason) =>
      _goi('POST', '/users/$userId/unlock-report',
          body: {'reason': reason}, loiMacDinh: 'Mở khóa thất bại');
}
