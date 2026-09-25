import 'package:flutter/material.dart';
import '../services/api_service.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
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
    final reports = await ApiService.getPendingReports();
    setState(() {
      _reports = reports;
      _loading = false;
    });
  }

  Future<void> _confirm(String id) async {
    final ok = await ApiService.confirmReport(id, 3);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xác nhận')),
      );
      _loadReports();
    }
  }

  Future<void> _reject(String id) async {
    final ok = await ApiService.rejectReport(id);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã từ chối')),
      );
      _loadReports();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Duyệt phản ánh'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadReports),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
              ? const Center(child: Text('Không có phản ánh chờ duyệt'))
              : ListView.builder(
                  itemCount: _reports.length,
                  itemBuilder: (context, index) {
                    final r = _reports[index];
                    final imageUrl = (r['images'] != null && r['images'].isNotEmpty)
                        ? 'http://10.0.2.2:3000${r['images'][0]}'
                        : null;
                    return Card(
                      margin: const EdgeInsets.all(8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _categoryNames[r['category_code']] ?? r['category_code'],
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Điểm AI: ${r['ai_confidence_score'] != null ? (r['ai_confidence_score'] as num).toStringAsFixed(2) : "chưa có"}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                            ),
                            if (r['ai_reason'] != null)
                              Text('Lý do: ${r['ai_reason']}', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12)),
                            const SizedBox(height: 8),
                            if (imageUrl != null)
                              Image.network(imageUrl, height: 120,
                                errorBuilder: (c, e, s) => const Text('Không tải được ảnh')),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () => _reject(r['_id']),
                                  child: const Text('Từ chối', style: TextStyle(color: Colors.red)),
                                ),
                                ElevatedButton(
                                  onPressed: () => _confirm(r['_id']),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('Xác nhận'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}