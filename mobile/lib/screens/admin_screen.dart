import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../app_navigator.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import 'admin_users_screen.dart';
import 'incident_detail_screen.dart';
import 'map_screen.dart';

// Màn chính của tài khoản admin: duyệt theo SỰ CỐ
// Tab 1: sự cố chờ duyệt (backend đã sắp theo ưu tiên)
// Tab 2: sự cố đã duyệt, đang chờ xử lý
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  List<dynamic>? _choDuyet; // null = đang tải
  List<dynamic>? _dangXuLy;

  @override
  void initState() {
    super.initState();
    _taiLai();
  }

  // Tải cả 2 tab cùng lúc
  Future<void> _taiLai() async {
    setState(() {
      _choDuyet = null;
      _dangXuLy = null;
    });
    final ketQua = await Future.wait([
      ApiService.getAdminIncidents('pending'),
      ApiService.getAdminIncidents('approved'),
    ]);
    if (!mounted) return;

    if (ketQua[0] == null || ketQua[1] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không tải được danh sách, thử lại sau')),
      );
    }
    setState(() {
      _choDuyet = ketQua[0] ?? [];
      _dangXuLy = ketQua[1] ?? [];
    });
  }

  // Mở chi tiết, quay lại thì tải lại danh sách (vì có thể vừa duyệt/từ chối)
  Future<void> _moChiTiet(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => IncidentDetailScreen(incidentId: id)),
    );
    if (mounted) _taiLai();
  }

  String _dem(List<dynamic>? ds) =>
      (ds == null || ds.isEmpty) ? '' : ' (${ds.length})';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Duyệt sự cố'),
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              icon: const Icon(Icons.map),
              tooltip: 'Bản đồ',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MapScreen()),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.manage_accounts),
              tooltip: 'Quản lý tài khoản',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminUsersScreen()),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
              onPressed: _taiLai,
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Đăng xuất',
              onPressed: () => AppNavigator.logout(),
            ),
          ],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Chờ duyệt${_dem(_choDuyet)}'),
              Tab(text: 'Đang chờ xử lý${_dem(_dangXuLy)}'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _danhSach(_choDuyet, 'Không có sự cố chờ duyệt'),
            _danhSach(_dangXuLy, 'Không có sự cố đang chờ xử lý'),
          ],
        ),
      ),
    );
  }

  Widget _danhSach(List<dynamic>? ds, String khiTrong) {
    if (ds == null) return const Center(child: CircularProgressIndicator());

    // Kéo xuống để tải lại
    return RefreshIndicator(
      onRefresh: _taiLai,
      child: ds.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 120),
                Center(child: Text(khiTrong)),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: ds.length,
              itemBuilder: (_, i) => _theSuCo(ds[i]),
            ),
    );
  }

  // 1 dòng sự cố: ảnh nhỏ, loại, mức độ, số người báo, địa chỉ
  Widget _theSuCo(dynamic s) {
    final imageUrl =
        s['image_url'] != null ? AppConfig.imageUrl(s['image_url']) : null;
    final int soMoi = s['pending_count'] ?? 0;
    final coBaoMoi = s['status'] == 'approved' && soMoi > 0;
    final String diaChi = s['address_text'] ?? '';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: InkWell(
        onTap: () => _moChiTiet(s['id']),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: imageUrl == null
                      ? Container(
                          color: Colors.grey.shade300,
                          child: const Icon(Icons.image_not_supported),
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, st) => Container(
                            color: Colors.grey.shade300,
                            child: const Icon(Icons.broken_image),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            kCategoryNames[s['category_code']] ?? s['category_code'],
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        SeverityChip(
                          severity: s['severity'],
                          aiSeverity: s['ai_severity'],
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${s['report_count']} người báo',
                        style: const TextStyle(color: Colors.grey)),
                    if (diaChi.isNotEmpty)
                      Text(
                        diaChi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    if (coBaoMoi)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '🔔 $soMoi báo cáo mới cần xem',
                          style: const TextStyle(
                            color: Colors.blue,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}