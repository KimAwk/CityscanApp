import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';

// Chi tiết 1 sự cố cho admin: xem tất cả báo cáo, chốt loại + mức, từ chối, đã xử lý
class IncidentDetailScreen extends StatefulWidget {
  final String incidentId;

  const IncidentDetailScreen({super.key, required this.incidentId});

  @override
  State<IncidentDetailScreen> createState() => _IncidentDetailScreenState();
}

class _IncidentDetailScreenState extends State<IncidentDetailScreen> {
  Map<String, dynamic>? _suCo;
  List<dynamic> _reports = [];
  bool _loading = true;
  bool _dangGui = false; // đang gọi API thì khóa nút, tránh bấm 2 lần

  String? _mucChon; // mức admin chọn
  String? _loaiChon; // loại admin chọn

  static const Map<String, String> _trangThaiSuCo = {
    'pending_review': 'Chờ duyệt',
    'approved': 'Đang chờ xử lý',
    'resolved': 'Đã xử lý',
    'rejected': 'Đã từ chối',
    'expired': 'Hết hạn',
  };

  static const Map<String, String> _trangThaiReport = {
    'pending_ai': 'AI đang chấm',
    'pending_review': 'Chờ duyệt',
    'confirmed': 'Đã duyệt',
    'rejected': 'Đã loại',
  };

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    setState(() => _loading = true);
    final data = await ApiService.getIncidentDetail(widget.incidentId);
    if (!mounted) return;

