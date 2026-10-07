import 'package:flutter/material.dart';
import '../services/api_service.dart';

// Danh sách thông báo của người dùng
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic>? _ds; // null = đang tải
  bool _loi = false;

  // Icon + màu theo loại thông báo
  static const Map<String, IconData> _icon = {
    'report_approved': Icons.check_circle,
    'report_rejected': Icons.cancel,
    'incident_resolved': Icons.build_circle,
    'danger_nearby': Icons.warning,
    'danger_near_home': Icons.home, // [PHIÊN 9]
  };
  static const Map<String, Color> _mau = {
    'report_approved': Colors.green,
    'report_rejected': Colors.red,
    'incident_resolved': Colors.blue,
    'danger_nearby': Colors.orange,
    'danger_near_home': Colors.deepOrange, // [PHIÊN 9]
  };

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final ds = await ApiService.getNotifications();
    if (!mounted) return;
    setState(() {
      _ds = ds ?? [];
      _loi = ds == null;
    });
    // Đã mở xem thì đánh dấu đọc hết trên server.
    // Lần xem này vẫn giữ nền xanh cho thông báo mới để người dùng biết cái nào mới
    if (ds != null && ds.any((n) => n['read'] == false)) {
      ApiService.markAllNotificationsRead();
    }
  }

  String _thoiGian(dynamic iso) {
    if (iso == null) return '';
    final t = DateTime.tryParse(iso.toString())?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: _ds == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _tai,
              child: _ds!.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(_loi
                              ? 'Không tải được, kéo xuống để thử lại'
                              : 'Chưa có thông báo nào'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      itemCount: _ds!.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = _ds![i];
                        final chuaDoc = n['read'] == false;
                        return ListTile(
                          tileColor: chuaDoc ? Colors.blue.shade50 : null,
                          leading: Icon(
                            _icon[n['type']] ?? Icons.notifications,
                            color: _mau[n['type']] ?? Colors.grey,
                          ),
                          title: Text(
                            n['title'] ?? '',
                            style: TextStyle(
                                fontWeight: chuaDoc ? FontWeight.bold : FontWeight.normal),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(n['body'] ?? ''),
                              const SizedBox(height: 2),
                              Text(_thoiGian(n['created_at']),
                                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}