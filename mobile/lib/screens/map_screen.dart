import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../config.dart';
import '../services/api_service.dart';
import 'package:geocoding/geocoding.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  List<dynamic> _reports = [];
  bool _loading = true;
  final MapController _mapController = MapController();

  final Map<String, String> _categoryNames = {
    'pothole': 'Ổ gà',
    'flood': 'Ngập nước',
    'landslide': 'Sụt lở',
    'fallen_tree': 'Cây đổ',
    'other': 'Khác',
  };

    // Tên hiển thị của trạng thái sự cố
  final Map<String, String> _statusNames = {
    'approved': 'Đang chờ xử lý',
    'resolved': 'Đã xử lý',
  };

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() => _loading = true);
    final reports = await ApiService.getMapReports();
    setState(() {
      _reports = reports;
      _loading = false;
    });
  }

  // Khi bấm vào pin, hiện thông tin phản ánh
  void _showReportInfo(dynamic report) {
    final imageUrl = report['image_url'] != null
        ? AppConfig.imageUrl(report['image_url'])
        : null;
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _categoryNames[report['category_code']] ?? report['category_code'],
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            // [PHIÊN 3] Số lượt báo + trạng thái
            Row(
              children: [
                const Icon(Icons.people, size: 18, color: Colors.grey),
                const SizedBox(width: 4),
                Text('${report['report_count'] ?? 0} lượt báo cáo'),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: report['status'] == 'resolved'
                        ? Colors.green.shade100
                        : Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _statusNames[report['status']] ?? 'Đang chờ xử lý',
                    style: TextStyle(
                      fontSize: 13,
                      color: report['status'] == 'resolved'
                          ? Colors.green.shade800
                          : Colors.orange.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Mô tả: ${report['description'] ?? ''}'),
            const SizedBox(height: 8),
            if (imageUrl != null)
              Image.network(imageUrl, height: 150,
                errorBuilder: (c, e, s) => const Text('Không tải được ảnh')),
          ],
        ),
      ),
    );
  }
  
  

    // Phóng to / thu nhỏ 1 mức, giữ nguyên tâm bản đồ
  void _zoom(double mucThayDoi) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + mucThayDoi);
  }

    @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bản đồ phản ánh'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadReports),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: const MapOptions(
              // Trung tâm TP.HCM
              initialCenter: LatLng(10.7769, 106.7009),
              initialZoom: 12,
            ),
            children: [
              // Lớp ảnh nền bản đồ
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                userAgentPackageName: 'vn.edu.vlu.cityscan',
              ),
              // Lớp các pin sự cố
              MarkerLayer(
                markers: _reports.map((r) {
                  return Marker(
                    point: LatLng(
                      (r['latitude'] as num).toDouble(),
                      (r['longitude'] as num).toDouble(),
                    ),
                    width: 40,
                    height: 40,
                    child: GestureDetector(
                      onTap: () => _showReportInfo(r),
                      // Pin + huy hiệu số lượt báo (từ 2 lượt trở lên)
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Colors.red,
                            size: 40,
                          ),
                          if ((r['report_count'] ?? 0) >= 2)
                            Positioned(
                              right: 0,
                              top: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Colors.blue,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '${r['report_count']}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),

          // Nút phóng to / thu nhỏ
          Positioned(
            right: 16,
            bottom: 24,
            child: Column(
              children: [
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

          // Vòng xoay khi đang tải, hiện ĐÈ lên bản đồ
          if (_loading) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
