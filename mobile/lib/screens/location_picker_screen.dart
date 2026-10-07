import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/address_service.dart';

// Kết quả trả về khi bấm "Chọn vị trí này": tọa độ + tên địa chỉ
class ViTriDaChon {
  final LatLng toaDo;
  final String diaChi;
  const ViTriDaChon(this.toaDo, this.diaChi);
}

// Màn chọn vị trí: pin cố định giữa màn hình
// - Gõ địa chỉ để bản đồ nhảy tới
// - Kéo bản đồ để chỉnh, tên địa chỉ dưới pin tự cập nhật
class LocationPickerScreen extends StatefulWidget {
  final LatLng? viTriBanDau;
  final String diaChiBanDau;
  final String tieuDe;   // [PHIÊN 9] dùng lại màn này để chọn địa chỉ nhà
  final String huongDan;

  const LocationPickerScreen({
    super.key,
    this.viTriBanDau,
    this.diaChiBanDau = '',
    this.tieuDe = 'Chọn vị trí sự cố',
    this.huongDan = 'Kéo bản đồ cho mũi pin chỉ đúng chỗ sự cố',
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  // Trung tâm TP.HCM, dùng khi chưa có GPS
  static const LatLng _macDinh = LatLng(10.7769, 106.7009);

  final MapController _mapController = MapController();
  final TextEditingController _diaChiController = TextEditingController();
  late LatLng _viTriPin;

  bool _dangTim = false;    // đang tìm tọa độ theo địa chỉ gõ vào
  bool _dangDocTen = false; // đang đọc tên địa chỉ dưới pin
  Timer? _henGio;           // hẹn giờ: dừng kéo một lúc mới đọc tên
  int _lanDoc = 0;          // đánh số mỗi lần đọc tên, chỉ nhận kết quả mới nhất

  @override
  void initState() {
    super.initState();
    _viTriPin = widget.viTriBanDau ?? _macDinh;
    _diaChiController.text = widget.diaChiBanDau;

    // Có vị trí mà chưa có tên thì đọc tên ngay khi màn hình hiện lên
    if (widget.diaChiBanDau.isEmpty && widget.viTriBanDau != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _docTenDiaChi());
    }
  }

  @override
  void dispose() {
    _henGio?.cancel();
    _diaChiController.dispose();
    super.dispose();
  }

  // Bản đồ vừa thay đổi (kéo, zoom, nhảy tới địa chỉ...)
  void _khiBanDoDoi(MapEvent event) {
    final tamMoi = _mapController.camera.center;
    if (tamMoi == _viTriPin) return; // tâm không đổi (VD: chỉ zoom bằng nút) thì bỏ qua
    setState(() => _viTriPin = tamMoi);

    // Chỉ khi NGƯỜI DÙNG kéo bản đồ mới đọc lại tên.
    // Bản đồ tự nhảy do tìm địa chỉ thì giữ nguyên chữ người dùng đã gõ
    if (event.source != MapEventSource.mapController) _henDocTen();
  }

  // Đợi người dùng dừng kéo 0.8 giây rồi mới đọc tên (tránh gọi liên tục khi đang kéo)
  void _henDocTen() {
    _henGio?.cancel();
    _henGio = Timer(const Duration(milliseconds: 800), _docTenDiaChi);
  }

  // Tọa độ dưới pin -> tên địa chỉ, điền vào ô trên cùng
  Future<void> _docTenDiaChi() async {
    final lanNay = ++_lanDoc;
    setState(() => _dangDocTen = true);

    final ten = await AddressService.timTenDiaChi(_viTriPin);
    if (!mounted || lanNay != _lanDoc) return; // đã có lần đọc mới hơn thì bỏ kết quả cũ

    setState(() {
      _dangDocTen = false;
      if (ten != null) _diaChiController.text = ten;
    });
  }

  // Địa chỉ người dùng gõ -> tọa độ, đưa bản đồ tới đó
  Future<void> _timDiaChi() async {
    final diaChi = _diaChiController.text.trim();
    if (diaChi.isEmpty) return;
    FocusScope.of(context).unfocus(); // ẩn bàn phím

    // Hủy lần đọc tên đang chờ, để không ghi đè chữ vừa gõ
    _henGio?.cancel();
    _lanDoc++;
    setState(() {
      _dangTim = true;
      _dangDocTen = false;
    });

    final diem = await AddressService.timToaDo(diaChi);
    if (!mounted) return;
    setState(() => _dangTim = false);

    if (diem == null) {
      _bao('Không tìm thấy địa chỉ. Thử ghi rõ: số nhà, tên đường, quận/huyện');
      return;
    }
    _mapController.move(diem, 18); // zoom gần để dễ chỉnh tiếp
  }

  void _bao(String noiDung) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(noiDung)));
  }

  void _zoom(double mucThayDoi) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + mucThayDoi);
  }

  Widget _vongXoayNho() => const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tieuDe),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _viTriPin,
              initialZoom: 17,
              onMapEvent: _khiBanDoDoi,
              // Chạm vào đâu thì đưa chỗ đó về dưới pin rồi đọc tên
              onTap: (_, diem) {
                _mapController.move(diem, _mapController.camera.zoom);
                _henDocTen();
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                userAgentPackageName: 'vn.edu.vlu.cityscan',
              ),
            ],
          ),

          // Pin cố định giữa màn hình, không chặn thao tác kéo bản đồ
          const IgnorePointer(
            child: Center(
              child: Padding(
                // Đẩy pin lên để MŨI pin nằm đúng tâm màn hình
                padding: EdgeInsets.only(bottom: 48),
                child: Icon(Icons.location_on, color: Colors.red, size: 48),
              ),
            ),
          ),

          // Ô địa chỉ: gõ để tìm, hoặc tự hiện tên chỗ pin đang đứng
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Card(
              child: TextField(
                controller: _diaChiController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _timDiaChi(),
                decoration: InputDecoration(
                  hintText: 'Nhập địa chỉ, VD: 364/5 Phan Văn Trị, Gò Vấp',
                  prefixIcon: _dangDocTen
                      ? _vongXoayNho()
                      : const Icon(Icons.location_on_outlined),
                  suffixIcon: _dangTim
                      ? _vongXoayNho()
                      : IconButton(
                          icon: const Icon(Icons.search),
                          onPressed: _timDiaChi,
                        ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),

          // Nút phóng to / thu nhỏ
          Positioned(
            right: 16,
            top: 80,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'zoomIn',
                  onPressed: () => _zoom(1),
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'zoomOut',
                  onPressed: () => _zoom(-1),
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),

          // Khung tọa độ và nút bấm
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.huongDan,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_viTriPin.latitude.toStringAsFixed(6)}, '
                      '${_viTriPin.longitude.toStringAsFixed(6)}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (widget.viTriBanDau != null) ...[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                _mapController.move(widget.viTriBanDau!, 17);
                                _henDocTen();
                              },
                              icon: const Icon(Icons.my_location),
                              label: const Text('Về GPS'),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ElevatedButton(
                            // Đang đọc tên thì chờ xong mới cho chọn
                            onPressed: _dangDocTen
                                ? null
                                : () => Navigator.pop(
                                      context,
                                      ViTriDaChon(
                                        _viTriPin,
                                        _diaChiController.text.trim(),
                                      ),
                                    ),
                            child: const Text('Chọn vị trí này'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}