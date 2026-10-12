import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]

// Bản đồ sự cố cho mọi người dùng
// - Icon = loại sự cố, màu = mức độ (không chỉ dùng màu, để người mù màu vẫn đọc được)
// - Gom cụm theo lưới khi zoom xa, cụm lấy màu của sự cố nặng nhất bên trong
// - Vị trí của tôi, bộ lọc theo loại và mức
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const String _chuaCoMuc = 'none';

  final MapController _mapController = MapController();
  List<dynamic> _suCo = [];
  bool _loading = true;
  LatLng? _viTriCuaToi;

  // Mức zoom hiện tại (làm tròn). Đổi mức thì gom cụm lại theo ô lưới mới
  int _mucZoom = 12;

  // Bộ lọc: mặc định hiện tất cả
  final Set<String> _loaiHien = kCategoryNames.keys.toSet();
  final Set<String> _mucHien = {...kSeverityLevels, _chuaCoMuc};

  @override
  void initState() {
    super.initState();
    _taiSuCo();
    // Đã cấp quyền từ trước thì hiện luôn chấm vị trí, chưa thì không hỏi
    _layViTriCuaToi(diChuyenToi: false, hoiQuyen: false);
  }

  Future<void> _taiSuCo() async {
    setState(() => _loading = true);
    final ds = await ApiService.getMapReports();
    if (!mounted) return;
    setState(() {
      _suCo = ds;
      _loading = false;
    });
  }

  void _bao(String noiDung) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(noiDung)));
  }

  // Lấy vị trí hiện tại, hiện chấm xanh, có thể đưa bản đồ tới đó
  Future<void> _layViTriCuaToi({bool diChuyenToi = true, bool hoiQuyen = true}) async {
    try {
      var quyen = await Geolocator.checkPermission();
      if (quyen == LocationPermission.denied && hoiQuyen) {
        quyen = await Geolocator.requestPermission();
      }
      if (quyen == LocationPermission.denied ||
          quyen == LocationPermission.deniedForever) {
        if (hoiQuyen) _bao('Chưa cấp quyền vị trí');
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final diem = LatLng(pos.latitude, pos.longitude);
      setState(() => _viTriCuaToi = diem);
      ApiService.updateMyLocation(diem.latitude, diem.longitude); // [PHIÊN 7]
      if (diChuyenToi) _mapController.move(diem, 16);
    } catch (e) {
      if (hoiQuyen) _bao('Không lấy được vị trí');
    }
  }

  void _zoom(double mucThayDoi) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + mucThayDoi);
  }

  // Mức để tô màu: mức admin chốt, chưa có thì mức AI gợi ý
  String? _mucCua(dynamic s) => s['severity'] ?? s['ai_severity'];

  List<dynamic> get _suCoDaLoc => _suCo.where((s) {
        final muc = _mucCua(s) ?? _chuaCoMuc;
        return _loaiHien.contains(s['category_code']) && _mucHien.contains(muc);
      }).toList();

  bool get _dangLoc =>
      _loaiHien.length < kCategoryNames.length ||
      _mucHien.length < kSeverityLevels.length + 1;

  // ===== GOM CỤM THEO LƯỚI =====
  // Chia bản đồ thành các ô vuông khoảng 60 pixel ở mức zoom hiện tại.
  // Sự cố nằm chung 1 ô thì gộp thành 1 cụm. Từ zoom 16 trở lên thì không gom.
  List<List<dynamic>> _gomCum(List<dynamic> ds) {
    if (_mucZoom >= 16) return ds.map((s) => [s]).toList();

    // Ở mức zoom z, cả vòng 360 độ kinh tuyến rộng 256 * 2^z pixel
    // => 60 pixel ứng với bao nhiêu độ
    final doRongO = 360 / (256 * math.pow(2, _mucZoom)) * 60;

    final Map<String, List<dynamic>> cacO = {};
    for (final s in ds) {
      final lat = (s['latitude'] as num).toDouble();
      final lng = (s['longitude'] as num).toDouble();
      // Số thứ tự ô theo hàng và cột
      final khoa = '${(lat / doRongO).floor()}_${(lng / doRongO).floor()}';
      cacO.putIfAbsent(khoa, () => []).add(s);
    }
    return cacO.values.toList();
  }

  // ===== Pin 1 sự cố =====
  Widget _ghim(dynamic s) {
    final daXuLy = s['status'] == 'resolved';
    final mau = daXuLy ? Colors.grey : (kSeverityColors[_mucCua(s)] ?? Colors.blueGrey);
    final int soNguoi = s['report_count'] ?? 0;

    return GestureDetector(
      onTap: () => _hienThongTin(s),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: mau,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
              child: Icon(
                kCategoryIcons[s['category_code']] ?? Icons.report,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          if (daXuLy)
            const Positioned(
              right: 0,
              bottom: 0,
              child: Icon(Icons.check_circle, color: Colors.green, size: 16),
            ),
          if (soNguoi >= 2)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                child: Text(
                  '$soNguoi',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===== Cụm nhiều sự cố =====
  Widget _cum(List<dynamic> nhom) {
    // Màu cụm = màu sự cố NẶNG NHẤT bên trong (bỏ qua sự cố đã xử lý)
    String? nangNhat;
    for (final s in nhom) {
      if (s['status'] == 'resolved') continue;
      final muc = _mucCua(s);
      if (muc == null) continue;
      if (nangNhat == null ||
          kSeverityLevels.indexOf(muc) > kSeverityLevels.indexOf(nangNhat)) {
        nangNhat = muc;
      }
    }
    final mau = kSeverityColors[nangNhat] ?? Colors.blueGrey;

    return Container(
      decoration: BoxDecoration(
        color: mau,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
      child: Center(
        child: Text(
          '${nhom.length}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  // [PHIÊN 8] Gửi xác nhận "Vẫn còn" / "Đã hết"
  Future<void> _xacNhan(dynamic s, String giaTri) async {
    Navigator.pop(context); // đóng bảng thông tin
    final kq = await ApiService.voteIncident(s['id'], giaTri);
    if (!mounted) return;
    _bao(kq['message'] ?? '');
    if (kq['success'] == true) _taiSuCo(); // tải lại để thấy số phiếu mới
  }
  // ===== Bấm vào pin: hiện thông tin =====
  void _hienThongTin(dynamic s) {
    final imageUrl = s['image_url'] != null ? AppConfig.imageUrl(s['image_url']) : null;
    final daXuLy = s['status'] == 'resolved';
    final String moTa = s['description'] ?? '';
    final String diaChi = s['address_text'] ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(kCategoryIcons[s['category_code']] ?? Icons.report),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      kCategoryNames[s['category_code']] ?? s['category_code'],
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                  SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.people, size: 18, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text('${s['report_count'] ?? 0} lượt báo cáo'),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: daXuLy ? Colors.green.shade100 : Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      daXuLy ? 'Đã xử lý' : 'Đang chờ xử lý',
                      style: TextStyle(
                        fontSize: 13,
                        color: daXuLy ? Colors.green.shade800 : Colors.orange.shade800,
                      ),
                    ),
                  ),
                ],
              ),
                            // [PHIÊN 8] Người dân xác nhận sự cố còn hay hết
              if (!daXuLy) ...[
                const SizedBox(height: 12),
                const Text('Sự cố này còn không?',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _xacNhan(s, 'still'),
                        icon: const Icon(Icons.report_problem, size: 18),
                        label: Text('Vẫn còn (${s['still_count'] ?? 0})'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _xacNhan(s, 'gone'),
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: Text('Đã hết (${s['gone_count'] ?? 0})'),
                      ),
                    ),
                  ],
                ),
              ],
              if (diaChi.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on, size: 18, color: Colors.grey),
                    const SizedBox(width: 4),
                    Expanded(child: Text(diaChi)),
                  ],
                ),
              ],
              if (moTa.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Mô tả: $moTa'),
              ],
              if (imageUrl != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    imageUrl,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    cacheWidth: 1000, // [PHIÊN 10] đủ nét cho khung rộng hết màn hình, nhẹ hơn ảnh gốc
                    loadingBuilder: (c, child, tienDo) => tienDo == null
                        ? child
                        : const SizedBox(
                            height: 180,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                    errorBuilder: (c, e, st) => const Text('Không tải được ảnh'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ===== Bộ lọc =====
  void _moBoLoc() {
    showModalBottomSheet(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) {
          // Bật/tắt 1 lựa chọn: cập nhật cả bản đồ (setState) lẫn bảng lọc (setSheet)
          void doi(Set<String> tap, String giaTri) {
            setState(() {
              if (tap.contains(giaTri)) {
                tap.remove(giaTri);
              } else {
                tap.add(giaTri);
              }
            });
            setSheet(() {});
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Loại sự cố', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: kCategoryNames.entries.map((e) {
                      return FilterChip(
                        avatar: Icon(kCategoryIcons[e.key], size: 18),
                        label: Text(e.value),
                        selected: _loaiHien.contains(e.key),
                        onSelected: (_) => doi(_loaiHien, e.key),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text('Mức độ', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ...kSeverityLevels.map((m) => FilterChip(
                            avatar: CircleAvatar(backgroundColor: kSeverityColors[m], radius: 6),
                            label: Text(kSeverityNames[m]!),
                            selected: _mucHien.contains(m),
                            onSelected: (_) => doi(_mucHien, m),
                          )),
                      FilterChip(
                        label: const Text('Chưa có mức'),
                        selected: _mucHien.contains(_chuaCoMuc),
                        onSelected: (_) => doi(_mucHien, _chuaCoMuc),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _loaiHien.addAll(kCategoryNames.keys);
                          _mucHien.addAll([...kSeverityLevels, _chuaCoMuc]);
                        });
                        setSheet(() {});
                      },
                      child: const Text('Hiện tất cả'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===== Chú thích màu =====
  Widget _chuThich() {
    Widget dong(Color mau, String ten) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(backgroundColor: mau, radius: 5),
              const SizedBox(width: 6),
              Text(ten, style: const TextStyle(fontSize: 11)),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...kSeverityLevels.map((m) => dong(kSeverityColors[m]!, kSeverityNames[m]!)),
            dong(Colors.grey, 'Đã xử lý'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Gom cụm các sự cố sau khi lọc, mỗi nhóm thành 1 marker
    final markers = _gomCum(_suCoDaLoc).map((nhom) {
      // Tâm của nhóm = trung bình tọa độ các sự cố trong nhóm
      final lat = nhom
              .map((s) => (s['latitude'] as num).toDouble())
              .reduce((a, b) => a + b) /
          nhom.length;
      final lng = nhom
              .map((s) => (s['longitude'] as num).toDouble())
              .reduce((a, b) => a + b) /
          nhom.length;
      final tam = LatLng(lat, lng);

      return Marker(
        point: tam,
        width: 44,
        height: 44,
        child: nhom.length == 1
            ? _ghim(nhom.first)
            // Chạm vào cụm: zoom gần thêm 2 mức tại đó để các sự cố tách ra
            : GestureDetector(
                onTap: () => _mapController.move(tam, _mapController.camera.zoom + 2),
                child: _cum(nhom),
              ),
      );
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bản đồ sự cố'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_dangLoc ? Icons.filter_alt : Icons.filter_alt_outlined),
            tooltip: 'Bộ lọc',
            onPressed: _moBoLoc,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại',
            onPressed: _taiSuCo,
          ),
          const HelpButton(manHinh: 'ban_do'), // [PHIÊN 11]
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              // Trung tâm TP.HCM
              initialCenter: const LatLng(10.7769, 106.7009),
              initialZoom: 12,
              // Đổi mức zoom thì gom cụm lại theo ô lưới mới
              onMapEvent: (_) {
                final muc = _mapController.camera.zoom.round();
                if (muc != _mucZoom) setState(() => _mucZoom = muc);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                userAgentPackageName: 'vn.edu.vlu.cityscan',
              ),

              // Các sự cố (đã gom cụm ở trên)
              MarkerLayer(markers: markers),

              // Chấm xanh: vị trí của tôi (không gom cụm)
              if (_viTriCuaToi != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _viTriCuaToi!,
                      width: 22,
                      height: 22,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Color(0x552196F3), blurRadius: 8, spreadRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // Chú thích màu (góc dưới trái)
          Positioned(left: 8, bottom: 24, child: _chuThich()),

          // Nút vị trí của tôi + zoom (góc dưới phải)
          Positioned(
            right: 16,
            bottom: 24,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'mapMyLocation',
                  onPressed: () => _layViTriCuaToi(),
                  child: const Icon(Icons.my_location),
                ),
                const SizedBox(height: 16),
                FloatingActionButton.small(
                  heroTag: 'mapZoomIn',
                  onPressed: () => _zoom(1),
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'mapZoomOut',
                  onPressed: () => _zoom(-1),
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),

          // Đang tải: vòng xoay đè lên bản đồ
          if (_loading) const Center(child: CircularProgressIndicator()),

          // Lọc hết thì báo, tránh tưởng bản đồ lỗi
          if (!_loading && _suCo.isNotEmpty && markers.isEmpty)
            const Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Không có sự cố khớp bộ lọc'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}