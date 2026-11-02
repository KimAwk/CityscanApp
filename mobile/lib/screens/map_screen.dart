import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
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
    final mau = daXuLy ? AppColors.chu3 : (kSeverityColors[_mucCua(s)] ?? AppColors.chu2);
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
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [
                  BoxShadow(color: Color(0x401C2630), blurRadius: 6, offset: Offset(0, 2)),
                ],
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
              child: Icon(Icons.check_circle, color: AppColors.tot, size: 16),
            ),
          if (soNguoi >= 2)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.nhua,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  '$soNguoi',
                  style: const TextStyle(
                      color: AppColors.vang, fontSize: 10, fontWeight: FontWeight.w800),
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
    final mau = kSeverityColors[nangNhat] ?? AppColors.chu2;

    return Container(
      decoration: BoxDecoration(
        color: mau,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x401C2630), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Center(
        child: Text(
          '${nhom.length}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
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

    // [PHIÊN 15] Bảng thông tin sự cố: ảnh lớn ở đầu, loại + mức, trạng thái, địa chỉ, phiếu còn/hết
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (imageUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.boThe),
                  child: Image.network(
                    imageUrl,
                    height: 190,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    cacheWidth: 1000, // [PHIÊN 10] đủ nét cho khung rộng hết màn hình, nhẹ hơn ảnh gốc
                    loadingBuilder: (c, child, tienDo) => tienDo == null
                        ? child
                        : Container(
                            height: 190,
                            color: AppColors.nen,
                            child: const Center(child: CircularProgressIndicator()),
                          ),
                    errorBuilder: (c, e, st) => Container(
                      height: 120,
                      color: AppColors.nen,
                      child: const Center(child: Text('Không tải được ảnh')),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  OBieuTuong(
                    kCategoryIcons[s['category_code']] ?? Icons.report,
                    kSeverityColors[_mucCua(s)] ?? AppColors.chu2,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      kCategoryNames[s['category_code']] ?? s['category_code'],
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: -0.3),
                    ),
                  ),
                  SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  NhanTrangThai(
                    daXuLy ? 'Đã xử lý' : 'Đang chờ xử lý',
                    daXuLy ? AppColors.tot : AppColors.cam,
                    icon: daXuLy ? Icons.task_alt_rounded : Icons.construction_rounded,
                  ),
                  NhanTrangThai('${s['report_count'] ?? 0} người báo', AppColors.chu2,
                      icon: Icons.people_alt_rounded),
                ],
              ),
              if (diaChi.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.place_outlined, size: 18, color: AppColors.chu2),
                    const SizedBox(width: 6),
                    Expanded(child: Text(diaChi, style: const TextStyle(color: AppColors.chu2))),
                  ],
                ),
              ],
              if (moTa.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(moTa),
              ],
              // [PHIÊN 8] Người dân xác nhận sự cố còn hay hết
              if (!daXuLy) ...[
                const SizedBox(height: 18),
                const Text('Bạn vừa đi qua đây? Sự cố này còn không?',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _xacNhan(s, 'still'),
                        icon: const Icon(Icons.report_problem_outlined, size: 18, color: AppColors.cam),
                        label: Text('Vẫn còn (${s['still_count'] ?? 0})'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _xacNhan(s, 'gone'),
                        icon: const Icon(Icons.check_circle_outline, size: 18, color: AppColors.tot),
                        label: Text('Đã hết (${s['gone_count'] ?? 0})'),
                      ),
                    ),
                  ],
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
      showDragHandle: true,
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
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Lọc sự cố trên bản đồ',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  const Text('Loại sự cố', style: TextStyle(fontWeight: FontWeight.w700)),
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
                  const Text('Mức độ', style: TextStyle(fontWeight: FontWeight.w700)),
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
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(backgroundColor: mau, radius: 5),
              const SizedBox(width: 7),
              Text(ten, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.vien),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...kSeverityLevels.map((m) => dong(kSeverityColors[m]!, kSeverityNames[m]!)),
            dong(AppColors.chu3, 'Đã xử lý'),
          ],
        ),
      ),
    );
  }

  // [PHIÊN 15] Nút tròn trắng trên bản đồ
  Widget _nutBanDo(IconData icon, String goiY, VoidCallback onTap, {Color mau = AppColors.chu}) =>
      Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: AppColors.vien)),
        child: IconButton(tooltip: goiY, onPressed: onTap, icon: Icon(icon, color: mau)),
      );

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
                          color: AppColors.xanh,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Color(0x551F5FD6), blurRadius: 8, spreadRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // Chú thích màu (góc dưới trái)
          Positioned(left: 12, bottom: 20, child: _chuThich()),

          // Nút vị trí của tôi + zoom (góc dưới phải)
          // [PHIÊN 15] Nút nền trắng gọn: vị trí của tôi riêng, phóng to / thu nhỏ chung 1 khối
          Positioned(
            right: 12,
            bottom: 20,
            child: Column(
              children: [
                _nutBanDo(Icons.my_location_rounded, 'Vị trí của tôi', () => _layViTriCuaToi(),
                    mau: AppColors.xanh),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.vien),
                  ),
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
              ],
            ),
          ),

          // Đang tải: vòng xoay đè lên bản đồ
          if (_loading) const Center(child: CircularProgressIndicator()),

          // Lọc hết thì báo, tránh tưởng bản đồ lỗi
          if (!_loading && _suCo.isNotEmpty && markers.isEmpty)
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: ActionChip(
                  avatar: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: const Text('Không có sự cố khớp bộ lọc · bỏ lọc'),
                  onPressed: () => setState(() {
                    _loaiHien.addAll(kCategoryNames.keys);
                    _mucHien.addAll([...kSeverityLevels, _chuaCoMuc]);
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }
}