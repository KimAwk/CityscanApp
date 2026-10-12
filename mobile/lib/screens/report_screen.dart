import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../services/api_service.dart';
import '../services/address_service.dart';
import 'location_picker_screen.dart';
import '../app_constants.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../guide_content.dart';

// [PHIÊN 4] Câu hỏi theo từng loại sự cố
// Mã (bên trái) gửi lên server, PHẢI khớp với MUC_GOC trong backend/src/services/severityService.js
class _CauHoi {
  final String hoi;
  final Map<String, String> luaChon; // mã -> chữ hiển thị
  const _CauHoi(this.hoi, this.luaChon);
}

const Map<String, _CauHoi> _cacCauHoi = {
  'pothole': _CauHoi('Ổ gà nằm ở đâu?', {
    'le': 'Sát lề',
    'giua_lan': 'Giữa làn xe chạy',
  }),
  'flood': _CauHoi('Nước ngập tới đâu?', {
    'mat_ca': 'Mắt cá chân',
    'nua_banh': 'Nửa bánh xe máy',
    'yen_xe': 'Yên xe trở lên',
  }),
  'landslide': _CauHoi('Có chắn đường không?', {
    'khong_chan': 'Không chắn',
    'mot_phan': 'Chắn một phần',
    'chan_het': 'Chắn hết đường',
  }),
  'fallen_tree': _CauHoi('Cây đổ thế nào?', {
    'khong_chan': 'Không chắn đường',
    'chan_duong': 'Chắn đường',
    'vuong_dien': 'Vướng dây điện',
  }),
};

// Tab "Báo cáo" trong màn khung chính: gửi phản ánh
class ReportScreen extends StatefulWidget {
  // [PHIÊN 10] Gửi thành công thì báo cho màn khung để chuyển sang tab Lịch sử
  final VoidCallback? onDaGui;
  const ReportScreen({super.key, this.onDaGui});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _descriptionController = TextEditingController();
  String _selectedCategory = 'pothole';
  File? _image;
  double? _latitude;
  double? _longitude;
  String _diaChi = '';          // [PHIÊN 3.5] tên địa chỉ, tự điền từ GPS hoặc bản đồ
  String? _traLoi;              // [PHIÊN 4] mã câu trả lời đang chọn
  bool _dangLayViTri = false;
  bool _loading = false;
  String _message = '';

  final Map<String, String> _categories = {
    'pothole': 'Ổ gà',
    'flood': 'Ngập nước',
    'landslide': 'Sụt lở',
    'fallen_tree': 'Cây đổ',
    'other': 'Khác',
  };

