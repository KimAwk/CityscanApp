import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/severity_chip.dart';

// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH - CHỈ BAN QUẢN LÝ
// [PHIÊN 14B] Làm lại theo góp ý:
//   - Lọc theo Tháng + Năm (mặc định tháng này), kèm nút xem nhanh 7 ngày / 30 ngày
//   - 2 thẻ chính to có biểu đồ tròn: Báo cáo nhận trong kỳ · Báo cáo đang tồn (chưa xử lý)
//   - Các thẻ phụ: đã xử lý, AI nhận diện đúng, nguy hiểm đang mở, thời gian xử lý TB,
//     tỉ lệ được duyệt, hoàn tất gửi phản ánh
//   - Biểu đồ đường 2 đường theo tháng: báo cáo nhận và báo cáo đã xử lý
//   - Báo cáo theo loại sự cố, theo khu vực (bảng + biểu đồ tròn)
//   - Tiến độ người dân gửi phản ánh (thanh % từng bước, AI nhận diện ngay khi gửi)
// 3 tab: Tổng quan · Gửi & AI · Vận hành. Mỗi thẻ có nút (i) giải thích cách tính
class ManagerDashboardScreen extends StatefulWidget {
  const ManagerDashboardScreen({super.key});

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  static const Map<String, String> _cacKhoangNhanh = {'7d': '7 ngày', '30d': '30 ngày'};

  static const Map<String, String> _tenTrangThai = {
    'pending_review': 'Chờ duyệt',
    'approved': 'Đang chờ xử lý',
    'resolved': 'Đã xử lý',
    'rejected': 'Đã từ chối',
    'expired': 'Hết hạn',
  };

  // Màu các phần trong biểu đồ tròn "Báo cáo nhận": thứ tự cố định theo trạng thái
  static const List<(String, String, Color)> _phanTrangThaiBaoCao = [
    ('pending', 'Chờ duyệt', DashColors.s4),
    ('waiting', 'Chờ xử lý', DashColors.s1),
    ('resolved', 'Đã xử lý', DashColors.s3),
    ('expired', 'Tự hết hạn', DashColors.s5),
    ('rejected', 'Bị từ chối', DashColors.neutral),
  ];

  // Bộ lọc: theo tháng (_khoangNhanh == null) hoặc xem nhanh 7/30 ngày
  late int _nam;
  late int _thang;
  String? _khoangNhanh;

  Map<String, dynamic>? _d; // dữ liệu dashboard, null = chưa tải được lần nào
  String? _loi;
  bool _dangTai = false;
  bool _hienBangThang = false;
  int _lanTai = 0; // bấm đổi bộ lọc liên tục: chỉ nhận kết quả của lần tải mới nhất

  @override
  void initState() {
    super.initState();
    final nay = DateTime.now();
    _nam = nay.year;
    _thang = nay.month;
    _tai();
  }

  String get _maThang => '$_nam-${_thang.toString().padLeft(2, '0')}';

