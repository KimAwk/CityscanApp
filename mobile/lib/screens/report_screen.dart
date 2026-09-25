import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart' as fp;
import 'package:geolocator/geolocator.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import 'admin_screen.dart';
import 'map_screen.dart';


class ReportScreen extends StatefulWidget {
  final String userId;
  const ReportScreen({super.key, required this.userId});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  String _selectedCategory = 'pothole';
  File? _image;
  double? _latitude;
  double? _longitude;
  bool _loading = false;
  String _message = '';

  final Map<String, String> _categories = {
    'pothole': 'Ổ gà',
    'flood': 'Ngập nước',
    'landslide': 'Sụt lở',
    'fallen_tree': 'Cây đổ',
    'other': 'Khác',
  };

  // Lấy ảnh từ camera hoặc thư viện
  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked != null) {
      setState(() => _image = File(picked.path));
    }
  }

  // Chọn ảnh từ file manager (bất kỳ thư mục nào trong thiết bị)
  Future<void> _pickFromFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
    );
    if (result != null && result.files.single.path != null) {
      setState(() => _image = File(result.files.single.path!));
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
            ListTile(
              leading: const Icon(Icons.folder),
              title: const Text('Chọn từ file'),
              onTap: () {
                Navigator.pop(context);
                _pickFromFiles();
              },
            ),
          ],
        ),
      ),
    );
  }

  // Lấy vị trí GPS
  Future<void> _getLocation() async {
    setState(() => _message = 'Đang lấy vị trí...');
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() => _message = 'Vui lòng bật GPS');
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    final pos = await Geolocator.getCurrentPosition();
    setState(() {
      _latitude = pos.latitude;
      _longitude = pos.longitude;
      _message = 'Đã lấy vị trí: $_latitude, $_longitude';
    });
  }

  // Gửi phản ánh
  Future<void> _submit() async {
    if (_image == null) {
      setState(() => _message = 'Vui lòng thêm ảnh');
      return;
    }
    if (_latitude == null || _longitude == null) {
      setState(() => _message = 'Vui lòng lấy vị trí GPS');
      return;
    }

    setState(() { _loading = true; _message = ''; });

    final result = await ApiService.createReport(
      categoryCode: _selectedCategory,
      description: _descriptionController.text.trim(),
      latitude: _latitude!,
      longitude: _longitude!,
      addressText: _addressController.text.trim(),
      userId: widget.userId,
      imagePath: _image!.path,
    );

    setState(() {
      _loading = false;
      _message = result['success']
          ? '✅ Gửi phản ánh thành công!'
          : '❌ ${result['message']}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gửi phản ánh'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.map),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MapScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.admin_panel_settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Loại vấn đề:', style: TextStyle(fontWeight: FontWeight.bold)),
            DropdownButton<String>(
              value: _selectedCategory,
              isExpanded: true,
              items: _categories.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedCategory = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(labelText: 'Mô tả', border: OutlineInputBorder()),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addressController,
              decoration: const InputDecoration(labelText: 'Địa chỉ', border: OutlineInputBorder()),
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
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _getLocation,
              icon: const Icon(Icons.location_on),
              label: const Text('Lấy vị trí GPS'),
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