  @override
  void initState() {
    super.initState();
    // [PHIÊN 3.5] Mở màn hình là tự lấy GPS luôn
    // [PHIÊN 10] Xin quyền thông báo + bật cảnh báo đi đường đã chuyển sang màn khung (home_screen)
    WidgetsBinding.instance.addPostFrameCallback((_) => _getLocation());
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  // Lấy ảnh từ camera hoặc thư viện
  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked != null) {
      setState(() => _image = File(picked.path));
    }
  }

  // Menu chọn nguồn ảnh
  void _showImageSourceMenu() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Chụp ảnh'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Chọn từ thư viện'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  // Lấy vị trí GPS, rồi tự đổi ra tên địa chỉ
  Future<void> _getLocation() async {
    setState(() {
      _dangLayViTri = true;
      _message = '';
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _message = 'GPS đang tắt. Bật GPS hoặc chọn vị trí trên bản đồ';
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _message = 'Chưa cấp quyền vị trí. Bạn có thể chọn vị trí trên bản đồ';
        return;
      }

      final pos = await Geolocator.getCurrentPosition();
      final ten = await AddressService.timTenDiaChi(
        LatLng(pos.latitude, pos.longitude),
      );
      _latitude = pos.latitude;
      _longitude = pos.longitude;
      _diaChi = ten ?? '';
      // [PHIÊN 7] Gửi vị trí lên server để nhận cảnh báo sự cố nguy hiểm ở gần (không chờ)
      ApiService.updateMyLocation(pos.latitude, pos.longitude);
    } catch (e) {
      _message = 'Không lấy được GPS. Bạn có thể chọn vị trí trên bản đồ';
    } finally {
      // Cập nhật giao diện 1 lần cho mọi trường hợp ở trên
      if (mounted) setState(() => _dangLayViTri = false);
    }
  }

  // [PHIÊN 3.5] Mở bản đồ để chọn / chỉnh vị trí
  Future<void> _chonTrenBanDo() async {
    final ketQua = await Navigator.push<ViTriDaChon>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          viTriBanDau: (_latitude != null && _longitude != null)
              ? LatLng(_latitude!, _longitude!)
              : null,
          diaChiBanDau: _diaChi,
        ),
      ),
    );
    if (ketQua == null) return; // bấm back thì giữ nguyên

    setState(() {
      _latitude = ketQua.toaDo.latitude;
      _longitude = ketQua.toaDo.longitude;
      _diaChi = ketQua.diaChi;
      _message = '';
    });
  }

  // Gửi phản ánh
  Future<void> _submit() async {
    if (_image == null) {
      setState(() => _message = 'Vui lòng thêm ảnh');
      return;
    }
    final cauHoi = _cacCauHoi[_selectedCategory];
    if (cauHoi != null && _traLoi == null) {
      setState(() => _message = 'Vui lòng trả lời: ${cauHoi.hoi}');
      return;
    }
    if (_latitude == null || _longitude == null) {
      setState(() => _message = 'Vui lòng chọn vị trí sự cố');
      return;
    }

    setState(() {
      _loading = true;
      _message = '';
    });

    final result = await ApiService.createReport(
      categoryCode: _selectedCategory,
      description: _descriptionController.text.trim(),
      latitude: _latitude!,
      longitude: _longitude!,
      addressText: _diaChi,
      imagePath: _image!.path,
      answer: _traLoi,
    );
    if (!mounted) return;

    if (result['success'] == true) {
      // [PHIÊN 10] Xóa form để lần sau gửi báo cáo mới, rồi chuyển sang tab Lịch sử
      setState(() {
        _loading = false;
        _message = '';
        _image = null;
        _traLoi = null;
        _descriptionController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Gửi phản ánh thành công!')),
      );
      widget.onDaGui?.call();
      return;
    }
    setState(() {
      _loading = false;
      _message = '❌ ${result['message']}';
    });
  }

  // [PHIÊN 4] Câu hỏi theo loại: bấm chọn 1 trong các lựa chọn
  Widget _khungCauHoi() {
    final cauHoi = _cacCauHoi[_selectedCategory];
    if (cauHoi == null) return const SizedBox.shrink(); // loại "Khác" không hỏi

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(cauHoi.hoi, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: cauHoi.luaChon.entries.map((e) {
            return ChoiceChip(
              label: Text(e.value),
              selected: _traLoi == e.key,
              onSelected: (_) => setState(() => _traLoi = e.key),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // [PHIÊN 3.5] Khung vị trí: tên địa chỉ + tọa độ + 2 cách chọn
  Widget _khungViTri() {
    final coViTri = _latitude != null && _longitude != null;

    Widget noiDung;
    if (_dangLayViTri) {
      noiDung = const Text('Đang lấy vị trí...');
    } else if (!coViTri) {
      noiDung = const Text('Chưa có vị trí', style: TextStyle(color: Colors.grey));
    } else {
      noiDung = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _diaChi.isNotEmpty ? _diaChi : 'Không đọc được tên địa chỉ',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.location_on, color: coViTri ? Colors.red : Colors.grey),
                const SizedBox(width: 8),
                Expanded(child: noiDung),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _dangLayViTri ? null : _getLocation,
                    icon: const Icon(Icons.my_location, size: 18),
                    label: const Text('GPS hiện tại'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _chonTrenBanDo,
                    icon: const Icon(Icons.edit_location_alt, size: 18),
                    label: Text(coViTri ? 'Chỉnh trên bản đồ' : 'Chọn trên bản đồ'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // [PHIÊN 10] Chuông, lịch sử, bản đồ, đăng xuất đã chuyển xuống thanh tab dưới
      appBar: AppBar(
        title: const Text('Gửi báo cáo'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: const [HelpButton(manHinh: 'bao_cao')], // [PHIÊN 11]
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // [PHIÊN 11] Dấu ? cạnh tiêu đề: xem mỗi loại vấn đề gồm những gì
            Row(
              children: [
                const Text('Loại vấn đề:', style: TextStyle(fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.help_outline, size: 20, color: Colors.blue),
                  tooltip: 'Các loại vấn đề là gì?',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => hienMoTaLoai(context),
                ),
              ],
            ),
            // [PHIÊN 11] DropdownMenu luôn mở danh sách BÊN DƯỚI ô chọn
            // (DropdownButton cũ dời bảng lên cho mục đang chọn đè lên ô, che mất tiêu đề)
            DropdownMenu<String>(
              initialSelection: _selectedCategory,
              expandedInsets: EdgeInsets.zero, // rộng hết chiều ngang
              requestFocusOnTap: false,        // bấm là mở danh sách, không bật bàn phím
              leadingIcon: Icon(
                kCategoryIcons[_selectedCategory] ?? Icons.report,
                color: Colors.blueGrey,
              ),
              dropdownMenuEntries: _categories.entries
                  .map((e) => DropdownMenuEntry<String>(
                        value: e.key,
                        label: e.value,
                        leadingIcon: Icon(
                          kCategoryIcons[e.key] ?? Icons.report,
                          color: Colors.blueGrey,
                        ),
                      ))
                  .toList(),
              onSelected: (v) {
                if (v == null) return;
                setState(() {
                  _selectedCategory = v;
                  _traLoi = null; // loại khác thì câu hỏi khác, phải chọn lại
                });
              },
            ),
            const SizedBox(height: 8),
            // [PHIÊN 11] Mô tả ngắn loại đang chọn (đặc biệt "Khác" để biết gồm những gì)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, size: 18, color: Colors.blue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      kMoTaLoai[_selectedCategory] ?? '',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _khungCauHoi(),
            const Text('Vị trí sự cố:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            _khungViTri(),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Mô tả',
                hintText: 'VD: ổ gà sát lề phải, trước hẻm 364/5',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            _image == null
                ? const Text('Chưa có ảnh')
                : Image.file(_image!, height: 150),
            ElevatedButton.icon(
              onPressed: _showImageSourceMenu,
              icon: const Icon(Icons.add_a_photo),
              label: const Text('Thêm ảnh'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Gửi phản ánh'),
              ),
            ),
            const SizedBox(height: 12),
            Text(_message, style: const TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }
}