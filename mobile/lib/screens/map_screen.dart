import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../config.dart';
import '../services/api_service.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  List<dynamic> _reports = [];
  bool _loading = true;

  final Map<String, String> _categoryNames = {
    'pothole': 'Ổ gà',
    'flood': 'Ngập nước',
    'landslide': 'Sụt lở',
    'fallen_tree': 'Cây đổ',
    'other': 'Khác',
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : FlutterMap(
              options: const MapOptions(
                // Trung tâm TP.HCM
                initialCenter: LatLng(10.7769, 106.7009),
                initialZoom: 12,
              ),
              children: [
                // Lớp bản đồ OpenStreetMap
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.mobile',
                ),
                // Lớp các pin phản ánh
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
                        child: const Icon(
                          Icons.location_on,
                          color: Colors.red,
                          size: 40,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
    );
  }
}