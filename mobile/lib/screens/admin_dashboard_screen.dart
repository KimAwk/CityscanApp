import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/notification_bell.dart'; // [PHIÊN 21]

// [PHIÊN 13] TỔNG QUAN DÀNH CHO ADMIN
// - 4 ô số liệu chính (bấm để sang tab Duyệt, có lọc sẵn)
// - [13A+] Phân bố mức độ của sự cố đang mở
// - Biểu đồ số báo cáo 7 ngày qua
// - Sự cố đang mở theo loại
// - Hiệu quả AI, tỉ lệ báo cáo bị từ chối, tốc độ duyệt
class AdminDashboardScreen extends StatefulWidget {
  // Bấm ô số liệu -> sang tab Duyệt. locMuc: lọc sẵn mức
  // [PHIÊN 21] tab: 0 = Chờ duyệt, 1 = Chờ nghiệm thu, 2 = Đang xử lý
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
              Text(tieuDe, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              if (phu != null)
                Text(phu, style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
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
                borderRadius: BorderRadius.circular(6),
                // [PHIÊN 16] Thanh chạy từ 0 tới giá trị thật
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: lonNhat == 0 ? 0 : so / lonNhat),
                  duration: const Duration(milliseconds: 800),
                  curve: Nhip.ra,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 12,
                    color: mauThanh,
                    backgroundColor: AppColors.vien,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 28,
              child: SoChay(so, kieu: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      );

  // ---------- 1. Bốn ô số liệu chính ----------
  // Icon mang màu trạng thái, con số luôn chữ đen: không để màu tự mang nghĩa một mình
  // [PHIÊN 15] noiBat = true: ô nền nhựa đường, số màu vàng (dùng cho "Chờ duyệt", việc chính của admin)
  Widget _oChiSo(IconData icon, Color mau, String nhan, int so,
          {VoidCallback? onTap, bool noiBat = false}) =>
      Expanded(
        child: Card(
          color: noiBat ? AppColors.nhua : null,
          shape: noiBat
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.boThe))
              : null,
          margin: const EdgeInsets.all(4),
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
                      noiBat
                          ? Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.vang,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(icon, color: AppColors.nhua, size: 19),
                            )
                          : OBieuTuong(icon, mau, size: 34),
                      const Spacer(),
                      if (onTap != null)
                        Icon(Icons.chevron_right_rounded,
                            color: noiBat ? const Color(0xFF8E9BA7) : AppColors.chu3, size: 20),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SoChay(
                    so,
                    kieu: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      height: 1.1,
                      color: noiBat ? AppColors.vang : AppColors.chu,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    nhan,
                    style: TextStyle(
                      fontSize: 13,
                      color: noiBat ? const Color(0xFFB7C2CC) : AppColors.chu2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  // [PHIÊN 21] 2 việc chính của Kiểm duyệt viên ở hàng đầu: Chờ duyệt + Chờ nghiệm thu
  Widget _cacOChiSo() {
    final sc = Map<String, dynamic>.from(_tk!['incidents'] ?? {});
    return Column(
      children: [
        Row(
          children: [
            _oChiSo(Icons.pending_actions_rounded, AppColors.cam, 'Chờ duyệt',
                _so(sc['pending_review']), onTap: _moDuyet(null, 0), noiBat: true),
            _oChiSo(Icons.fact_check_rounded, AppColors.ngoc, 'Chờ nghiệm thu',
                _so(sc['pending_verification']), onTap: _moDuyet(null, 1), noiBat: true),
          ],
        ),
        Row(
          children: [
            _oChiSo(Icons.engineering, AppColors.xanh, 'Chờ nhận / đang xử lý',
                _so(sc['approved']) + _so(sc['in_progress']), onTap: _moDuyet(null, 2)),
            _oChiSo(Icons.warning_amber_rounded, AppColors.nguy, 'Nguy hiểm đang mở',
                _so(sc['danger_open']), onTap: _moDuyet('danger', 2)),
          ],
        ),
        Row(
          children: [
            _oChiSo(Icons.alarm_rounded, AppColors.nguy, 'Quá hạn xử lý', _so(sc['overdue']),
                onTap: _moDuyet(null, 2)),
            _oChiSo(Icons.task_alt, AppColors.tot, 'Đã xử lý', _so(sc['resolved'])),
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
          final mau = kSeverityColors[muc] ?? AppColors.chu3;
          return _hangThanh(
            CircleAvatar(radius: 7, backgroundColor: mau),
            kSeverityNames[muc] ?? 'Chưa có mức',
            _so(m[muc]),
            lonNhat,
            mau,
          );
        }).toList(),
      ),
      phu: 'Mức kiểm duyệt viên đã chốt; sự cố chưa duyệt tính theo mức AI gợi ý',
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
                        style: const TextStyle(fontSize: 11, color: AppColors.chu2)),
                    const SizedBox(height: 4),
                    // [PHIÊN 15] Cột hôm nay màu vàng nổi bật, các ngày trước màu nhựa đường
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: cao),
                      duration: Duration(milliseconds: 600 + 60 * i),
                      curve: Nhip.ra,
                      builder: (_, h, c) => SizedBox(height: h, child: c),
                      child: Container(
                      decoration: BoxDecoration(
                        color: homNay ? AppColors.vang : AppColors.nhua2,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                      ),
                    ),
                    ),
                    Container(height: 1, color: AppColors.vien), // đường đáy
                    const SizedBox(height: 6),
                    Text(
                      ds[i]['label'].toString(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: homNay ? AppColors.chu : AppColors.chu3,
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
                  Icon(kCategoryIcons[e.key] ?? Icons.report, size: 18, color: AppColors.chu2),
                  e.value,
                  _so(m[e.key]),
                  lonNhat,
                  AppColors.xanh,
                ))
            .toList(),
      ),
      phu: 'Gồm sự cố chờ duyệt, chờ nhận, đang xử lý và chờ nghiệm thu',
    );
  }

  // ---------- 5. Hiệu quả AI, chất lượng báo cáo, tốc độ duyệt ----------
  Widget _dongChiSo(IconData icon, String nhan, String giaTri, String giaiThich) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            OBieuTuong(icon, AppColors.xanh, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nhan, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(giaiThich, style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
                ],
              ),
            ),
            Text(giaTri,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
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
          _dongChiSo(Icons.speed, 'Mức AI gợi ý khớp kiểm duyệt viên',
              _phanTram(ai['severity_agreement']),
              'Trên ${_so(ai['severity_samples'])} sự cố đã chốt mức'),
          const Divider(),
          _dongChiSo(Icons.block, 'Báo cáo bị từ chối', _phanTram(cl['reject_rate']),
              '${_so(cl['rejected'])} / $daXet báo cáo đã xét'),
          const Divider(),
          _dongChiSo(Icons.timer_outlined, 'Thời gian duyệt (trung vị)',
              _thoiGian(_tk!['median_review_hours']),
              'Từ lúc có báo cáo đến khi kiểm duyệt viên duyệt'),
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
                const Icon(Icons.people_outline, size: 16, color: AppColors.chu3),
                const SizedBox(width: 4),
                Text('${_so(_tk!['users'])} người dùng',
                    style: const TextStyle(color: AppColors.chu3)),
                const SizedBox(width: 16),
                const Icon(Icons.description_outlined, size: 16, color: AppColors.chu3),
                const SizedBox(width: 4),
                Text('${_so(_tk!['reports'])} báo cáo',
                    style: const TextStyle(color: AppColors.chu3)),
              ],
            ),
            const SizedBox(height: 4),
            Text(_gioCapNhat(), style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng quan'),
        actions: [
          const NotificationBell(), // [PHIÊN 21]
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Tải lại', onPressed: _tai),
        ],
      ),
      body: _tk == null
          ? const DanhSachXuong(anh: 0, soThe: 4) // [PHIÊN 16]
          : RefreshIndicator(
              onRefresh: _tai,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
                children: _loi
                    ? const [
                        SizedBox(height: 120),
                        Center(child: Text('Không tải được số liệu, kéo xuống để thử lại')),
                      ]
                    // [PHIÊN 16] Các khối hiện lần lượt
                    : [
                        _cacOChiSo(),
                        _theoMuc(),
                        _bieuDo7Ngay(),
                        _theoLoai(),
                        _theAI(),
                        _chanTrang(),
                      ].asMap().entries.map((e) => XuatHien.thuTu(e.key, child: e.value)).toList(),
              ),
            ),
    );
  }
}