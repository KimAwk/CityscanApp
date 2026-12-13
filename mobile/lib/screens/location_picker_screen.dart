import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart'; // [PHIÊN 23]
import '../services/address_service.dart';
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../widgets/lop_ban_do.dart'; // [PHIÊN 23]
import '../services/vi_tri.dart'; // [PHIÊN 23]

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
  bool _dangLayGps = false; // [PHIÊN 23] đang chờ GPS khi bấm "Về GPS"

  @override
  void initState() {
    super.initState();
    _viTriPin = widget.viTriBanDau ?? _macDinh;
    _diaChiController.text = widget.diaChiBanDau;

    // Có vị trí mà chưa có tên thì đọc tên ngay khi màn hình hiện lên
    if (widget.diaChiBanDau.isEmpty && widget.viTriBanDau != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _docTenDiaChi());
    }
    // [PHIÊN 23] Chưa có vị trí ban đầu thì tự đưa bản đồ tới chỗ người dùng đang đứng
    if (widget.viTriBanDau == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _veGps(hoiQuyen: false));
    }
  }

  // [PHIÊN 23] "Về GPS" = vị trí THẬT của điện thoại lúc bấm.
  // Trước đây nút này chỉ quay về vị trí ban đầu truyền vào màn hình, nên khi sửa địa chỉ nhà
  // nó quay về nhà đã lưu (VD chỗ đặt trên máy ảo) chứ không phải chỗ đang đứng
  Future<void> _veGps({bool hoiQuyen = true}) async {
    if (_dangLayGps) return;
    setState(() => _dangLayGps = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (hoiQuyen) _bao('GPS đang tắt. Bật Vị trí trên điện thoại rồi bấm lại');
        return;
      }
      var quyen = await Geolocator.checkPermission();
      if (quyen == LocationPermission.denied && hoiQuyen) {
        quyen = await Geolocator.requestPermission();
      }
      if (quyen == LocationPermission.denied || quyen == LocationPermission.deniedForever) {
        if (hoiQuyen) _bao('Chưa cấp quyền vị trí cho CityScan');
        return;
      }
      final p = await layViTriHienTai();
      if (!mounted) return;
      if (p == null) {
        if (hoiQuyen) _bao('Chưa bắt được GPS. Ra chỗ thoáng rồi thử lại');
        return;
      }
      _mapController.move(LatLng(p.latitude, p.longitude), 17);
      _henDocTen();
      if (hoiQuyen && await chiChoViTriGanDung()) {
        _bao('Đang dùng vị trí gần đúng nên có thể lệch. Bật "Dùng vị trí chính xác" cho CityScan');
      }
    } finally {
      if (mounted) setState(() => _dangLayGps = false);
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
    hienThongBaoNhanh(context, noiDung, loai: LoaiThongBao.canhBao); // [PHIÊN 16]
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
              lopNenBanDo(), // [PHIÊN 23] nền bản đồ dùng chung (widgets/lop_ban_do.dart)
              ghiNguonBanDo(), // ghi nguồn bản đồ theo điều khoản OSM / CARTO
            ],
          ),

          // Pin cố định giữa màn hình, không chặn thao tác kéo bản đồ
          const IgnorePointer(
            child: Center(
              child: Padding(
                // Đẩy pin lên để MŨI pin nằm đúng tâm màn hình
                padding: EdgeInsets.only(bottom: 48),
                // [PHIÊN 15] Pin nhựa đường viền vàng, cùng kiểu logo CityScan
                child: Icon(
                  Icons.location_on_rounded,
                  color: AppColors.nhua,
                  size: 52,
                  shadows: [Shadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3))],
                ),
              ),
            ),
          ),

          // Ô địa chỉ: gõ để tìm, hoặc tự hiện tên chỗ pin đang đứng
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.boO)),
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
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
          ),

          // Nút phóng to / thu nhỏ
          Positioned(
            right: 16,
            top: 80,
            // [PHIÊN 15] Gộp 2 nút vào một viên trắng
            child: Material(
              color: Colors.white,
              shape: const StadiumBorder(side: BorderSide(color: AppColors.vien)),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  IconButton(
                    tooltip: 'Phóng to',
                    onPressed: () => _zoom(1),
                    icon: const Icon(Icons.add_rounded),
                  ),
                  const SizedBox(width: 28, child: Divider()),
                  IconButton(
                    tooltip: 'Thu nhỏ',
                    onPressed: () => _zoom(-1),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                ],
              ),
            ),
          ),

          // Khung tọa độ và nút bấm
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.boBang - 6)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.huongDan,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_viTriPin.latitude.toStringAsFixed(6)}, '
                      '${_viTriPin.longitude.toStringAsFixed(6)}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.chu3),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        // [PHIÊN 23] Luôn có nút, lấy vị trí GPS thật lúc bấm
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _dangLayGps ? null : _veGps,
                            icon: _dangLayGps
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location),
                            label: const Text('Về GPS'),
                          ),
                        ),
                        const SizedBox(width: 8),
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