    if (data == null) {
      setState(() => _loading = false);
      _bao('Không tải được sự cố');
      return;
    }
    final suCo = Map<String, dynamic>.from(data['incident']);
    setState(() {
      _suCo = suCo;
      _reports = data['reports'] ?? [];
      // Chọn sẵn: mức đã chốt, chưa chốt thì lấy mức AI gợi ý
      _mucChon = suCo['severity'] ?? suCo['ai_severity'];
      _loaiChon = suCo['category_code'];
      _loading = false;
    });
  }

  void _bao(String noiDung) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(noiDung)));
  }

  // Chạy 1 thao tác của admin, hiện thông báo của server
  // dongMan = true: xong thì quay về danh sách; false: ở lại và tải lại chi tiết
  Future<void> _thucHien(
    Future<Map<String, dynamic>> Function() goiApi, {
    bool dongMan = true,
  }) async {
    setState(() => _dangGui = true);
    final kq = await goiApi();
    if (!mounted) return;
    setState(() => _dangGui = false);

    _bao(kq['message'] ?? '');
    if (kq['success'] == true) {
      if (dongMan) {
        Navigator.pop(context);
      } else {
        _tai();
      }
    }
  }

  void _duyet() {
    if (_mucChon == null) {
      _bao('Vui lòng chọn mức độ');
      return;
    }
    _thucHien(() => ApiService.approveIncident(widget.incidentId, _mucChon!, _loaiChon));
  }

  Future<void> _tuChoiSuCo() async {
    final lyDo = await _hoiLyDo('Từ chối cả sự cố');
    if (lyDo == null) return;
    _thucHien(() => ApiService.rejectIncident(widget.incidentId, lyDo));
  }

  Future<void> _loaiReport(String reportId) async {
    final lyDo = await _hoiLyDo('Loại báo cáo này');
    if (lyDo == null) return;
    _thucHien(() => ApiService.rejectReport(reportId, lyDo), dongMan: false);
  }

  Future<void> _daXuLy() async {
    final dongY = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đánh dấu đã xử lý?'),
        content: const Text(
            'Pin trên bản đồ sẽ chuyển sang "Đã xử lý" và tự ẩn sau 3 ngày.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đồng ý'),
          ),
        ],
      ),
    );
    if (dongY != true) return;
    _thucHien(() => ApiService.resolveIncident(widget.incidentId));
  }

  // Hộp thoại nhập lý do (bắt buộc ít nhất 5 ký tự)
  Future<String?> _hoiLyDo(String tieuDe) {
    final controller = TextEditingController();
    String? loi;

    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(tieuDe),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Lý do (người gửi sẽ thấy)',
              errorText: loi,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                final lyDo = controller.text.trim();
                if (lyDo.length < 5) {
                  setDialogState(() => loi = 'Ít nhất 5 ký tự');
                  return;
                }
                Navigator.pop(ctx, lyDo);
              },
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
  }

  // ISO -> "HH:mm dd/MM/yyyy" theo giờ máy
  String _thoiGian(dynamic iso) {
    if (iso == null) return '';
    final t = DateTime.tryParse(iso.toString())?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  // 1 dòng "Nhãn: giá trị", nhãn in đậm
  Widget _dong(String nhan, dynamic giaTri) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: '$nhan: ',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          TextSpan(text: '$giaTri'),
        ])),
      );

  bool get _coTheDuyet =>
      _suCo != null && ['pending_review', 'approved'].contains(_suCo!['status']);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết sự cố'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _suCo == null
              ? const Center(child: Text('Không tải được sự cố'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _phanTongQuan(),
                    const SizedBox(height: 12),
                    if (_coTheDuyet) _phanDuyet(),
                    if (_suCo!['status'] == 'approved') ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _dangGui ? null : _daXuLy,
                          icon: const Icon(Icons.check_circle),
                          label: const Text('Đánh dấu đã xử lý'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'Các báo cáo (${_reports.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    ..._reports.map(_theReport),
                  ],
                ),
    );
  }

  // Thông tin chung của sự cố
  Widget _phanTongQuan() {
    final s = _suCo!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    kCategoryNames[s['category_code']] ?? s['category_code'],
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
              ],
            ),
            const SizedBox(height: 6),
            _dong('Trạng thái', _trangThaiSuCo[s['status']] ?? s['status']),
            _dong('Số người báo', s['report_count']),
                        _dong('Người dân xác nhận',
                'Vẫn còn ${s['still_count'] ?? 0} · Đã hết ${s['gone_count'] ?? 0}'),
            _dong('Tạo lúc', _thoiGian(s['created_at'])),
            Text(
              '${(s['latitude'] as num).toStringAsFixed(6)}, '
              '${(s['longitude'] as num).toStringAsFixed(6)}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if (s['reject_reason'] != null)
              Text('Lý do từ chối: ${s['reject_reason']}',
                  style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    );
  }

  // Khung chốt loại + mức và 2 nút Từ chối / Duyệt
  Widget _phanDuyet() {
    final daDuyet = _suCo!['status'] == 'approved';
    final aiGoiY = kSeverityNames[_suCo!['ai_severity']];

    return Card(
      color: Colors.blue.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              daDuyet ? 'Cập nhật sự cố' : 'Duyệt sự cố',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text('Loại sự cố:'),
            DropdownButton<String>(
              value: _loaiChon,
              isExpanded: true,
              items: kCategoryNames.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: _dangGui ? null : (v) => setState(() => _loaiChon = v),
            ),
            const SizedBox(height: 8),
            Text(aiGoiY != null
                ? 'Mức độ (AI gợi ý: $aiGoiY):'
                : 'Mức độ (chưa có gợi ý AI):'),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: kSeverityLevels.map((m) {
                return ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: kSeverityColors[m], radius: 6),
                  label: Text(kSeverityNames[m]!),
                  selected: _mucChon == m,
                  onSelected: _dangGui ? null : (_) => setState(() => _mucChon = m),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _dangGui ? null : _tuChoiSuCo,
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Từ chối sự cố'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _dangGui ? null : _duyet,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(daDuyet ? 'Cập nhật' : 'Duyệt'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // 1 báo cáo trong sự cố: người gửi, ảnh, câu trả lời, kết quả AI
  Widget _theReport(dynamic r) {
    final List<dynamic> anh = r['images'] ?? [];
    final choDuyet = r['status'] == 'pending_ai' || r['status'] == 'pending_review';
    final biLoai = r['status'] == 'rejected';
    final String moTa = r['description'] ?? '';
    final String diaChi = r['address_text'] ?? '';
    final diem = r['ai_confidence_score'];

    return Card(
      color: biLoai ? Colors.grey.shade200 : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r['user'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                Text(
                  _trangThaiReport[r['status']] ?? r['status'],
                  style: TextStyle(
                    fontSize: 12,
                    color: biLoai ? Colors.red : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
            Text(_thoiGian(r['created_at']),
                style: const TextStyle(color: Colors.grey, fontSize: 12)),

            // Ảnh: vuốt ngang nếu có nhiều ảnh
            if (anh.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 160,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: anh.map<Widget>((duongDan) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          AppConfig.imageUrl(duongDan),
                          height: 160,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, st) => const SizedBox(
                            width: 120,
                            child: Center(child: Text('Không tải được ảnh')),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 8),

            if (r['user_answer'] != null)
              _dong('Người gửi chọn', kAnswerNames[r['user_answer']] ?? r['user_answer']),
            if (moTa.isNotEmpty) _dong('Mô tả', moTa),
            if (diaChi.isNotEmpty) _dong('Địa chỉ', diaChi),
            const Divider(),

            // Kết quả AI
            _dong(
              'AI nhận diện',
              diem == null
                  ? 'chưa có'
                  : '${kCategoryNames[r['ai_predicted_category']] ?? r['ai_predicted_category'] ?? 'không thấy gì'}'
                      ' · tin cậy ${(diem as num).toStringAsFixed(2)}',
            ),
            if (r['ai_reason'] != null)
              Text(r['ai_reason'],
                  style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12)),
            if (r['ai_severity'] != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Text('Mức gợi ý: ', style: TextStyle(fontWeight: FontWeight.w600)),
                  SeverityChip(aiSeverity: r['ai_severity']),
                ],
              ),
              if (r['ai_severity_reason'] != null)
                Text(r['ai_severity_reason'],
                    style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12)),
            ],

            if (biLoai && r['reject_reason'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Lý do loại: ${r['reject_reason']}',
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),

            if (choDuyet)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _dangGui ? null : () => _loaiReport(r['id']),
                  icon: const Icon(Icons.block, size: 18),
                  label: const Text('Loại báo cáo này'),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                ),
              ),
          ],
        ),
      ),
    );
  }
}