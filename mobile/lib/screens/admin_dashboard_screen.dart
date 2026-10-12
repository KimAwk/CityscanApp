import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../services/api_service.dart';

// [PHIÊN 13] TỔNG QUAN DÀNH CHO ADMIN
// - 4 ô số liệu chính (bấm để sang tab Duyệt, có lọc sẵn)
// - [13A+] Phân bố mức độ của sự cố đang mở
// - Biểu đồ số báo cáo 7 ngày qua
// - Sự cố đang mở theo loại
// - Hiệu quả AI, tỉ lệ báo cáo bị từ chối, tốc độ duyệt
class AdminDashboardScreen extends StatefulWidget {
  // Bấm ô số liệu -> sang tab Duyệt. locMuc: lọc sẵn mức; tab: 0 = Chờ duyệt, 1 = Đang chờ xử lý
  final void Function(String? locMuc, int tab)? onMoDuyet;
  const AdminDashboardScreen({super.key, this.onMoDuyet});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Map<String, dynamic>? _tk; // null = đang tải
  bool _loi = false;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final tk = await ApiService.getAdminStats();
    if (!mounted) return;
    setState(() {
      _tk = tk ?? {};
      _loi = tk == null;
    });
  }

  int _so(dynamic x) => (x as num?)?.toInt() ?? 0;

  String _phanTram(dynamic x) =>
      x == null ? '—' : '${((x as num) * 100).toStringAsFixed(0)}%';

  String _thoiGian(dynamic gio) {
    if (gio == null) return '—';
    final h = (gio as num).toDouble();
    if (h < 1) return '${(h * 60).round()} phút';
    if (h < 48) return '${h.toStringAsFixed(1)} giờ';
    return '${(h / 24).toStringAsFixed(1)} ngày';
  }

  String _gioCapNhat() {
    final t = DateTime.tryParse(_tk!['generated_at']?.toString() ?? '')?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return 'Cập nhật lúc ${hai(t.hour)}:${hai(t.minute)}';
  }

  VoidCallback? _moDuyet(String? muc, int tab) =>
      widget.onMoDuyet == null ? null : () => widget.onMoDuyet!(muc, tab);

  // Khung chung cho mỗi phần: tiêu đề, dòng phụ, nội dung
  Widget _the(String tieuDe, Widget noiDung, {String? phu}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tieuDe, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              if (phu != null)
                Text(phu, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 12),
              noiDung,
            ],
          ),
        ),
      );

  // Một hàng thanh ngang: chấm/biểu tượng, tên, thanh, con số
  Widget _hangThanh(Widget dau, String ten, int so, int lonNhat, Color mauThanh) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            dau,
            const SizedBox(width: 8),
            SizedBox(width: 84, child: Text(ten)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: lonNhat == 0 ? 0 : so / lonNhat,
                  minHeight: 10,
                  color: mauThanh,
                  backgroundColor: Colors.grey.shade200,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 28,
              child: Text('$so',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );

  // ---------- 1. Bốn ô số liệu chính ----------
  // Icon mang màu trạng thái, con số luôn chữ đen: không để màu tự mang nghĩa một mình
  Widget _oChiSo(IconData icon, Color mau, String nhan, int so, {VoidCallback? onTap}) =>
      Expanded(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: mau.withAlpha(30),
                        child: Icon(icon, color: mau, size: 18),
                      ),
                      const Spacer(),
                      if (onTap != null)
                        const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('$so',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                  Text(nhan, style: const TextStyle(fontSize: 13, color: Colors.black54)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _cacOChiSo() {
    final sc = Map<String, dynamic>.from(_tk!['incidents'] ?? {});
    return Column(
      children: [
        Row(
          children: [
            _oChiSo(Icons.pending_actions, Colors.orange, 'Chờ duyệt',
                _so(sc['pending_review']), onTap: _moDuyet(null, 0)),
            _oChiSo(Icons.warning_amber_rounded, Colors.red, 'Nguy hiểm đang mở',
                _so(sc['danger_open']), onTap: _moDuyet('danger', 1)),
          ],
        ),
        Row(
          children: [
            _oChiSo(Icons.engineering, Colors.blue, 'Đang chờ xử lý',
                _so(sc['approved']), onTap: _moDuyet(null, 1)),
            _oChiSo(Icons.task_alt, Colors.green, 'Đã xử lý', _so(sc['resolved'])),
          ],
        ),
      ],
    );
  }

  // ---------- 2. [13A+] Phân bố mức độ ----------
  Widget _theoMuc() {
    final m = Map<String, dynamic>.from(_tk!['open_by_severity'] ?? {});
    final lonNhat = m.values.fold<int>(0, (a, b) => _so(b) > a ? _so(b) : a);
    final cacMuc = [...kSeverityLevels.reversed, 'none']; // Nguy hiểm ở trên cùng

    return _the(
      'Sự cố đang mở theo mức độ',
      Column(
        children: cacMuc.map((muc) {
          final mau = kSeverityColors[muc] ?? Colors.grey;
          return _hangThanh(
            CircleAvatar(radius: 7, backgroundColor: mau),
            kSeverityNames[muc] ?? 'Chưa có mức',
            _so(m[muc]),
            lonNhat,
            mau,
          );
        }).toList(),
      ),
      phu: 'Mức admin đã chốt; sự cố chưa duyệt tính theo mức AI gợi ý',
    );
  }

  // ---------- 3. Biểu đồ cột: số báo cáo 7 ngày qua ----------
  Widget _bieuDo7Ngay() {
    final ds = (_tk!['reports_last_7_days'] as List?) ?? [];
    final cacSo = ds.map((d) => _so(d['count'])).toList();
    final lonNhat = cacSo.fold<int>(0, (a, b) => b > a ? b : a);
    final tong = cacSo.fold<int>(0, (a, b) => a + b);
    const cotCaoNhat = 90.0;

    return _the(
      'Báo cáo 7 ngày qua',
      SizedBox(
        height: cotCaoNhat + 44,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(ds.length, (i) {
            final so = cacSo[i];
            final cao = lonNhat == 0 ? 0.0 : cotCaoNhat * so / lonNhat;
            final homNay = i == ds.length - 1;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(so > 0 ? '$so' : '',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    const SizedBox(height: 4),
                    Container(
                      height: cao,
                      decoration: const BoxDecoration(
                        color: Colors.blue,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                    Container(height: 1, color: Colors.black12), // đường đáy
                    const SizedBox(height: 6),
                    Text(
                      ds[i]['label'].toString(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: homNay ? Colors.black87 : Colors.grey,
                        fontWeight: homNay ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
      phu: 'Tổng $tong báo cáo',
    );
  }

  // ---------- 4. Sự cố đang mở theo loại ----------
  Widget _theoLoai() {
    final m = Map<String, dynamic>.from(_tk!['open_by_category'] ?? {});
    final lonNhat = m.values.fold<int>(0, (a, b) => _so(b) > a ? _so(b) : a);

    return _the(
      'Sự cố đang mở theo loại',
      Column(
        children: kCategoryNames.entries
            .map((e) => _hangThanh(
                  Icon(kCategoryIcons[e.key] ?? Icons.report, size: 18, color: Colors.blueGrey),
                  e.value,
                  _so(m[e.key]),
                  lonNhat,
                  Colors.blue,
                ))
            .toList(),
      ),
      phu: 'Gồm sự cố chờ duyệt và đang chờ xử lý',
    );
  }

  // ---------- 5. Hiệu quả AI, chất lượng báo cáo, tốc độ duyệt ----------
  Widget _dongChiSo(IconData icon, String nhan, String giaTri, String giaiThich) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: Colors.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nhan, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(giaiThich, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
            Text(giaTri, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _theAI() {
    final ai = Map<String, dynamic>.from(_tk!['ai'] ?? {});
    final cl = Map<String, dynamic>.from(_tk!['quality'] ?? {});
    final daXet = _so(cl['rejected']) + _so(cl['confirmed']);

    return _the(
      'Hiệu quả AI và chất lượng báo cáo',
      Column(
        children: [
          _dongChiSo(Icons.image_search, 'AI nhận đúng loại sự cố',
              _phanTram(ai['category_accuracy']),
              'Trên ${_so(ai['category_samples'])} báo cáo đã duyệt'),
          const Divider(),
          _dongChiSo(Icons.speed, 'Mức AI gợi ý khớp admin',
              _phanTram(ai['severity_agreement']),
              'Trên ${_so(ai['severity_samples'])} sự cố đã chốt mức'),
          const Divider(),
          _dongChiSo(Icons.block, 'Báo cáo bị từ chối', _phanTram(cl['reject_rate']),
              '${_so(cl['rejected'])} / $daXet báo cáo đã xét'),
          const Divider(),
          _dongChiSo(Icons.timer_outlined, 'Thời gian duyệt (trung vị)',
              _thoiGian(_tk!['median_review_hours']),
              'Từ lúc có báo cáo đến khi admin duyệt'),
        ],
      ),
    );
  }

  Widget _chanTrang() => Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.people_outline, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text('${_so(_tk!['users'])} người dùng',
                    style: const TextStyle(color: Colors.grey)),
                const SizedBox(width: 16),
                const Icon(Icons.description_outlined, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text('${_so(_tk!['reports'])} báo cáo',
                    style: const TextStyle(color: Colors.grey)),
              ],
            ),
            const SizedBox(height: 4),
            Text(_gioCapNhat(), style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng quan'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Tải lại', onPressed: _tai),
        ],
      ),
      body: _tk == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _tai,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: _loi
                    ? const [
                        SizedBox(height: 120),
                        Center(child: Text('Không tải được số liệu, kéo xuống để thử lại')),
                      ]
                    : [
                        _cacOChiSo(),
                        _theoMuc(),
                        _bieuDo7Ngay(),
                        _theoLoai(),
                        _theAI(),
                        _chanTrang(),
                      ],
              ),
            ),
    );
  }
}