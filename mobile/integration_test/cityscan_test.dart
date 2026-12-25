// KIỂM THỬ TỰ ĐỘNG GIAO DIỆN: đăng nhập và gửi báo cáo (Flutter integration_test)
// Chạy trên máy ảo Android của GitHub, xem .github/workflows/kiem-thu-giao-dien.yml
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile/config.dart';
import 'package:mobile/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

const taiKhoan = 'nguoidan_test';
const matKhau = 'Test@123';

// Thay thư viện ảnh của điện thoại: luôn trả về ảnh ổ gà mẫu
class ThuVienAnhMau extends ImagePickerPlatform {
  ThuVienAnhMau(this.duongDan);
  final String duongDan;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile(duongDan);
}

// App có hiệu ứng chạy liên tục nên không dùng pumpAndSettle, chờ tới khi thấy phần tử
Future<void> cho(WidgetTester t, Finder f, {int giay = 30}) async {
  final het = DateTime.now().add(Duration(seconds: giay));
  while (f.evaluate().isEmpty) {
    if (DateTime.now().isAfter(het)) fail('Không thấy $f sau $giay giây');
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> nghi(WidgetTester t, [int ms = 800]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> bam(WidgetTester t, Finder f, {int giay = 30}) async {
  await cho(t, f, giay: giay);
  await t.ensureVisible(f.first);
  await nghi(t, 500);
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 100));
}

// Nhờ máy ngoài chụp màn hình máy ảo (kiem_thu/chup.py). Chụp không được thì bỏ qua
Future<void> chup(WidgetTester t, String ten) async {
  try {
    await http.get(Uri.parse('http://10.0.2.2:3999/$ten')).timeout(const Duration(seconds: 15));
  } catch (_) {}
}

Finder get nutDangNhap => find.widgetWithText(ElevatedButton, 'Đăng nhập');
Finder oNhap(String nhan) => find.widgetWithText(TextField, nhan);
Finder tab(String ten) => find.descendant(of: find.byType(NavigationBar), matching: find.text(ten));

// Mở app như máy chưa đăng nhập, đã xem hướng dẫn
Future<void> moApp(WidgetTester t) async {
  final luu = await SharedPreferences.getInstance();
  await luu.clear();
  await luu.setBool('da_xem_huong_dan_v1', true);
  await app.main();
  await t.pump();
  await cho(t, nutDangNhap, giay: 60);
  await nghi(t);
}

Future<void> dangNhap(WidgetTester t, String ten, String mk) async {
  await t.enterText(oNhap('Tên đăng nhập, email hoặc SĐT'), ten);
  await t.pump();
  await t.enterText(oNhap('Mật khẩu'), mk);
  await t.pump();
  FocusManager.instance.primaryFocus?.unfocus();
  await nghi(t);
  await bam(t, nutDangNhap);
}

int _soLoi = 0;

void kichBan(String ten, Future<void> Function(WidgetTester t) noiDung) {
  testWidgets(ten, (t) async {
    // Ảnh nền bản đồ tải không được thì không tính là lỗi giao diện
    final goc = FlutterError.onError;
    FlutterError.onError = (loi) {
      if (loi.library == 'image resource service') return;
      goc?.call(loi);
    };
    try {
      await noiDung(t);
    } catch (_) {
      await chup(t, 'loi_${++_soLoi}');
      rethrow;
    } finally {
      FlutterError.onError = goc;
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  kichBan('Đăng nhập khi để trống thông tin', (t) async {
    await moApp(t);
    await bam(t, nutDangNhap);
    await cho(t, find.text('Vui lòng nhập tên đăng nhập và mật khẩu'), giay: 3);
    await nghi(t, 500);
    await chup(t, '01_de_trong');
  });

  kichBan('Đăng nhập sai mật khẩu', (t) async {
    await moApp(t);
    await dangNhap(t, taiKhoan, 'saimatkhau');
    await cho(t, find.text('Sai tên đăng nhập hoặc mật khẩu'), giay: 20);
    await nghi(t, 500);
    await chup(t, '02_sai_mat_khau');
    expect(find.byType(NavigationBar), findsNothing);
  });

  kichBan('Đăng nhập đúng tài khoản', (t) async {
    await moApp(t);
    await dangNhap(t, taiKhoan, matKhau);
    await cho(t, find.text('Bản đồ sự cố'));
    for (final ten in ['Bản đồ', 'Báo cáo', 'Thông báo', 'Lịch sử', 'Tài khoản']) {
      expect(tab(ten), findsWidgets);
    }
    await nghi(t, 2000);
    await chup(t, '03_dang_nhap_dung');
  });

  kichBan('Gửi báo cáo khi thiếu ảnh', (t) async {
    await moApp(t);
    await dangNhap(t, taiKhoan, matKhau);
    await bam(t, tab('Báo cáo'));
    await bam(t, find.text('Gửi phản ánh'));
    await cho(t, find.text('Thêm ảnh hiện trường để gửi báo cáo'), giay: 4);
    await nghi(t, 500);
    await chup(t, '04_thieu_anh');
  });

  kichBan('Gửi báo cáo ổ gà đủ thông tin', (t) async {
    final anh = await http.get(Uri.parse('${AppConfig.serverUrl}/uploads/anh_mau_oga.jpg'));
    expect(anh.statusCode, 200);
    final file = File('${Directory.systemTemp.path}/anh_mau_oga.jpg');
    await file.writeAsBytes(anh.bodyBytes);
    ImagePickerPlatform.instance = ThuVienAnhMau(file.path);

    await moApp(t);
    await dangNhap(t, taiKhoan, matKhau);
    await bam(t, tab('Báo cáo'));

    // Bước 1, 2: chọn ảnh, AI trên máy nhận ra ổ gà và điền sẵn loại
    await bam(t, find.text('Thư viện'));
    await cho(t, find.text('AI nhận ra: Ổ gà'), giay: 120);
    await nghi(t);
    await chup(t, '05_ai_nhan_ra_o_ga');

    // Bước 3: trả lời câu hỏi mức độ
    await bam(t, find.text('Giữa làn xe chạy'));

    // Bước 4: vị trí tự lấy từ GPS
    await cho(t, find.textContaining(RegExp(r'^\d+\.\d{6}, \d+\.\d{6}$')), giay: 60);

    // Bước 5: mô tả và gửi
    final moTa = oNhap('Mô tả (không bắt buộc)');
    await t.ensureVisible(moTa);
    await t.enterText(moTa, 'Ổ gà lớn giữa làn xe chạy');
    FocusManager.instance.primaryFocus?.unfocus();
    await nghi(t);
    await chup(t, '06_dien_du_thong_tin');
    await bam(t, find.text('Gửi phản ánh'));
    await cho(t, find.text('Đã gửi báo cáo'), giay: 60);
    await nghi(t, 1200);
    await chup(t, '07_gui_thanh_cong');

    // Báo cáo vừa gửi có trong Lịch sử
    await bam(t, find.text('Xem lịch sử'));
    await cho(t, find.text('báo cáo bạn đã gửi'));
    expect(find.text('Bạn chưa gửi báo cáo nào'), findsNothing);
    await nghi(t, 1500);
    await chup(t, '08_lich_su');
  });
}