  Future<void> _tai() async {
    final lan = ++_lanTai;
    setState(() {
      _dangTai = true;
      _loi = null;
    });
    final kq = _khoangNhanh == null
        ? await ApiService.getDashboard(month: _maThang)
        : await ApiService.getDashboard(range: _khoangNhanh);
    if (!mounted || lan != _lanTai) return;
    setState(() {
      _dangTai = false;
      if (kq['success'] == true) {
        _d = Map<String, dynamic>.from(kq['data']);
      } else {
        _loi = (kq['message'] ?? 'Không tải được dashboard').toString();
      }
    });
    // Đã có số liệu cũ mà tải lại lỗi: giữ số cũ, báo lỗi nhẹ
    if (_loi != null && _d != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_loi!)));
    }
  }

  void _chonThang(int nam, int thang) {
    setState(() {
      _nam = nam;
      _thang = thang;
      _khoangNhanh = null;
    });
    _tai();
  }

  void _chonKhoangNhanh(String? khoang) {
    setState(() => _khoangNhanh = khoang);
    _tai();
  }

  // ---------- Đọc dữ liệu an toàn ----------
  Map<String, dynamic> _m(dynamic x) =>
      x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};

  List<dynamic> _l(dynamic x) => x is List ? x : const [];

  List<num> _so(dynamic x) => _l(x).map((e) => (e as num?) ?? 0).toList();

  String _soNguyen(dynamic x) => x == null ? '—' : '${Fmt.so(x)}';

  Map<String, dynamic> get _ky => _m(_d?['period']);

  // "tháng 11/2026" hoặc "7 ngày qua"
  String get _tenKy => (_ky['label'] ?? '').toString();

  bool get _theoThang => _ky['kind'] == 'month';

  // Kỳ so sánh, dùng trong chú thích: "cùng kỳ tháng 10/2026" / "tháng 10/2026" / "kỳ liền trước"
  String get _soVoi {
    if (!_theoThang) return 'kỳ liền trước';
    return _ky['same_period'] == true
        ? 'cùng kỳ ${_ky['previous_label']}'
        : '${_ky['previous_label']}';
  }

  // ================= KHUNG MÀN HÌNH =================

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: DashColors.page,
        appBar: AppBar(
          title: const Text('Dashboard điều hành'),
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
              onPressed: _dangTai ? null : _tai,
            ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Tổng quan'),
              Tab(text: 'Gửi & AI'),
              Tab(text: 'Vận hành'),
            ],
          ),
        ),
        body: Column(
          children: [
            _thanhLoc(),
            SizedBox(
              height: 2,
              child: _dangTai ? const LinearProgressIndicator(minHeight: 2) : null,
            ),
            Expanded(child: _noiDung()),
          ],
        ),
      ),
    );
  }

  // Ô chọn có viền (Tháng / Năm)
  Widget _oChon<T>({
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    required bool dangChon,
  }) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: dangChon ? DashColors.s1.withValues(alpha: 0.08) : DashColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: dangChon ? DashColors.s1 : DashColors.grid),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: items,
        onChanged: onChanged,
        isDense: true,
        style: const TextStyle(fontSize: 13, color: DashColors.ink),
      ),
    ),
  );

  Widget _thanhLoc() {
    final nay = DateTime.now();
    final cacNam = {..._l(_ky['available_years']).map((e) => Fmt.so(e)), nay.year, _nam}.toList()
      ..sort((a, b) => b.compareTo(a));
    final theoThang = _khoangNhanh == null;
    final coKy = _d != null && (theoThang ? _ky['key'] == _maThang : _ky['key'] == _khoangNhanh);

    return Container(
      color: DashColors.card,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _oChon<int>(
                value: _thang,
                dangChon: theoThang,
                items: [
                  for (var t = 1; t <= 12; t++)
                    DropdownMenuItem(
                      value: t,
                      // Tháng chưa tới thì không chọn được
                      enabled: _nam < nay.year || t <= nay.month,
                      child: Text('Tháng $t'),
                    ),
                ],
                onChanged: (t) {
                  if (t != null) _chonThang(_nam, t);
                },
              ),
              _oChon<int>(
                value: _nam,
                dangChon: theoThang,
                items: cacNam.map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
                onChanged: (n) {
                  if (n == null) return;
                  // Năm nay mà đang chọn tháng chưa tới thì lùi về tháng hiện tại
                  final t = n == nay.year && _thang > nay.month ? nay.month : _thang;
                  _chonThang(n, t);
                },
              ),
              ..._cacKhoangNhanh.entries.map(
                (e) => ChoiceChip(
                  label: Text(e.value),
                  visualDensity: VisualDensity.compact,
                  selected: _khoangNhanh == e.key,
                  onSelected: (chon) => _chonKhoangNhanh(chon ? e.key : null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            coKy
                ? 'Đang xem: $_tenKy (${Fmt.ngay(_ky['from'], coNam: false)} – '
                      '${Fmt.ngay(_ky['to'])}) · so với $_soVoi'
                : 'Đang tải số liệu...',
            style: const TextStyle(fontSize: 12, color: DashColors.ink2),
          ),
        ],
      ),
    );
  }

  Widget _noiDung() {
    if (_d == null) {
      if (_loi == null) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: DashColors.ink3),
              const SizedBox(height: 12),
              Text(_loi!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _tai,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }
    return TabBarView(
      children: [
        _tab([
          _theBaoCaoNhan(),
          _theBaoCaoTon(),
          _nhanMuc('Chỉ số chính', _infoKpi()),
          _luoiKpi(),
          _theNoiBat(),
          _theXuHuongThang(),
          _theTheoLoai(),
          _theKhuVuc(),
          _theSoSanh(),
          _chanTrang(),
        ]),
        _tab([
          _theTienDoGui(),
          _theAIKhiGui(),
          _thePhienGanDay(),
          _theTuDuyet(),
          _theAI(),
          _theBoLoc(),
          _theKNN(),
          _theMucDo(),
          _theDiemTinCay(),
          _chanTrang(),
        ]),
        _tab([
          _theTonDong(),
          _theMucDoMoi(),
          _theKhungGio(),
          _theTopSuCo(),
          _theTopNguoiDan(),
          _chanTrang(),
        ]),
      ],
    );
  }

  Widget _tab(List<Widget> cacThe) => RefreshIndicator(
    onRefresh: _tai,
    child: ListView(padding: const EdgeInsets.only(top: 6, bottom: 24), children: cacThe),
  );

  // Tiêu đề 1 nhóm (không có khung thẻ), có nút (i)
  Widget _nhanMuc(String tieuDe, String info) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 4, 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$tieuDe · $_tenKy',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: DashColors.ink,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Cách tính',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.info_outline, size: 20, color: DashColors.ink3),
          onPressed: () => showFormulaSheet(context, tieuDe, info),
        ),
      ],
    ),
  );

  // ================= TAB 1: TỔNG QUAN =================

  // Thẻ chính 1: báo cáo nhận trong kỳ + biểu đồ tròn theo trạng thái hiện tại
  Widget _theBaoCaoNhan() {
    final kpi = _m(_m(_d!['kpis'])['reports']);
    final tt = _m(_d!['received_breakdown']);
    final phan = _phanTrangThaiBaoCao.map((p) => DonutSlice(p.$2, Fmt.so(tt[p.$1]), p.$3)).toList();
    final tong = Fmt.so(kpi['value']);

    return MainKpiCard(
      icon: Icons.inbox_outlined,
      iconColor: DashColors.reports,
      title: 'Báo cáo nhận trong ${_theoThang ? _tenKy : _tenKy.replaceAll(' qua', '')}',
      value: '$tong',
      delta: DeltaText(kpi: kpi, better: 0, compact: true),
      caption: '${_soVoi[0].toUpperCase()}${_soVoi.substring(1)}: ${_soNguyen(kpi['previous'])}',
      chart: DonutChart(slices: phan, size: 120, centerValue: '$tong', centerLabel: 'báo cáo'),
      legend: DonutLegend(phan, hideZero: true),
      info:
          '• Số báo cáo người dân gửi trong kỳ (tính theo lúc gửi).\n'
          '• Biểu đồ tròn: các báo cáo đó HIỆN ĐANG ở trạng thái nào: chờ duyệt, đã duyệt và chờ '
          'xử lý, đã xử lý, tự hết hạn (ngập rút sau 6 giờ), bị từ chối.\n'
          '• Thay đổi so với $_soVoi. Chạm vào biểu đồ tròn để xem từng phần.',
    );
  }

  // Thẻ chính 2: báo cáo đang tồn (đã nhận mà chưa xử lý) + biểu đồ tròn theo mức độ
  Widget _theBaoCaoTon() {
    final ton = _m(_d!['open_reports']);
    final muc = _m(ton['by_severity']);
    final phan = [
      for (final m in [...kSeverityLevels.reversed, 'none'])
        DonutSlice(
          kSeverityNames[m] ?? 'Chưa có mức',
          Fmt.so(muc[m]),
          kSeverityColors[m] ?? DashColors.neutral,
        ),
    ];
    final tong = Fmt.so(ton['total']);

    return MainKpiCard(
      icon: Icons.pending_actions,
      iconColor: DashColors.incidents,
      title: 'Báo cáo đang tồn (đã nhận, chưa xử lý)',
      value: '$tong',
      caption:
          '${Fmt.so(ton['pending_review'])} chờ duyệt · '
          '${Fmt.so(ton['waiting'])} đã duyệt, chờ xử lý\nTính tại thời điểm hiện tại',
      chart: DonutChart(slices: phan, size: 120, centerValue: '$tong', centerLabel: 'đang tồn'),
      legend: DonutLegend(phan, hideZero: true),
      info:
          '• Tất cả báo cáo đã nhận mà sự cố chưa được xử lý xong: đang chờ duyệt, hoặc đã duyệt '
          'nhưng sự cố chưa đóng. Không tính báo cáo bị từ chối, đã xử lý, tự hết hạn.\n'
          '• Tính tại thời điểm hiện tại nên không đổi theo bộ lọc tháng.\n'
          '• Biểu đồ tròn: chia theo mức độ của sự cố (mức quản trị viên chốt, chưa chốt thì lấy '
          'mức AI gợi ý) để biết phần tồn nào nguy hiểm cần ưu tiên.',
    );
  }

  String _infoKpi() =>
      '• Kỳ so sánh: theo tháng thì so với tháng trước (tháng đang chạy so với cùng số ngày đầu '
      'tháng trước); xem nhanh 7/30 ngày thì so với khoảng dài bằng nhau liền trước.\n'
      '• Báo cáo đã xử lý: báo cáo hợp lệ thuộc sự cố được đóng "Đã xử lý" trong kỳ.\n'
      '• AI nhận diện đúng = báo cáo AI đoán đúng loại ÷ báo cáo QUẢN TRỊ VIÊN đã duyệt có kết quả '
      'AI (không tính loại "Khác" và báo cáo AI tự duyệt, vì AI không tự chấm chính mình). '
      'Cùng cách tính với màn Tổng quan.\n'
      '• AI tự động duyệt = báo cáo AI tự duyệt ÷ báo cáo AI đã xét (AI nhận ra đúng loại người gửi '
      'chọn với độ tin cậy ≥ 50% thì tự duyệt; còn lại chuyển quản trị viên).\n'
      '• Sự cố nguy hiểm đang mở: tính tại thời điểm hiện tại (mức quản trị viên chốt).\n'
      '• Thời gian xử lý trung bình = trung bình (lúc đóng − lúc có báo cáo đầu tiên) của các sự cố '
      'xử lý xong trong kỳ; kèm trung vị để thấy ảnh hưởng của vài sự cố để quá lâu.\n'
      '• Tỉ lệ được duyệt = được duyệt ÷ (được duyệt + bị từ chối).\n'
      '• Hoàn tất gửi phản ánh = lượt gửi thành công ÷ lượt bắt đầu điền phản ánh.\n'
      '• Người dân tham gia = số tài khoản khác nhau đã gửi ít nhất 1 báo cáo trong kỳ.\n'
      '• Thay đổi: số lượng tính theo %, tỉ lệ tính theo điểm phần trăm. '
      'Xanh = tốt lên, đỏ = xấu đi.';

  Widget _luoiKpi() {
    final k = _m(_d!['kpis']);
    final b = _m(_d!['backlog']);
    Map<String, dynamic> kpi(String key) => _m(k[key]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: TwoColumnGrid(
        children: [
          KpiTile(
            icon: Icons.task_alt,
            iconColor: DashColors.resolved,
            label: 'Báo cáo đã xử lý',
            value: _soNguyen(kpi('reports_resolved')['value']),
            delta: DeltaText(kpi: kpi('reports_resolved'), better: 1, compact: true),
            caption:
                'Thuộc ${_soNguyen(kpi('incidents_resolved')['value'])} sự cố · '
                'kỳ trước ${_soNguyen(kpi('reports_resolved')['previous'])}',
          ),
          KpiTile(
            icon: Icons.image_search,
            iconColor: DashColors.s1,
            label: 'Tỉ lệ AI nhận diện đúng',
            value: Fmt.phanTram(kpi('ai_accuracy')['value']),
            ratio: Fmt.thuc(kpi('ai_accuracy')['value']),
            delta: DeltaText(kpi: kpi('ai_accuracy'), better: 1, laTiLe: true, compact: true),
            caption: 'Trên ${_soNguyen(kpi('ai_samples')['value'])} báo cáo QTV đã duyệt',
          ),
          KpiTile(
            icon: Icons.smart_toy_outlined,
            iconColor: DashColors.s3,
            label: 'AI tự động duyệt',
            value: Fmt.phanTram(kpi('auto_rate')['value']),
            ratio: Fmt.thuc(kpi('auto_rate')['value']),
            delta: DeltaText(kpi: kpi('auto_rate'), better: 1, laTiLe: true, compact: true),
            caption:
                '${_soNguyen(kpi('auto_approved')['value'])} báo cáo · '
                '${_soNguyen(_m(_m(_d!['ai'])['auto_approval'])['overturned'])} bị lật lại',
          ),
          KpiTile(
            icon: Icons.warning_amber_rounded,
            iconColor: DashColors.critical,
            label: 'Sự cố nguy hiểm đang mở',
            value: _soNguyen(b['danger_open']),
            caption:
                '${_soNguyen(b['overdue_danger'])} quá ${Fmt.so(_m(b['sla_hours'])['danger'])} '
                'giờ chưa xử lý · tính hiện tại',
          ),
          KpiTile(
            icon: Icons.timer_outlined,
            iconColor: DashColors.s4,
            label: 'Thời gian xử lý trung bình',
            value: Fmt.thoiGian(kpi('avg_resolve_hours')['value']),
            delta: DeltaText(kpi: kpi('avg_resolve_hours'), better: -1, compact: true),
            caption: 'Trung vị ${Fmt.thoiGian(kpi('median_resolve_hours')['value'])}',
          ),
          KpiTile(
            icon: Icons.verified_outlined,
            iconColor: DashColors.s3,
            label: 'Tỉ lệ báo cáo được duyệt',
            value: Fmt.phanTram(kpi('approval_rate')['value']),
            ratio: Fmt.thuc(kpi('approval_rate')['value']),
            delta: DeltaText(kpi: kpi('approval_rate'), better: 1, laTiLe: true, compact: true),
            caption:
                '${_soNguyen(kpi('confirmed')['value'])} duyệt · '
                '${_soNguyen(kpi('rejected')['value'])} từ chối',
          ),
          KpiTile(
            icon: Icons.send_outlined,
            iconColor: DashColors.s2,
            label: 'Hoàn tất gửi phản ánh',
            value: Fmt.phanTram(kpi('submission_rate')['value']),
            ratio: Fmt.thuc(kpi('submission_rate')['value']),
            delta: DeltaText(kpi: kpi('submission_rate'), better: 1, laTiLe: true, compact: true),
            caption:
                '${_soNguyen(kpi('sessions_submitted')['value'])}/'
                '${_soNguyen(kpi('sessions_started')['value'])} lượt bắt đầu',
          ),
          KpiTile(
            icon: Icons.groups_outlined,
            iconColor: DashColors.s5,
            label: 'Người dân tham gia',
            value: _soNguyen(kpi('active_reporters')['value']),
            delta: DeltaText(kpi: kpi('active_reporters'), better: 1, compact: true),
            caption: '${_soNguyen(kpi('new_users')['value'])} tài khoản mới trong kỳ',
          ),
        ],
      ),
    );
  }

  Widget _theNoiBat() {
    final ds = _l(_d!['highlights']).map(_m).toList();
    return DashCard(
      title: 'Điểm nổi bật',
      subtitle: 'Hệ thống tự rút ra từ số liệu $_tenKy',
      info:
          'Các nhận xét được backend tự sinh theo quy tắc:\n'
          '• Báo cáo nhận tăng/giảm so với kỳ trước (kỳ trước dưới 5 báo cáo thì chỉ nêu số).\n'
          '• Số báo cáo đang tồn và phần thuộc sự cố Nguy hiểm.\n'
          '• Tỉ lệ người dân hoàn tất gửi phản ánh và bước hay bị bỏ dở nhất (cần ≥ 3 lượt).\n'
          '• Độ chính xác nhận diện loại của AI (≥ 80% là tốt).\n'
          '• Tỉ lệ AI tự duyệt và số báo cáo bị quản trị viên lật lại (cần ≥ 3 báo cáo).\n'
          '• Sự cố Nguy hiểm đã duyệt quá 24 giờ chưa xử lý (cảnh báo đỏ).\n'
          '• Khu vực có nhiều báo cáo nhất (cần ≥ 3 báo cáo).',
      child: ds.isEmpty
          ? const DashEmpty('Chưa đủ dữ liệu để rút ra nhận xét')
          : Column(
              children: ds
                  .map(
                    (h) => HighlightRow(
                      type: (h['type'] ?? 'info').toString(),
                      text: (h['text'] ?? '').toString(),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  // Biểu đồ đường: 2 đường theo tháng trong năm (báo cáo nhận · báo cáo đã xử lý)
  Widget _theXuHuongThang() {
    final y = _m(_d!['yearly']);
    final thang = _l(y['months']).map(_m).toList();
    final labels = thang.map((x) => (x['label'] ?? '').toString()).toList();
    final nhan = thang.map((x) => Fmt.so(x['received'])).toList();
    final xuLy = thang.map((x) => Fmt.so(x['resolved'])).toList();
    final series = [
      ChartSeries('Báo cáo nhận', DashColors.reports, nhan),
      ChartSeries('Đã xử lý', DashColors.resolved, xuLy),
    ];
    final tongNhan = nhan.fold<int>(0, (a, b) => a + b);
    final tongXuLy = xuLy.fold<int>(0, (a, b) => a + b);

    const dam = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: DashColors.ink2);
    const thuong = TextStyle(fontSize: 12, color: DashColors.ink);
    Widget o(String s, TextStyle st, {TextAlign canh = TextAlign.right}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(s, textAlign: canh, style: st),
    );

    return DashCard(
      title: 'Báo cáo nhận và đã xử lý theo tháng',
      subtitle: 'Năm ${y['year']} · chạm vào biểu đồ để xem số từng tháng',
      info:
          '• Báo cáo nhận: số báo cáo người dân gửi trong tháng.\n'
          '• Đã xử lý: số báo cáo hợp lệ có sự cố được đóng "Đã xử lý" trong tháng đó.\n'
          '• Tháng hiện tại tính đến hôm nay nên thường thấp hơn.\n'
          '• Theo năm của bộ lọc Tháng/Năm (xem nhanh 7/30 ngày thì là năm nay).\n'
          '• Khoảng cách giữa 2 đường cho thấy lượng việc tồn lại mỗi tháng.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TrendLineChart(labels: labels, series: series),
          const SizedBox(height: 10),
          DashLegend(series.map((s) => LegendItem(s.color, s.name)).toList()),
          const SizedBox(height: 6),
          Text(
            'Cả năm: $tongNhan báo cáo nhận · $tongXuLy đã xử lý'
            '${tongNhan > 0 ? ' (${(tongXuLy * 100 / tongNhan).round()}%)' : ''}',
            style: const TextStyle(fontSize: 12, color: DashColors.ink2),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _hienBangThang = !_hienBangThang),
              icon: Icon(_hienBangThang ? Icons.expand_less : Icons.table_rows_outlined, size: 18),
              label: Text(_hienBangThang ? 'Ẩn bảng số liệu' : 'Xem bảng số liệu'),
            ),
          ),
          if (_hienBangThang)
            Table(
              columnWidths: const {0: FlexColumnWidth(0.8)},
              border: const TableBorder(
                horizontalInside: BorderSide(color: DashColors.grid, width: 1),
              ),
              children: [
                TableRow(
                  children: [
                    o('Tháng', dam, canh: TextAlign.left),
                    o('Nhận', dam),
                    o('Đã xử lý', dam),
                    o('Duyệt', dam),
                    o('AI đúng', dam),
                  ],
                ),
                for (final x in thang)
                  TableRow(
                    children: [
                      o((x['label'] ?? '').toString(), thuong, canh: TextAlign.left),
                      o('${Fmt.so(x['received'])}', thuong),
                      o('${Fmt.so(x['resolved'])}', thuong),
                      o(Fmt.phanTram(x['approval_rate']), thuong),
                      o(Fmt.phanTram(x['ai_accuracy']), thuong),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // Báo cáo trong kỳ theo loại sự cố (thanh nhạt = đã nhận, thanh đậm = đã xử lý)
  Widget _theTheoLoai() {
    final ds = _l(_d!['by_category']).map(_m).toList();
    final tong = ds.fold<int>(0, (a, x) => a + Fmt.so(x['received']));
    final lonNhat = ds.fold<int>(
      0,
      (a, x) => Fmt.so(x['received']) > a ? Fmt.so(x['received']) : a,
    );

    return DashCard(
      title: 'Báo cáo theo loại sự cố',
      subtitle: '$tong báo cáo trong $_tenKy',
      info:
          '• Loại: loại quản trị viên chốt cho sự cố; báo cáo chưa duyệt thì lấy loại người gửi khai.\n'
          '• Thanh nhạt = số báo cáo nhận; phần đậm = số báo cáo trong đó đã được xử lý.\n'
          '• Số bên phải: tổng nhận · tỉ trọng trong tổng số.',
      child: tong == 0
          ? const DashEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...ds.map((x) {
                  final code = (x['code'] ?? 'other').toString();
                  final nhan = Fmt.so(x['received']);
                  return DualBar(
                    leading: Icon(
                      kCategoryIcons[code] ?? Icons.report,
                      size: 18,
                      color: DashColors.ink2,
                    ),
                    label: kCategoryNames[code] ?? code,
                    total: nhan,
                    part: Fmt.so(x['resolved']),
                    max: lonNhat,
                    color: DashColors.reports,
                    trailing: '$nhan · ${(nhan * 100 / tong).round()}%',
                  );
                }),
                const SizedBox(height: 8),
                DashLegend([
                  LegendItem(DashColors.reports.withValues(alpha: 0.35), 'Đã nhận'),
                  const LegendItem(DashColors.reports, 'Trong đó đã xử lý'),
                ]),
              ],
            ),
    );
  }

  // Theo khu vực: bảng số liệu + biểu đồ tròn phân bố
  Widget _theKhuVuc() {
    final ds = _l(_d!['areas']).map(_m).toList();
    final tong = ds.fold<int>(0, (a, x) => a + Fmt.so(x['received']));
    // Biểu đồ tròn: 5 khu vực nhiều nhất, còn lại gộp "Khác" (màu theo thứ tự cố định)
    const mau = [DashColors.s1, DashColors.s2, DashColors.s3, DashColors.s4, DashColors.s5];
    final phan = <DonutSlice>[];
    var khac = 0;
    for (final x in ds) {
      final ten = (x['area'] ?? '').toString();
      final so = Fmt.so(x['received']);
      if (phan.length < mau.length && ten != 'Khu vực khác') {
        phan.add(DonutSlice(ten, so, mau[phan.length]));
      } else {
        khac += so;
      }
    }
    if (khac > 0) phan.add(DonutSlice('Khác', khac, DashColors.neutral));

    const dam = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: DashColors.ink2);
    const thuong = TextStyle(fontSize: 12, color: DashColors.ink);
    Widget o(String s, TextStyle st, {TextAlign canh = TextAlign.right}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Text(s, textAlign: canh, style: st),
    );

    return DashCard(
      title: 'Báo cáo theo khu vực',
      subtitle: 'Quận / huyện (hoặc phường) lấy từ địa chỉ báo cáo · $_tenKy',
      info:
          '• Khu vực đọc từ địa chỉ người dân gửi kèm: lấy phần Quận/Huyện; địa chỉ mới sau sáp '
          'nhập không còn quận thì lấy Phường. Không đọc được thì là "Chưa rõ".\n'
          '• Đang tồn: báo cáo chưa duyệt hoặc đã duyệt nhưng chưa xử lý.\n'
          '• Tỉ lệ xử lý = đã xử lý ÷ (đã nhận − bị từ chối).\n'
          '• Bảng hiện 6 khu vực nhiều báo cáo nhất, còn lại gộp "Khu vực khác".',
      child: tong == 0
          ? const DashEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Table(
                  columnWidths: const {0: FlexColumnWidth(1.9)},
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: DashColors.grid, width: 1),
                  ),
                  children: [
                    TableRow(
                      children: [
                        o('Khu vực', dam, canh: TextAlign.left),
                        o('Nhận', dam),
                        o('Đã xử lý', dam),
                        o('Đang tồn', dam),
                        o('Tỉ lệ XL', dam),
                      ],
                    ),
                    for (final x in ds)
                      TableRow(
                        children: [
                          o((x['area'] ?? '').toString(), thuong, canh: TextAlign.left),
                          o('${Fmt.so(x['received'])}', thuong),
                          o('${Fmt.so(x['resolved'])}', thuong),
                          o('${Fmt.so(x['open'])}', thuong),
                          o(Fmt.phanTram(x['resolve_rate']), thuong),
                        ],
                      ),
                    TableRow(
                      children: [
                        o('Tổng', dam, canh: TextAlign.left),
                        o('$tong', dam),
                        o('${ds.fold<int>(0, (a, x) => a + Fmt.so(x['resolved']))}', dam),
                        o('${ds.fold<int>(0, (a, x) => a + Fmt.so(x['open']))}', dam),
                        o('', dam),
                      ],
                    ),
                  ],
                ),
                const DashSubtitle('Phân bố báo cáo theo khu vực'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    DonutChart(
                      slices: phan,
                      size: 140,
                      centerValue: '$tong',
                      centerLabel: 'báo cáo',
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: phan
                            .map(
                              (p) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: p.color,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        p.label,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: DashColors.ink),
                                      ),
                                    ),
                                    Text(
                                      '${(p.value * 100 / tong).round()}%',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: DashColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  // Bảng so sánh kỳ này với kỳ trước
  Widget _theSoSanh() {
    final c = _m(_d!['compare']);
    final nay = _m(c['current']);
    final truoc = _m(c['previous']);

    // (tên, khóa, kiểu: 0 số lượng · 1 tỉ lệ · 2 giờ, tăng là tốt?)
    const dong = [
      ('Báo cáo nhận', 'reports', 0, 0),
      ('Báo cáo đã xử lý', 'reports_resolved', 0, 1),
      ('Sự cố mới', 'incidents', 0, 0),
      ('Sự cố nguy hiểm mới', 'danger', 0, -1),
      ('Tỉ lệ được duyệt', 'approval_rate', 1, 1),
      ('AI nhận diện đúng', 'ai_accuracy', 1, 1),
      ('AI tự động duyệt', 'auto_rate', 1, 1),
      ('Thời gian QTV duyệt', 'median_review_hours', 2, -1),
      ('Thời gian xử lý TB', 'avg_resolve_hours', 2, -1),
      ('Hoàn tất gửi phản ánh', 'submission_rate', 1, 1),
      ('Người dân tham gia', 'active_reporters', 0, 1),
      ('Tài khoản mới', 'new_users', 0, 1),
    ];

    String dinhDang(dynamic v, int kieu) => switch (kieu) {
      1 => Fmt.phanTram(v),
      2 => Fmt.thoiGian(v),
      _ => _soNguyen(v),
    };

    Map<String, dynamic> soSanh(String khoa) {
      final a = Fmt.thuc(nay[khoa]);
      final b = Fmt.thuc(truoc[khoa]);
      return {
        'value': a,
        'previous': b,
        'delta': a != null && b != null ? a - b : null,
        'delta_pct': a != null && b != null && b != 0 ? (a - b) / b : null,
      };
    }

    const dam = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: DashColors.ink2);
    Widget o(Widget w) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: w);

    return DashCard(
      title: 'So sánh với kỳ trước',
      subtitle: '$_tenKy so với $_soVoi',
      info:
          '• Theo tháng: tháng đã qua so với cả tháng trước; tháng đang chạy so với CÙNG SỐ NGÀY '
          'đầu tháng trước (vd hôm nay ngày 15 thì so ngày 1–15) để công bằng.\n'
          '• Xem nhanh 7/30 ngày: so với khoảng dài bằng nhau liền trước.\n'
          '• Số lượng: thay đổi tính theo %. Tỉ lệ: thay đổi tính theo điểm phần trăm.\n'
          '• Xanh = tốt lên, đỏ = xấu đi, xám = trung tính.',
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.5),
          1: FlexColumnWidth(0.9),
          2: FlexColumnWidth(0.9),
          3: FlexColumnWidth(1.5),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: const TableBorder(horizontalInside: BorderSide(color: DashColors.grid, width: 1)),
        children: [
          TableRow(
            children: [
              o(const Text('Chỉ số', style: dam)),
              o(const Text('Kỳ trước', textAlign: TextAlign.right, style: dam)),
              o(const Text('Kỳ này', textAlign: TextAlign.right, style: dam)),
              o(const Text('Thay đổi', textAlign: TextAlign.right, style: dam)),
            ],
          ),
          for (final (ten, khoa, kieu, tot) in dong)
            TableRow(
              children: [
                o(Text(ten, style: const TextStyle(fontSize: 12, color: DashColors.ink))),
                o(
                  Text(
                    dinhDang(truoc[khoa], kieu),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                  ),
                ),
                o(
                  Text(
                    dinhDang(nay[khoa], kieu),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: DashColors.ink,
                    ),
                  ),
                ),
                o(
                  Align(
                    alignment: Alignment.centerRight,
                    child: DeltaText(
                      kpi: soSanh(khoa),
                      better: tot,
                      laTiLe: kieu == 1,
                      compact: true,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ================= TAB 2: GỬI PHẢN ÁNH & AI =================

  // Tiến độ người dân gửi phản ánh: thanh % từng bước như thanh loading
  Widget _theTienDoGui() {
    final s = _m(_d!['submission']);
    final buoc = _l(s['steps']).map(_m).toList();
    final batDau = Fmt.so(s['started']);
    final hoanTat = Fmt.thuc(s['completion_rate']);
    final roi = _m(s['biggest_drop']);
    final dungO = _m(s['abandoned_at']);
    final mauDung = DashColors.ordinal(4);

    return DashCard(
      title: 'Tiến độ người dân gửi phản ánh',
      subtitle: 'Mỗi bước hoàn thành = 20% · $batDau lượt bắt đầu trong $_tenKy',
      info:
          '• Màn "Gửi báo cáo" chia 5 bước, mỗi bước 20%: (1) chụp/chọn ảnh, (2) AI nhận diện ảnh, '
          '(3) chọn loại & trả lời câu hỏi mức độ, (4) xác định vị trí, (5) gửi thành công.\n'
          '• 1 lượt = 1 lần người dân bắt đầu điền (chọn ảnh hoặc chọn loại). App báo lên server '
          'mỗi khi xong 1 bước; gửi thành công thì server đánh dấu 100%.\n'
          '• % mỗi bước = số lượt đã làm xong bước đó ÷ số lượt bắt đầu.\n'
          '• Bỏ dở = chưa gửi và quá ${Fmt.so(s['abandon_minutes'])} phút không thao tác.\n'
          '• Bước hay dừng nhất = bước có tỉ lệ rơi (so với bước trước) lớn nhất → chỗ cần cải '
          'thiện giao diện.',
      child: batDau == 0
          ? const DashEmpty('Chưa có lượt gửi phản ánh nào trong kỳ này')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: (hoanTat ?? 0).clamp(0.0, 1.0)),
                              duration: const Duration(milliseconds: 800),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, _) => CircularProgressIndicator(
                                value: v,
                                strokeWidth: 9,
                                color: DashColors.resolved,
                                backgroundColor: DashColors.grid,
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                Fmt.phanTram(hoanTat),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: DashColors.ink,
                                ),
                              ),
                              const Text(
                                'hoàn tất',
                                style: TextStyle(fontSize: 10, color: DashColors.ink2),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _dongSo(Icons.play_circle_outline, 'Bắt đầu điền', batDau),
                          _dongSo(
                            Icons.check_circle_outline,
                            'Gửi thành công',
                            Fmt.so(s['submitted']),
                          ),
                          _dongSo(Icons.edit_note, 'Đang điền', Fmt.so(s['in_progress'])),
                          _dongSo(Icons.cancel_outlined, 'Bỏ dở', Fmt.so(s['abandoned'])),
                          const SizedBox(height: 2),
                          Text(
                            'Mức hoàn thành trung bình: ${Fmt.thuc(s['avg_progress'])?.round() ?? 0}%',
                            style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const DashSubtitle('Tỉ lệ lượt gửi làm xong từng bước'),
                for (var i = 0; i < buoc.length; i++)
                  StepBar(
                    index: i + 1,
                    label: (buoc[i]['label'] ?? '').toString(),
                    rate: Fmt.thuc(buoc[i]['rate']),
                    detail: '${Fmt.so(buoc[i]['count'])} lượt',
                    color: i == buoc.length - 1 ? DashColors.resolved : DashColors.s1,
                  ),
                if (roi.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  HighlightRow(
                    type: 'warning',
                    text:
                        'Người dân hay dừng nhất trước bước "${roi['label']}" '
                        '(rơi ${Fmt.phanTram(roi['drop'])} so với bước trước)',
                  ),
                ],
                const DashSubtitle('Lượt bỏ dở dừng ở mức'),
                SegmentBar([
                  SegmentPart(Fmt.so(dungO['20']), mauDung[0], '20%'),
                  SegmentPart(Fmt.so(dungO['40']), mauDung[1], '40%'),
                  SegmentPart(Fmt.so(dungO['60']), mauDung[2], '60%'),
                  SegmentPart(Fmt.so(dungO['80']), mauDung[3], '80%'),
                ]),
              ],
            ),
    );
  }

  Widget _dongSo(IconData icon, String ten, int so) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(icon, size: 15, color: DashColors.ink3),
        const SizedBox(width: 6),
        Expanded(
          child: Text(ten, style: const TextStyle(fontSize: 12, color: DashColors.ink2)),
        ),
        Text(
          '$so',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: DashColors.ink),
        ),
      ],
    ),
  );

  // AI nhận diện ngay lúc người dân chọn ảnh (trước khi gửi)
  Widget _theAIKhiGui() {
    final ai = _m(_m(_d!['submission'])['ai']);
    final phan = [
      SegmentPart(Fmt.so(ai['detected']), DashColors.s1, 'Nhận ra sự cố'),
      SegmentPart(Fmt.so(ai['no_detection']), DashColors.s2, 'Chưa thấy sự cố'),
      SegmentPart(Fmt.so(ai['error']), DashColors.neutral, 'AI lỗi / bận'),
    ];
    final tinCay = Fmt.thuc(ai['avg_confidence']);

    return DashCard(
      title: 'AI nhận diện ngay khi gửi',
      subtitle: 'AI xem ảnh ngay lúc người dân chọn ảnh · ${Fmt.so(ai['analyzed'])} ảnh',
      info:
          '• Khi người dân chọn ảnh, app gửi ảnh cho AI xem trước (chưa lưu báo cáo). '
          'AI nhận ra sự cố thì điền sẵn loại sự cố cho người dân.\n'
          '• Tỉ lệ nhận ra = ảnh AI thấy sự cố ÷ ảnh AI đã xem.\n'
          '• Giữ gợi ý của AI = lượt gửi giữ đúng loại AI điền sẵn ÷ lượt gửi có gợi ý của AI. '
          'Tỉ lệ cao nghĩa là gợi ý của AI đúng và giúp người dân gửi nhanh hơn.\n'
          '• Ảnh AI chưa thấy sự cố vẫn gửi được nhưng phải kèm mô tả để quản trị viên xem xét.',
      child: Fmt.so(ai['analyzed']) == 0
          ? const DashEmpty('Chưa có ảnh nào được AI xem trước trong kỳ này')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TwoColumnGrid(
                  children: [
                    BigMetric(
                      value: Fmt.phanTram(ai['detection_rate']),
                      label: 'AI nhận ra sự cố',
                      caption:
                          'Độ tin cậy TB ${tinCay == null ? '—' : '${(tinCay * 100).round()}%'}',
                      accent: DashColors.s1,
                    ),
                    BigMetric(
                      value: Fmt.phanTram(ai['kept_rate']),
                      label: 'Giữ loại AI gợi ý',
                      caption:
                          '${Fmt.so(ai['kept_suggestion'])}/${Fmt.so(ai['suggestion_samples'])} '
                          'lượt gửi',
                      accent: DashColors.resolved,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentBar(phan),
              ],
            ),
    );
  }

  // Các lượt gửi gần đây: mỗi người 1 thanh tiến trình như thanh loading
  Widget _thePhienGanDay() {
    final ds = _l(_m(_d!['submission'])['recent']).map(_m).toList();
    return DashCard(
      title: 'Lượt gửi phản ánh gần đây',
      subtitle: 'Mỗi thanh là 1 lần người dân điền phản ánh',
      child: ds.isEmpty
          ? const DashEmpty()
          : Column(
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _dongPhien(ds[i]),
                ],
              ],
            ),
    );
  }

  Widget _dongPhien(Map<String, dynamic> x) {
    final ten = (x['name'] ?? '').toString();
    final anh = (x['avatar_url'] ?? '').toString();
    final pt = Fmt.so(x['progress']);
    final (String nhan, Color mau, IconData icon) = switch (x['status']) {
      'submitted' => ('Đã gửi', DashColors.goodText, Icons.check_circle),
      'in_progress' => ('Đang điền', DashColors.s1, Icons.edit),
      _ => ('Bỏ dở', DashColors.critical, Icons.cancel),
    };
    final loai = x['category_code'] ?? x['ai_label'];
    final tiepTheo = x['next_step'];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: Colors.blueGrey,
            backgroundImage: anh.isEmpty ? null : NetworkImage(AppConfig.imageUrl(anh)),
            child: anh.isEmpty
                ? Text(
                    ten.isEmpty ? '?' : ten[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  )
                : null,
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
                        ten,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: DashColors.ink,
                        ),
                      ),
                    ),
                    Icon(icon, size: 14, color: mau),
                    const SizedBox(width: 3),
                    Text(
                      nhan,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mau),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: pt / 100,
                          minHeight: 8,
                          color: x['status'] == 'submitted' ? DashColors.resolved : DashColors.s1,
                          backgroundColor: DashColors.grid,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '$pt%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: DashColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${Fmt.gioPhut(x['last_active_at'])} ${Fmt.ngay(x['last_active_at'], coNam: false)}'
                  '${loai != null ? ' · ${kCategoryNames[loai] ?? loai}' : ''}'
                  '${x['status'] != 'submitted' && tiepTheo != null ? ' · dừng trước: $tiepTheo' : ''}',
                  style: const TextStyle(fontSize: 11, color: DashColors.ink3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 3: VẬN HÀNH =================

  // Sự cố mới trong kỳ theo mức độ
  Widget _theMucDoMoi() {
    final muc = _m(_m(_d!['distribution'])['by_severity']);
    final tong = muc.values.fold<int>(0, (a, x) => a + Fmt.so(x));
    final lonNhat = muc.values.fold<int>(0, (a, x) => Fmt.so(x) > a ? Fmt.so(x) : a);
    String pt(int v) => tong == 0 ? '$v' : '$v · ${(v * 100 / tong).round()}%';

    return DashCard(
      title: 'Sự cố mới theo mức độ',
      subtitle: '$tong sự cố phát sinh trong $_tenKy',
      info:
          '• Sự cố = 1 điểm trên bản đồ (nhiều người báo cùng chỗ gộp thành 1).\n'
          '• Mức độ: mức quản trị viên chốt; chưa chốt thì lấy mức AI gợi ý; '
          '"Chưa có mức" = chưa có cả hai.',
      child: tong == 0
          ? const DashEmpty()
          : Column(
              children: [...kSeverityLevels.reversed, 'none']
                  .map(
                    (m) => RankBar(
                      leading: CircleAvatar(
                        radius: 6,
                        backgroundColor: kSeverityColors[m] ?? DashColors.neutral,
                      ),
                      label: kSeverityNames[m] ?? 'Chưa có mức',
                      value: Fmt.so(muc[m]),
                      max: lonNhat,
                      color: kSeverityColors[m] ?? DashColors.neutral,
                      trailing: pt(Fmt.so(muc[m])),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _theAI() {
    final c = _m(_m(_d!['ai'])['category']);
    final cm = _m(c['confusion']);
    final matTran = _l(cm['matrix']).map((h) => _l(h).map((e) => Fmt.so(e)).toList()).toList();
    final hang = _l(cm['actual']).map((e) => kCategoryShort[e] ?? '$e').toList();
    final cot = _l(cm['predicted']).map((e) => kCategoryShort[e] ?? '$e').toList();
    var soDung = 0;
    for (var i = 0; i < matTran.length && i < matTran[i].length; i++) {
      soDung += matTran[i][i];
    }
    final macroF1 = Fmt.thuc(c['macro_f1']);
    final lop = _l(c['per_class']).map(_m).toList();

    const dam = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: DashColors.ink2);
    const thuong = TextStyle(fontSize: 12, color: DashColors.ink);
    Widget o(Widget w) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: w);
    Widget so(String s) => o(Text(s, textAlign: TextAlign.right, style: thuong));

    return DashCard(
      title: 'Hiệu năng nhận diện của AI',
      subtitle: 'Model YOLO 4 lớp · so loại AI đoán với loại quản trị viên chốt',
      info:
          '• Chỉ xét báo cáo QUẢN TRỊ VIÊN đã duyệt (biết loại thật) và đã được AI chấm. '
          'Loại thật = loại quản trị viên chốt cho sự cố.\n'
          '• Không tính báo cáo AI tự duyệt: loại của chúng do chính AI quyết định, đem ra chấm AI '
          'sẽ luôn đúng 100% (thổi phồng số liệu).\n'
          '• Accuracy = số báo cáo AI đoán đúng loại ÷ tổng số báo cáo xét.\n'
          '• Precision (P) của loại X = số lần AI đoán X và đúng ÷ số lần AI đoán X.\n'
          '• Recall (R) của loại X = số báo cáo loại X được AI nhận ra ÷ số báo cáo loại X.\n'
          '• F1 = 2·P·R ÷ (P + R). Macro F1 = trung bình F1 của các loại có mẫu, '
          'không bị loại nhiều mẫu lấn át.\n'
          '• Ma trận nhầm lẫn: hàng = loại thật, cột = loại AI đoán, "Không thấy" = AI không phát hiện '
          'được vật thể. Ô viền đậm (đường chéo) là đoán đúng. Màu càng đậm = tỉ lệ trong hàng càng cao.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: BigMetric(
                  value: Fmt.phanTram(c['accuracy'], le: 1),
                  label: 'Accuracy',
                  caption: '$soDung/${Fmt.so(c['samples'])} báo cáo đoán đúng loại',
                  accent: DashColors.s1,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigMetric(
                  value: macroF1 == null ? '—' : macroF1.toStringAsFixed(2),
                  label: 'Macro F1',
                  caption: 'Trung bình F1 của 4 loại sự cố',
                  accent: DashColors.s1,
                ),
              ),
            ],
          ),
          const DashSubtitle('Chỉ số theo từng loại'),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.7),
              1: FlexColumnWidth(1.15),
              2: FlexColumnWidth(1),
              3: FlexColumnWidth(0.8),
              4: FlexColumnWidth(0.8),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: const TableBorder(
              horizontalInside: BorderSide(color: DashColors.grid, width: 1),
            ),
            children: [
              TableRow(
                children: [
                  o(const Text('Loại', style: dam)),
                  o(const Text('Precision', textAlign: TextAlign.right, style: dam)),
                  o(const Text('Recall', textAlign: TextAlign.right, style: dam)),
                  o(const Text('F1', textAlign: TextAlign.right, style: dam)),
                  o(const Text('Mẫu', textAlign: TextAlign.right, style: dam)),
                ],
              ),
              for (final x in lop)
                TableRow(
                  children: [
                    o(
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: DashColors.category[x['code']] ?? DashColors.neutral,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(kCategoryNames[x['code']] ?? '${x['code']}', style: thuong),
                        ],
                      ),
                    ),
                    so(Fmt.phanTram(x['precision'])),
                    so(Fmt.phanTram(x['recall'])),
                    so(Fmt.thuc(x['f1'])?.toStringAsFixed(2) ?? '—'),
                    so('${Fmt.so(x['support'])}'),
                  ],
                ),
            ],
          ),
          const DashSubtitle('Ma trận nhầm lẫn'),
          MatrixHeatmap(rowLabels: hang, colLabels: cot, matrix: matTran),
          const SizedBox(height: 6),
          const Text(
            'Hàng: loại thật · Cột: loại AI đoán',
            style: TextStyle(fontSize: 11, color: DashColors.ink3),
          ),
        ],
      ),
    );
  }

  Widget _theBoLoc() {
    final s = _m(_m(_d!['ai'])['screening']);
    final n = Fmt.so(s['samples']);

    Widget oMaTran(String tieuDe, String ma, int so, bool dung) => Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: DashColors.page, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                dung ? Icons.check_circle : Icons.cancel,
                size: 16,
                color: dung ? DashColors.good : DashColors.critical,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  tieuDe,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: DashColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$so',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: DashColors.ink,
            ),
          ),
          Text(ma, style: const TextStyle(fontSize: 11, color: DashColors.ink3)),
        ],
      ),
    );

    return DashCard(
      title: 'Kiểm chứng AI với quản trị viên',
      subtitle: 'Kết luận của AI so với quyết định của quản trị viên · $n báo cáo',
      info:
          'Coi "AI xác nhận khớp loại" là AI nói báo cáo THẬT, so với quyết định của quản trị viên '
          '(chỉ xét báo cáo quản trị viên đã xét và AI có kết luận; không tính báo cáo AI tự duyệt):\n'
          '• TP: AI khớp, quản trị viên duyệt (đúng).\n'
          '• FP: AI khớp, quản trị viên từ chối (AI báo nhầm).\n'
          '• FN: AI không khớp, quản trị viên vẫn duyệt (AI bỏ sót).\n'
          '• TN: AI không khớp, quản trị viên từ chối (AI chặn đúng).\n'
          'Precision = TP ÷ (TP + FP) · Recall = TP ÷ (TP + FN) · '
          'Specificity = TN ÷ (TN + FP) · Đồng thuận = (TP + TN) ÷ tổng.\n'
          'Ý nghĩa: căn cứ để chứng minh luật "AI khớp loại thì tự duyệt" là an toàn. Precision cao '
          '= khi AI khớp loại thì quản trị viên gần như luôn duyệt, nên cho AI tự duyệt nhóm này.',
      child: n == 0
          ? const DashEmpty('Chưa có báo cáo đã xét có kết luận của AI')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TwoColumnGrid(
                  children: [
                    oMaTran('AI khớp · QTV duyệt', 'TP · đúng', Fmt.so(s['tp']), true),
                    oMaTran('AI khớp · QTV từ chối', 'FP · báo nhầm', Fmt.so(s['fp']), false),
                    oMaTran('AI không khớp · QTV duyệt', 'FN · bỏ sót', Fmt.so(s['fn']), false),
                    oMaTran('AI không khớp · QTV từ chối', 'TN · chặn đúng', Fmt.so(s['tn']), true),
                  ],
                ),
                const DashSubtitle('Chỉ số'),
                TwoColumnGrid(
                  children: [
                    BigMetric(
                      value: Fmt.phanTram(s['precision']),
                      label: 'Precision',
                      caption: 'AI nói thật thì đúng là thật',
                    ),
                    BigMetric(
                      value: Fmt.phanTram(s['recall']),
                      label: 'Recall',
                      caption: 'Báo cáo thật được AI nhận ra',
                    ),
                    BigMetric(
                      value: Fmt.phanTram(s['specificity']),
                      label: 'Specificity',
                      caption: 'Báo cáo sai bị AI chặn lại',
                    ),
                    BigMetric(
                      value: Fmt.phanTram(s['accuracy']),
                      label: 'Đồng thuận với QTV',
                      caption: 'AI và người cùng kết luận',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: DashColors.s1.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Trên các báo cáo quản trị viên tự xét: AI khớp loại ở '
                    '${Fmt.phanTram(s['auto_share'])} số báo cáo và quản trị viên đồng ý '
                    '${Fmt.phanTram(s['precision'])} trong số đó. Đây là căn cứ cho phép AI tự duyệt '
                    'báo cáo khớp loại.',
                    style: const TextStyle(fontSize: 13, color: DashColors.ink, height: 1.4),
                  ),
                ),
              ],
            ),
    );
  }

  // [PHIÊN 14B] AI TỰ ĐỘNG DUYỆT: bao nhiêu báo cáo AI duyệt luôn, bao nhiêu chuyển QTV và vì sao
  static const List<(String, String, Color)> _lyDoChuyenQTV = [
    ('no_detection', 'AI không nhận ra sự cố', DashColors.s2),
    ('category_mismatch', 'Người gửi đổi loại khác AI', DashColors.s4),
    ('low_confidence', 'AI chưa chắc (< 50%)', DashColors.s5),
    ('unsupported', 'Loại "Khác"', DashColors.s1),
    ('ai_error', 'AI lỗi / bận', DashColors.neutral),
  ];

  Widget _theTuDuyet() {
    final t = _m(_m(_d!['ai'])['auto_approval']);
    final tong = Fmt.so(t['decided']);
    final tuDuyet = Fmt.so(t['auto']);
    final chuyen = Fmt.so(t['manual']);
    final lyDo = _m(t['manual_reasons']);
    final lonNhat = _lyDoChuyenQTV.fold<int>(
      0,
      (a, x) => Fmt.so(lyDo[x.$1]) > a ? Fmt.so(lyDo[x.$1]) : a,
    );
    final phan = [
      DonutSlice('AI tự duyệt', tuDuyet, DashColors.s3),
      DonutSlice('Chuyển QTV', chuyen, DashColors.s2),
    ];

    return DashCard(
      title: 'AI tự động duyệt',
      subtitle: 'Báo cáo AI duyệt luôn và báo cáo chuyển quản trị viên · $tong báo cáo',
      info:
          '• Quy tắc: AI nhận ra trong ảnh ĐÚNG loại người gửi chọn với độ tin cậy ≥ '
          '${Fmt.phanTram(t['threshold'])} → AI tự duyệt, chốt mức theo KNN, gửi thông báo cho '
          'người dân ngay.\n'
          '• Chuyển quản trị viên khi: AI không nhận ra sự cố, người gửi đổi sang loại khác loại AI '
          'nhận ra, AI chưa đủ chắc, loại "Khác" (AI chưa học), hoặc AI lỗi.\n'
          '• Tỉ lệ tự duyệt = báo cáo AI tự duyệt ÷ báo cáo AI đã xét trong kỳ.\n'
          '• Bị lật lại = AI đã tự duyệt nhưng quản trị viên kiểm tra lại và từ chối '
          '(người gửi không bị tính vi phạm). Độ chính xác tự duyệt = 1 − bị lật lại ÷ tự duyệt.\n'
          '• Ý nghĩa: giảm tải cho quản trị viên, người dân nhận kết quả tức thì; quản trị viên '
          'chỉ tập trung vào báo cáo AI không chắc chắn.',
      child: tong == 0
          ? const DashEmpty('Chưa có báo cáo nào được AI xét trong kỳ')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DonutChart(
                      slices: phan,
                      size: 118,
                      centerValue: Fmt.phanTram(t['auto_rate']),
                      centerLabel: 'tự duyệt',
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DonutLegend(phan),
                          const SizedBox(height: 10),
                          Text(
                            'Quản trị viên duyệt mất trung vị '
                            '${Fmt.thoiGian(t['admin_median_review_hours'])}; '
                            'AI tự duyệt ngay sau khi chấm ảnh (vài giây).',
                            style: const TextStyle(
                              fontSize: 12,
                              color: DashColors.ink2,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TwoColumnGrid(
                  children: [
                    BigMetric(
                      value: Fmt.phanTram(t['precision']),
                      label: 'Độ chính xác tự duyệt',
                      caption: '${Fmt.so(t['overturned'])}/$tuDuyet bị QTV lật lại',
                      accent: (Fmt.so(t['overturned']) == 0) ? DashColors.good : DashColors.warning,
                    ),
                    BigMetric(
                      value: '${Fmt.so(t['manual_pending'])}',
                      label: 'Chuyển QTV, đang chờ',
                      caption:
                          '${Fmt.so(t['manual_confirmed'])} đã duyệt · '
                          '${Fmt.so(t['manual_rejected'])} từ chối',
                      accent: DashColors.s2,
                    ),
                  ],
                ),
                const DashSubtitle('Vì sao chuyển quản trị viên'),
                if (chuyen == 0)
                  const Text(
                    'Mọi báo cáo trong kỳ đều được AI tự duyệt',
                    style: TextStyle(fontSize: 12, color: DashColors.ink2),
                  )
                else
                  for (final (ma, ten, mau) in _lyDoChuyenQTV)
                    if (Fmt.so(lyDo[ma]) > 0)
                      RankBar(
                        label: ten,
                        value: Fmt.so(lyDo[ma]),
                        max: lonNhat == 0 ? 1 : lonNhat,
                        color: mau,
                        trailing:
                            '${Fmt.so(lyDo[ma])} · ${(Fmt.so(lyDo[ma]) * 100 / chuyen).round()}%',
                      ),
              ],
            ),
    );
  }

  // [PHIÊN 14B] MÔ HÌNH KNN ĐÁNH GIÁ MỨC ĐỘ NGUY HIỂM: tham số, tập mẫu, độ chính xác kiểm định
  Widget _theKNN() {
    final k = _m(_m(_d!['ai'])['knn']);
    if (k.isEmpty) return const SizedBox.shrink();
    final w = _m(k['feature_weights']);
    final wm = _m(k['sample_weights']);
    final cacLoai = _l(k['categories']).map(_m).toList();
    final cacK = _l(k['k_candidates']).map(_m).toList();
    final kDung = Fmt.so(k['k']);
    final coMauThat = Fmt.so(k['admin_samples']) > 0;

    const dam = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: DashColors.ink2);
    const thuong = TextStyle(fontSize: 12, color: DashColors.ink);
    Widget o(Widget x) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: x);
    Widget so(String x, {bool dam = false}) => o(
      Text(
        x,
        textAlign: TextAlign.right,
        style: dam ? thuong.copyWith(fontWeight: FontWeight.bold) : thuong,
      ),
    );

    return DashCard(
      title: 'Mô hình KNN đánh giá mức độ',
      subtitle:
          'K-láng giềng gần nhất · k = $kDung · '
          '${Fmt.so(k['reference_samples'])} mẫu tham chiếu + ${Fmt.so(k['admin_samples'])} mẫu QTV chốt',
      info:
          'Mỗi báo cáo được biểu diễn bằng 3 đặc trưng (chuẩn hóa 0 – 1):\n'
          '• x1 = câu trả lời của người gửi theo thang nhẹ → nặng (vd ngập: mắt cá 0 · nửa bánh '
          '0,5 · yên xe 1): thông tin ảnh không đo được (độ sâu, chắn đường, dây điện).\n'
          '• x2 = số vật thể AI phát hiện ÷ 5 (tối đa 5).\n'
          '• x3 = tỉ lệ diện tích vật thể trong ảnh ÷ mức tối đa theo loại '
          '(ổ gà 40% · ngập 100% · sụt lở 60% · cây đổ 60%).\n'
          'Khoảng cách Euclid có trọng số: d = √(${Fmt.so(w['answer'])}·Δx1² + '
          '${Fmt.so(w['count'])}·Δx2² + ${Fmt.so(w['area'])}·Δx3²).\n'
          '• Lấy k mẫu gần nhất CÙNG LOẠI sự cố; mỗi mẫu bỏ phiếu cho mức của nó với sức nặng '
          '= trọng số mẫu ÷ (d + 0,05). Mẫu quản trị viên chốt nặng ${Fmt.so(wm['admin'])}, '
          'mẫu tham chiếu nặng ${Fmt.so(wm['reference'])}.\n'
          '• Mức nhiều phiếu nhất là kết quả, độ tin cậy = phiếu mức đó ÷ tổng phiếu; hòa thì chọn '
          'mức NẶNG hơn (thà cảnh báo thừa còn hơn bỏ sót).\n'
          '• k được chọn tự động trong {3, 5, 7} bằng kiểm định chéo bỏ-một (LOOCV): bỏ lần lượt '
          'từng mẫu ra, dùng các mẫu còn lại dự đoán nó, k nào đúng nhiều nhất thì dùng.\n'
          '• Học dần: mỗi lần quản trị viên chốt mức cho 1 sự cố, báo cáo đó thành mẫu mới. '
          'Loại có từ 5 mẫu QTV trở lên thì độ chính xác được chấm trên mẫu thật này.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnGrid(
            children: [
              BigMetric(
                value: Fmt.phanTram(k['loocv_accuracy'], le: 1),
                label: 'Độ chính xác LOOCV',
                caption: 'Đúng mức trên ${Fmt.so(k['loocv_samples'])} mẫu',
                accent: DashColors.s1,
              ),
              BigMetric(
                value: Fmt.phanTram(k['loocv_within_one'], le: 1),
                label: 'Lệch không quá 1 mức',
                caption: coMauThat ? 'Có mẫu QTV chốt' : 'Trên mẫu tham chiếu',
                accent: DashColors.s3,
              ),
            ],
          ),
          const DashSubtitle('Theo từng loại sự cố'),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.6),
              1: FlexColumnWidth(0.9),
              2: FlexColumnWidth(0.9),
              3: FlexColumnWidth(1.1),
              4: FlexColumnWidth(1.0),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: const TableBorder(
              horizontalInside: BorderSide(color: DashColors.grid, width: 1),
            ),
            children: [
              TableRow(
                children: [
                  o(const Text('Loại', style: dam)),
                  o(const Text('Tham chiếu', textAlign: TextAlign.right, style: dam)),
                  o(const Text('QTV chốt', textAlign: TextAlign.right, style: dam)),
                  o(const Text('Chính xác', textAlign: TextAlign.right, style: dam)),
                  o(const Text('Lệch ≤1', textAlign: TextAlign.right, style: dam)),
                ],
              ),
              for (final x in cacLoai)
                TableRow(
                  children: [
                    o(
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: DashColors.category[x['code']] ?? DashColors.neutral,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              kCategoryNames[x['code']] ?? '${x['code']}',
                              style: thuong,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    so('${Fmt.so(x['reference_samples'])}'),
                    so('${Fmt.so(x['admin_samples'])}'),
                    so(
                      '${Fmt.phanTram(x['loocv_accuracy'])}'
                      '${x['evaluated_on'] == 'admin' ? '*' : ''}',
                      dam: true,
                    ),
                    so(Fmt.phanTram(x['loocv_within_one'])),
                  ],
                ),
            ],
          ),
          if (cacLoai.any((x) => x['evaluated_on'] == 'admin'))
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                '* Chấm trên mẫu quản trị viên chốt (dữ liệu thật)',
                style: TextStyle(fontSize: 11, color: DashColors.ink3),
              ),
            ),
          if (cacK.isNotEmpty) ...[
            const DashSubtitle('Chọn k bằng kiểm định chéo (LOOCV)'),
            for (final x in cacK)
              RankBar(
                label: 'k = ${Fmt.so(x['k'])}${Fmt.so(x['k']) == kDung ? '  (đang dùng)' : ''}',
                value: Fmt.thuc(x['accuracy']) ?? 0,
                max: 1,
                color: Fmt.so(x['k']) == kDung ? DashColors.s1 : DashColors.neutral,
                trailing: Fmt.phanTram(x['accuracy'], le: 1),
              ),
          ],
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: DashColors.s1.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Đánh giá "khách quan" của KNN so với quyết định thực tế của quản trị viên xem ở thẻ '
              '"KNN so với quản trị viên" bên dưới.',
              style: TextStyle(fontSize: 12, color: DashColors.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _theMucDo() {
    final sv = _m(_m(_d!['ai'])['severity']);
    final cm = _m(sv['confusion']);
    final matTran = _l(cm['matrix']).map((h) => _l(h).map((e) => Fmt.so(e)).toList()).toList();
    final nhan = _l(cm['levels']).map((e) => kSeverityShort[e] ?? '$e').toList();

    return DashCard(
      title: 'KNN so với quản trị viên',
      subtitle: 'Mức KNN gợi ý so với mức quản trị viên chốt · ${Fmt.so(sv['samples'])} sự cố',
      info:
          '• Xét các sự cố tạo trong kỳ đã có cả mức KNN gợi ý và mức QUẢN TRỊ VIÊN chốt '
          '(không tính sự cố AI tự duyệt vì mức của chúng chính là mức KNN).\n'
          '• Mức KNN gợi ý: xem thẻ "Mô hình KNN đánh giá mức độ". Sự cố có nhiều báo cáo thì '
          'lấy mức cao nhất trong các báo cáo.\n'
          '• AI đánh giá nhẹ hơn: mức AI thấp hơn mức chốt → nguy cơ bỏ sót sự cố nguy hiểm, '
          'là chỉ số cần giảm nhất.\n'
          '• AI đánh giá nặng hơn: gây báo động thừa.\n'
          '• Ma trận: hàng = mức quản trị viên chốt, cột = mức KNN gợi ý.',
      child: Fmt.so(sv['samples']) == 0
          ? const DashEmpty('Chưa có sự cố nào được chốt mức trong kỳ')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TwoColumnGrid(
                  children: [
                    BigMetric(
                      value: Fmt.phanTram(sv['exact_rate']),
                      label: 'Trùng khớp hoàn toàn',
                      accent: DashColors.good,
                    ),
                    BigMetric(
                      value: Fmt.phanTram(sv['within_one_rate']),
                      label: 'Lệch không quá 1 mức',
                    ),
                    BigMetric(
                      value: Fmt.phanTram(sv['under_rate']),
                      label: 'KNN đánh giá nhẹ hơn',
                      caption: 'Nguy cơ bỏ sót',
                      accent: DashColors.critical,
                    ),
                    BigMetric(
                      value: Fmt.phanTram(sv['over_rate']),
                      label: 'KNN đánh giá nặng hơn',
                      caption: 'Báo động thừa',
                      accent: DashColors.warning,
                    ),
                  ],
                ),
                const DashSubtitle('Ma trận mức độ'),
                MatrixHeatmap(
                  rowLabels: nhan,
                  colLabels: nhan,
                  matrix: matTran,
                  cornerLabel: 'QTV \\ AI',
                ),
                const SizedBox(height: 6),
                const Text(
                  'Hàng: mức quản trị viên chốt · Cột: mức KNN gợi ý',
                  style: TextStyle(fontSize: 11, color: DashColors.ink3),
                ),
              ],
            ),
    );
  }

  Widget _theDiemTinCay() {
    final t = _m(_m(_d!['ai'])['trust']);
    final duyet = Fmt.thuc(t['confirmed_avg']);
    final tuChoi = Fmt.thuc(t['rejected_avg']);
    final chenh = duyet != null && tuChoi != null ? duyet - tuChoi : null;

    return DashCard(
      title: 'Điểm tin cậy của AI',
      subtitle: 'Điểm trung bình (0 – 1) theo kết quả duyệt của quản trị viên',
      info:
          '• Điểm tin cậy AI tính khi chấm ảnh: khớp loại = độ tin cậy cao nhất của vật thể đúng '
          'loại; không thấy sự cố = 0,3; thấy nhưng sai loại = 0,2.\n'
          '• Không tính lần AI lỗi và loại "Khác".\n'
          '• Chênh lệch càng lớn thì điểm AI càng tách tốt báo cáo thật và báo cáo sai, '
          'dùng được để xếp thứ tự ưu tiên duyệt.',
      child: duyet == null && tuChoi == null
          ? const DashEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RankBar(
                  label: 'Được duyệt',
                  value: duyet ?? 0,
                  max: 1,
                  color: DashColors.s1,
                  trailing:
                      '${duyet?.toStringAsFixed(2) ?? '—'} · n=${Fmt.so(t['confirmed_samples'])}',
                ),
                RankBar(
                  label: 'Bị từ chối',
                  value: tuChoi ?? 0,
                  max: 1,
                  color: DashColors.s2,
                  trailing:
                      '${tuChoi?.toStringAsFixed(2) ?? '—'} · n=${Fmt.so(t['rejected_samples'])}',
                ),
                if (chenh != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    chenh > 0
                        ? 'Báo cáo thật có điểm cao hơn ${chenh.toStringAsFixed(2)}: '
                              'điểm AI giúp đưa báo cáo đáng tin lên trước.'
                        : 'Điểm của báo cáo thật chưa cao hơn báo cáo bị từ chối: '
                              'cần xem lại ngưỡng chấm điểm.',
                    style: const TextStyle(fontSize: 12, color: DashColors.ink2, height: 1.4),
                  ),
                ],
              ],
            ),
    );
  }

  // ================= TAB 3: VẬN HÀNH =================

  Widget _theTonDong() {
    final b = _m(_d!['backlog']);
    final tuoi = _m(b['aging']);
    final han = _m(b['sla_hours']);
    final tt = _m(b['status']);
    final mauTuoi = DashColors.ordinal(4);
    final lonNhatTT = tt.values.fold<int>(0, (a, x) => Fmt.so(x) > a ? Fmt.so(x) : a);

    return DashCard(
      title: 'Tồn đọng hiện tại',
      subtitle: 'Tính tại lúc cập nhật, không phụ thuộc kỳ đang chọn',
      info:
          '• Chờ duyệt: sự cố chưa được quản trị viên duyệt. "Lâu nhất" = sự cố chờ lâu nhất.\n'
          '• Đã duyệt, chờ xử lý: sự cố đang hiện trên bản đồ, chưa đóng.\n'
          '• Quá hạn xử lý: sự cố đã duyệt nhưng chưa xử lý quá ${Fmt.so(han['danger'])} giờ '
          '(mức Nguy hiểm) hoặc ${Fmt.so(han['high'])} giờ (mức Cao), tính từ lúc duyệt. '
          'Đây là ngưỡng đề xuất, chỉnh ở HAN_XU_LY_GIO trong dashboardService.js.\n'
          '• Tuổi sự cố = thời gian từ lúc tạo đến hiện tại, chỉ tính sự cố đang mở.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnGrid(
            children: [
              BigMetric(
                value: '${Fmt.so(b['pending_review'])}',
                label: 'Chờ duyệt',
                caption: 'Lâu nhất: ${Fmt.thoiGian(b['oldest_pending_hours'])}',
                accent: DashColors.warning,
              ),
              BigMetric(
                value: '${Fmt.so(b['approved_open'])}',
                label: 'Đã duyệt, chờ xử lý',
                caption: 'Đang hiện trên bản đồ',
                accent: DashColors.s1,
              ),
              BigMetric(
                value: '${Fmt.so(b['danger_open'])}',
                label: 'Nguy hiểm đang mở',
                caption: 'Mức quản trị viên chốt',
                accent: DashColors.critical,
              ),
              BigMetric(
                value: '${Fmt.so(b['overdue'])}',
                label: 'Quá hạn xử lý',
                caption: '${Fmt.so(b['overdue_danger'])} sự cố mức Nguy hiểm',
                accent: DashColors.critical,
              ),
            ],
          ),
          const DashSubtitle('Tuổi của sự cố đang mở'),
          SegmentBar([
            SegmentPart(Fmt.so(tuoi['lt_1d']), mauTuoi[0], 'Dưới 1 ngày'),
            SegmentPart(Fmt.so(tuoi['d1_3']), mauTuoi[1], '1–3 ngày'),
            SegmentPart(Fmt.so(tuoi['d3_7']), mauTuoi[2], '3–7 ngày'),
            SegmentPart(Fmt.so(tuoi['gt_7d']), mauTuoi[3], 'Trên 7 ngày'),
          ]),
          const DashSubtitle('Toàn bộ sự cố theo trạng thái'),
          ..._tenTrangThai.entries.map(
            (e) => RankBar(
              label: e.value,
              value: Fmt.so(tt[e.key]),
              max: lonNhatTT,
              color: DashColors.s1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _theKhungGio() {
    final ds = _m(_d!['distribution']);
    final gio = _so(ds['by_hour']);
    final thu = _so(ds['by_weekday']);
    final tong = gio.fold<num>(0, (a, b) => a + b);
    String caoDiem = '';
    if (tong > 0) {
      final lonNhat = gio.reduce((a, b) => a > b ? a : b);
      final h = gio.indexOf(lonNhat);
      final thuDinh = thu.indexOf(thu.reduce((a, b) => a > b ? a : b));
      const tenThu = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'];
      caoDiem =
          'Cao điểm: $h:00 – ${h + 1}:00 ($lonNhat báo cáo) · '
          'ngày nhiều nhất: ${tenThu[thuDinh]}';
    }

    return DashCard(
      title: 'Thời điểm người dân báo cáo',
      subtitle: 'Giờ Việt Nam · $tong báo cáo trong $_tenKy',
      info:
          '• Đếm theo thời điểm gửi báo cáo, quy về giờ Việt Nam (UTC+7).\n'
          '• Dùng để bố trí người trực duyệt vào khung giờ cao điểm, rút ngắn thời gian duyệt.',
      child: tong == 0
          ? const DashEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DashSubtitle('Theo giờ trong ngày'),
                SimpleBarChart(
                  labels: List.generate(24, (i) => '${i}h'),
                  values: gio,
                  name: 'Báo cáo',
                ),
                const DashSubtitle('Theo thứ trong tuần'),
                SimpleBarChart(
                  labels: const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'],
                  values: thu,
                  name: 'Báo cáo',
                  height: 140,
                ),
                const SizedBox(height: 8),
                Text(caoDiem, style: const TextStyle(fontSize: 12, color: DashColors.ink2)),
              ],
            ),
    );
  }

  Widget _theTopSuCo() {
    final ds = _l(_d!['top_incidents']).map(_m).toList();
    return DashCard(
      title: 'Sự cố được báo nhiều nhất',
      subtitle: 'Sự cố phát sinh trong kỳ, xếp theo số người báo',
      child: ds.isEmpty
          ? const DashEmpty()
          : Column(
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _dongSuCo(i + 1, ds[i]),
                ],
              ],
            ),
    );
  }

  Widget _dongSuCo(int hang, Map<String, dynamic> x) {
    final loai = (x['category_code'] ?? 'other').toString();
    final diaChi = (x['address_text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$hang',
              style: const TextStyle(fontWeight: FontWeight.bold, color: DashColors.ink3),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: (DashColors.category[loai] ?? DashColors.neutral).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              kCategoryIcons[loai] ?? Icons.report,
              size: 18,
              color: DashColors.category[loai] ?? DashColors.neutral,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${kCategoryNames[loai] ?? loai} · ${Fmt.so(x['report_count'])} người báo',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: DashColors.ink,
                  ),
                ),
                Text(
                  diaChi.isEmpty ? 'Chưa có địa chỉ' : diaChi,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                ),
                Text(
                  '${_tenTrangThai[x['status']] ?? x['status']} · tạo ${Fmt.ngay(x['created_at'])}',
                  style: const TextStyle(fontSize: 11, color: DashColors.ink3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          SeverityChip(
            severity: x['severity']?.toString(),
            aiSeverity: x['ai_severity']?.toString(),
          ),
        ],
      ),
    );
  }

  Widget _theTopNguoiDan() {
    final ds = _l(_d!['top_reporters']).map(_m).toList();
    return DashCard(
      title: 'Người dân tích cực',
      subtitle: 'Xếp theo số báo cáo được duyệt trong kỳ',
      info:
          '• Tỉ lệ duyệt = báo cáo được duyệt ÷ (được duyệt + bị từ chối) của người đó.\n'
          '• Dùng để ghi nhận người dân đóng góp tốt; người có tỉ lệ từ chối cao được đánh dấu '
          '"Nghi spam" ở màn Quản lý tài khoản.',
      child: ds.isEmpty
          ? const DashEmpty()
          : Column(
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _dongNguoiDan(i + 1, ds[i]),
                ],
              ],
            ),
    );
  }

  Widget _dongNguoiDan(int hang, Map<String, dynamic> x) {
    final ten = (x['name'] ?? '').toString();
    final anh = (x['avatar_url'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$hang',
              style: const TextStyle(fontWeight: FontWeight.bold, color: DashColors.ink3),
            ),
          ),
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.blueGrey,
            backgroundImage: anh.isEmpty ? null : NetworkImage(AppConfig.imageUrl(anh)),
            child: anh.isEmpty
                ? Text(
                    ten.isEmpty ? '?' : ten[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ten,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: DashColors.ink,
                  ),
                ),
                if ((x['username'] ?? '').toString().isNotEmpty)
                  Text(
                    '@${x['username']}',
                    style: const TextStyle(fontSize: 12, color: DashColors.ink3),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${Fmt.so(x['confirmed'])}/${Fmt.so(x['total'])} được duyệt',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: DashColors.ink,
                ),
              ),
              Text(
                'Tỉ lệ duyệt ${Fmt.phanTram(x['approval_rate'])}',
                style: const TextStyle(fontSize: 11, color: DashColors.ink2),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chanTrang() {
    final t = _m(_d!['totals']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        children: [
          Text(
            'Toàn hệ thống: ${Fmt.so(t['users'])} tài khoản (${Fmt.so(t['locked_users'])} bị khóa) · '
            '${Fmt.so(t['reports'])} báo cáo · ${Fmt.so(t['incidents'])} sự cố',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: DashColors.ink3),
          ),
          const SizedBox(height: 4),
          Text(
            'Cập nhật lúc ${Fmt.gioPhut(_d!['generated_at'])} ${Fmt.ngay(_d!['generated_at'])} · '
            'giờ Việt Nam',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: DashColors.ink3),
          ),
        ],
      ),
    );
  }
}
