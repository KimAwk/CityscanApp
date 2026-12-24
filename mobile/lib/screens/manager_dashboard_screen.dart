import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart'; // [PHIÊN 27] bản đồ sự cố đang mở
import 'package:latlong2/latlong.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/assistant_chat_sheet.dart'; // [PHIÊN 14E] trợ lý điều hành AI
import '../widgets/dashboard_charts.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/severity_chip.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import 'moderator_log_screen.dart'; // [PHIÊN 25]
import 'incident_detail_screen.dart'; // [PHIÊN 27]
import '../widgets/lop_ban_do.dart'; // [PHIÊN 27]
import '../services/xuat_bao_cao_pdf.dart'; // [PHIÊN 26]

// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH - CHỈ BAN QUẢN LÝ
// [PHIÊN 14B] Làm lại theo góp ý:
//   - Lọc theo Tháng + Năm (mặc định tháng này), kèm nút xem nhanh 7 ngày qua
//   - 2 thẻ chính to có biểu đồ tròn: Báo cáo nhận trong kỳ · Báo cáo đang tồn (chưa xử lý)
//   - Các thẻ phụ: đã xử lý, AI nhận diện đúng, nguy hiểm đang mở, thời gian xử lý TB,
//     tỉ lệ được duyệt, hoàn tất gửi phản ánh
//   - Biểu đồ đường 2 đường theo tháng: báo cáo nhận và báo cáo đã xử lý
//   - Báo cáo theo loại sự cố, theo khu vực (bảng + biểu đồ tròn)
//   - Tiến độ người dân gửi phản ánh (thanh % từng bước, AI nhận diện ngay khi gửi)
// [PHIÊN 14D] Gọn lại cho Ban quản lý: chỉ giữ số liệu vận hành quan trọng (bỏ thẻ kỹ thuật như KNN,
//             ma trận nhầm lẫn, điểm tin cậy); bộ lọc thêm "So sánh 2 tháng" và "Khoảng ngày" tùy chọn
// [PHIÊN 14E] Nút nổi "Trợ lý điều hành" (góc dưới phải): chat với AI (Google Gemini) về đúng số liệu
//             đang xem: điểm nóng, việc nên làm trước, cách xử lý sự cố, đề xuất cho Ban quản lý
// 3 tab: Tổng quan · Người dân & AI · Vận hành. Mỗi thẻ có nút (i) giải thích ngắn gọn
// [PHIÊN 21] Thêm luồng 4 vai trò: thẻ "Luồng xử lý" ở Tổng quan, tab "Xử lý" (thời gian nhận / sửa,
//            đúng hạn, nghiệm thu, nhân viên hiện trường) và tab "Kiểm duyệt" (vi phạm, tài khoản bị
//            khóa quyền gửi, kiểm tra chéo kiểm duyệt viên). 5 tab, vuốt ngang được
// [PHIÊN 26] Gọn lại còn 4 tab: Tổng quan · Xử lý sự cố · Kiểm duyệt · Người dân & AI
//   - Thẻ mới "Cần xử lý ngay" ở đầu: việc gấp (quá hạn, chờ nghiệm thu, kiểm duyệt viên bị gắn cờ,
//     yêu cầu kiểm tra lại...), chạm vào để sang tab liên quan
//   - "Điểm nổi bật" lên thứ 2, chỉ giữ nhận xét (việc gấp đã nằm ở "Cần xử lý ngay")
//   - Chỉ số chính còn 4 ô; chỉ số AI chuyển sang tab Người dân & AI
//   - Bỏ thẻ trùng: Luồng xử lý ở Tổng quan, Tồn đọng hiện tại, Sự cố mới theo mức độ,
//     Lượt gửi gần đây; bảng so sánh chỉ hiện khi chọn "So sánh 2 tháng"
//   - Thống nhất chữ: "báo cáo" (người dân gửi) · "sự cố" (nhiều báo cáo cùng chỗ gộp lại)
//   - Chỉ số chính thêm "Xử lý đúng hạn" (có so với kỳ trước); tỉ lệ duyệt + thời gian kiểm duyệt
//     sang tab Kiểm duyệt
//   - Nút "Xuất PDF" trên thanh tiêu đề: báo cáo A4 đúng kỳ đang xem (services/xuat_bao_cao_pdf.dart)
class ManagerDashboardScreen extends StatefulWidget {
  const ManagerDashboardScreen({super.key});

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  // [PHIÊN 15] Bỏ "30 ngày" (trùng với xem theo tháng), chỉ giữ xem nhanh 7 ngày
  static const Map<String, String> _cacKhoangNhanh = {'7d': '7 ngày qua'};

  static const Map<String, String> _tenTrangThai = {
    'pending_review': 'Chờ duyệt',
    'approved': 'Chờ nhận việc', // [PHIÊN 21]
    'in_progress': 'Đang xử lý',
    'pending_verification': 'Chờ nghiệm thu',
    'resolved': 'Đã xử lý',
    'rejected': 'Đã từ chối',
    'expired': 'Hết hạn',
  };

  // Màu các phần trong biểu đồ tròn "Báo cáo nhận": thứ tự cố định theo trạng thái
  static const List<(String, String, Color)> _phanTrangThaiBaoCao = [
    ('pending', 'Chờ duyệt', DashColors.s4),
    ('waiting', 'Chờ xử lý', DashColors.s1),
    ('resolved', 'Đã xử lý', DashColors.s3),
    ('rejected', 'Bị từ chối', DashColors.neutral),
  ];

  // [PHIÊN 14D] Bộ lọc có 4 chế độ: theo tháng · so sánh 2 tháng · khoảng ngày tùy chọn · xem nhanh
  _CheDo _cheDo = _CheDo.thang;
  late int _nam; // tháng đang xem (chế độ theo tháng / so sánh)
  late int _thang;
  late int _namSS; // tháng đem ra so sánh
  late int _thangSS;
  late DateTimeRange _khoangNgay; // chế độ khoảng ngày
  String _khoangNhanh = '7d'; // chế độ xem nhanh: 7d | 30d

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
    final truoc = DateTime(nay.year, nay.month - 1);
    _namSS = truoc.year;
    _thangSS = truoc.month;
    _khoangNgay = DateTimeRange(
      start: DateTime(nay.year, nay.month, 1),
      end: DateTime(nay.year, nay.month, nay.day),
    );
    _tai();
  }

  // [PHIÊN 14E] Cuộc trò chuyện với trợ lý, giữ lại trong lúc màn hình còn mở
  final HoiThoaiTroLy _troLy = HoiThoaiTroLy();

  // Tham số kỳ đang xem (dùng chung cho Dashboard và trợ lý)
  Map<String, String> get _thamSoKy => switch (_cheDo) {
    _CheDo.thang => {'month': _maThang},
    _CheDo.soSanh => {'month': _maThang, 'compare': _maThangSS},
    _CheDo.khoang => {'from': _maNgay(_khoangNgay.start), 'to': _maNgay(_khoangNgay.end)},
    _CheDo.nhanh => {'range': _khoangNhanh},
  };

  void _moTroLy({String? cauHoi}) {
    final ky = _thamSoKy;
    moTroLyDieuHanh(
      context,
      hoiThoai: _troLy,
      ky: ky,
      khoaKy: ky.entries.map((e) => '${e.key}=${e.value}').join('&'),
      tenKy: _d == null ? 'kỳ đang xem' : _tenKy,
      cauHoiDau: cauHoi,
    );
  }

  // Số việc cần chú ý (dòng cảnh báo trong "Điểm nổi bật") để hiện trên nút trợ lý
  int get _soCanhBao =>
      _l(_d?['highlights'])
          .where((h) => h is Map && ['critical', 'warning'].contains(h['type']))
          .length;

  static String _hai(int n) => n.toString().padLeft(2, '0');
  String get _maThang => '$_nam-${_hai(_thang)}';
  String get _maThangSS => '$_namSS-${_hai(_thangSS)}';
  static String _maNgay(DateTime d) => '${d.year}-${_hai(d.month)}-${_hai(d.day)}';
  static String _ngayNgan(DateTime d) => '${_hai(d.day)}/${_hai(d.month)}/${d.year}';

  Future<void> _tai() async {
    final lan = ++_lanTai;
    setState(() {
      _dangTai = true;
      _loi = null;
    });
    final kq = switch (_cheDo) {
      _CheDo.thang => await ApiService.getDashboard(month: _maThang),
      _CheDo.soSanh => await ApiService.getDashboard(month: _maThang, compare: _maThangSS),
      _CheDo.khoang => await ApiService.getDashboard(
        from: _maNgay(_khoangNgay.start),
        to: _maNgay(_khoangNgay.end),
      ),
      _CheDo.nhanh => await ApiService.getDashboard(range: _khoangNhanh),
    };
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
      hienThongBaoNhanh(context, _loi!, loai: LoaiThongBao.loi); // [PHIÊN 16]
    }
  }

  void _chonThang(int nam, int thang) {
    setState(() {
      _nam = nam;
      _thang = thang;
    });
    _tai();
  }

  void _chonThangSS(int nam, int thang) {
    setState(() {
      _namSS = nam;
      _thangSS = thang;
    });
    _tai();
  }

  void _chonCheDo(_CheDo cheDo, {String? khoangNhanh}) {
    setState(() {
      _cheDo = cheDo;
      if (khoangNhanh != null) _khoangNhanh = khoangNhanh;
    });
    _tai();
  }

  // [PHIÊN 14D] Chọn khoảng ngày trên lịch (có thể qua nhiều tháng)
  Future<void> _chonKhoangNgay() async {
    final nay = DateTime.now();
    final homNay = DateTime(nay.year, nay.month, nay.day);
    final chon = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: homNay,
      initialDateRange: _khoangNgay.end.isAfter(homNay)
          ? DateTimeRange(start: _khoangNgay.start, end: homNay)
          : _khoangNgay,
      locale: const Locale('vi'),
      helpText: 'Chọn khoảng ngày cần xem',
      saveText: 'Xem',
      fieldStartLabelText: 'Từ ngày',
      fieldEndLabelText: 'Đến ngày',
    );
    if (chon == null || !mounted) return;
    setState(() {
      _khoangNgay = chon;
      _cheDo = _CheDo.khoang;
    });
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

  // Kỳ đang xem tính theo tháng (theo tháng hoặc so sánh 2 tháng)
  bool get _theoThang => ['month', 'compare'].contains(_ky['kind']);

  // Kỳ so sánh, dùng trong chú thích: "cùng kỳ tháng 10/2026" / "tháng 10/2026" / "kỳ liền trước"
  String get _soVoi {
    if (!_theoThang) return (_ky['previous_label'] ?? 'kỳ liền trước').toString();
    return _ky['same_period'] == true
        ? 'cùng kỳ ${_ky['previous_label']}'
        : '${_ky['previous_label']}';
  }

  // Tên ngắn cho cột bảng so sánh: "T10/2026" hoặc "Kỳ này"
  String _tenCot(bool kyNay) {
    if (!_theoThang) return kyNay ? 'Kỳ này' : 'Kỳ trước';
    final ten = (kyNay ? _ky['label'] : _ky['previous_label']).toString();
    return ten.replaceFirst('tháng ', 'T');
  }

  // ================= KHUNG MÀN HÌNH =================

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4, // [PHIÊN 26]
      child: Scaffold(
        backgroundColor: DashColors.page,
        appBar: AppBar(
          title: const Text('Dashboard điều hành'),
          actions: [
            // [PHIÊN 26] Xuất báo cáo PDF theo kỳ đang xem
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: 'Xuất báo cáo PDF',
              onPressed: _d == null || _dangTai ? null : () => XuatBaoCaoPdf.moMenu(context, _d!),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
              onPressed: _dangTai ? null : _tai,
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Tổng quan'),
              Tab(text: 'Xử lý sự cố'), // [PHIÊN 26]
              Tab(text: 'Kiểm duyệt'),
              Tab(text: 'Người dân & AI'),
            ],
          ),
        ),
        // [PHIÊN 14E] Nút mở trợ lý điều hành AI, có số việc cần chú ý
        floatingActionButton: _d == null
            ? null
            : Badge(
                isLabelVisible: _soCanhBao > 0,
                label: Text('$_soCanhBao'),
                backgroundColor: DashColors.critical,
                offset: const Offset(-2, 2),
                child: FloatingActionButton(
                  heroTag: 'tro_ly_dieu_hanh',
                  tooltip: 'Trợ lý điều hành AI',
                  onPressed:
                      _moTroLy, // [PHIÊN 15] màu lấy theo theme: nền nhựa đường, biểu tượng vàng
                  child: const Icon(Icons.auto_awesome_rounded),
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
    height: 38,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: dangChon ? AppColors.xanhNhat : DashColors.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: dangChon ? const Color(0xFFB9CCF3) : AppColors.vien),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: items,
        onChanged: onChanged,
        isDense: true,
        borderRadius: BorderRadius.circular(14),
        style: const TextStyle(
          fontFamily: AppTheme.font,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.xanhDam,
        ),
      ),
    ),
  );

  // Ô chọn Tháng + Năm (dùng chung cho tháng đang xem và tháng so sánh)
  Widget _oThangNam({
    required int nam,
    required int thang,
    required List<int> cacNam,
    required void Function(int nam, int thang) onChon,
  }) {
    final nay = DateTime.now();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _oChon<int>(
          value: thang,
          dangChon: true,
          items: [
            for (var t = 1; t <= 12; t++)
              DropdownMenuItem(
                value: t,
                // Tháng chưa tới thì không chọn được
                enabled: nam < nay.year || t <= nay.month,
                child: Text('Tháng $t'),
              ),
          ],
          onChanged: (t) {
            if (t != null) onChon(nam, t);
          },
        ),
        const SizedBox(width: 6),
        _oChon<int>(
          value: nam,
          dangChon: true,
          items: cacNam.map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
          onChanged: (n) {
            if (n == null) return;
            // Năm nay mà đang chọn tháng chưa tới thì lùi về tháng hiện tại
            onChon(n, n == nay.year && thang > nay.month ? nay.month : thang);
          },
        ),
      ],
    );
  }

  Widget _chipCheDo(String chu, bool chon, VoidCallback onChon, {IconData? icon}) => ChoiceChip(
    avatar: icon == null ? null : Icon(icon, size: 16),
    label: Text(chu),
    visualDensity: VisualDensity.compact,
    selected: chon,
    showCheckmark: false,
    onSelected: (_) => onChon(),
  );

  Widget _thanhLoc() {
    final nay = DateTime.now();
    final cacNam = {
      ..._l(_ky['available_years']).map((e) => Fmt.so(e)),
      nay.year,
      _nam,
      _namSS,
    }.toList()..sort((a, b) => b.compareTo(a));

    // Hàng 2: ô chọn theo chế độ đang dùng
    final Widget? chiTiet = switch (_cheDo) {
      _CheDo.thang => _oThangNam(nam: _nam, thang: _thang, cacNam: cacNam, onChon: _chonThang),
      _CheDo.soSanh => Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _oThangNam(nam: _nam, thang: _thang, cacNam: cacNam, onChon: _chonThang),
          const Text('so với', style: TextStyle(fontSize: 13, color: DashColors.ink2)),
          _oThangNam(nam: _namSS, thang: _thangSS, cacNam: cacNam, onChon: _chonThangSS),
        ],
      ),
      _CheDo.khoang => OutlinedButton.icon(
        onPressed: _chonKhoangNgay,
        icon: const Icon(Icons.date_range, size: 18),
        label: Text('${_ngayNgan(_khoangNgay.start)}  →  ${_ngayNgan(_khoangNgay.end)}'),
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
      ),
      _CheDo.nhanh => null,
    };

    // [PHIÊN 27] Trải hết bề ngang; màn rộng (web) thì ô chọn tháng nằm cùng hàng với các nút chế độ
    final rong = MediaQuery.sizeOf(context).width >= 1100;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: DashColors.card,
        border: Border(bottom: BorderSide(color: AppColors.vien)),
      ),
      padding: EdgeInsets.fromLTRB(rong ? 24 : 14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rong)
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _nutCheDo(),
                ?chiTiet,
              ],
            )
          else ...[
          _nutCheDo(),
          if (chiTiet != null) ...[const SizedBox(height: 8), chiTiet],
          ],
          const SizedBox(height: 6),
          Text(
            _d == null
                ? 'Đang tải số liệu...'
                : 'Đang xem: $_tenKy'
                      '${_ky['kind'] != 'custom' ? ' (${Fmt.ngay(_ky['from'], coNam: false)} – ${Fmt.ngay(_ky['to'])})' : ''}'
                      ', so với $_soVoi',
            style: const TextStyle(fontSize: 12.5, color: DashColors.ink2),
          ),
        ],
      ),
    );
  }

  // Các nút chọn chế độ xem (Theo tháng, So sánh 2 tháng, Khoảng ngày, 7 ngày qua...)
  Widget _nutCheDo() {
    return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chipCheDo(
                  'Theo tháng',
                  _cheDo == _CheDo.thang,
                  () => _chonCheDo(_CheDo.thang),
                  icon: Icons.calendar_month,
                ),
                const SizedBox(width: 6),
                _chipCheDo(
                  'So sánh 2 tháng',
                  _cheDo == _CheDo.soSanh,
                  () => _chonCheDo(_CheDo.soSanh),
                  icon: Icons.compare_arrows,
                ),
                const SizedBox(width: 6),
                _chipCheDo(
                  'Khoảng ngày',
                  _cheDo == _CheDo.khoang,
                  _chonKhoangNgay,
                  icon: Icons.date_range,
                ),
                for (final e in _cacKhoangNhanh.entries) ...[
                  const SizedBox(width: 6),
                  _chipCheDo(
                    e.value,
                    _cheDo == _CheDo.nhanh && _khoangNhanh == e.key,
                    () => _chonCheDo(_CheDo.nhanh, khoangNhanh: e.key),
                  ),
                ],
              ],
            ),
          );
  }

  Widget _noiDung() {
    if (_d == null) {
      if (_loi == null) return const DanhSachXuong(anh: 0, soThe: 4); // [PHIÊN 16]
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
    // [PHIÊN 26] 4 tab, việc cần làm lên đầu
    return TabBarView(
      children: [
        // [PHIÊN 27] _Hang: các thẻ đặt cạnh nhau trên màn rộng (điện thoại vẫn xếp dọc theo thứ tự)
        _tab([
          if (_ky['kind'] == 'compare') _ToanBo(_theSoSanh()),
          _Hang([_theCanXuLy(), _theNoiBat()]),
          _Hang([_theBaoCaoNhan(), _theBaoCaoTon()]),
          _ToanBo(_nhanMuc('Chỉ số chính', _infoKpi())),
          _ToanBo(_luoiKpi()),
          _theXuHuongThang(),
          _Hang([_theTheoLoai(), _theKhuVuc()]),
          _theBanDoSuCo(), // [PHIÊN 27]
          _Cuoi(_chanTrang()),
        ]),
        _tab([
          _theLuongXuLy(),
          _Hang([_theQuaHan(), _theHieuQuaXuLy()]),
          _Hang([_theNghiemThu(), _theNhanVien()]),
          _theTopSuCo(),
          _Cuoi(_chanTrang()),
        ]),
        _tab([
          _ToanBo(_nhanMuc('Chỉ số kiểm duyệt', _infoKpiKiemDuyet())),
          _ToanBo(_luoiKpiKiemDuyet()),
          _Hang([_theViPham(), _theKiemDuyetVien()]),
          _Cuoi(_chanTrang()),
        ]),
        _tab([
          _ToanBo(_nhanMuc('Chỉ số AI', _infoKpiAI())),
          _ToanBo(_luoiKpiAI()),
          _Hang([_theTienDoGui(), _theAIKhiGui()]),
          _Hang([_theTuDuyet(), _theChatLuongAI()]),
          _Hang([_theKhungGio(), _theTopNguoiDan()]),
          _Cuoi(_chanTrang()),
        ]),
      ],
    );
  }

  Widget _tab(List<Widget> cacThe) => RefreshIndicator(
    onRefresh: _tai,
    // Chừa chỗ dưới cùng cho nút trợ lý để không che thẻ cuối
    // [PHIÊN 16] Các thẻ hiện lần lượt khi mở tab / đổi kỳ
    // [PHIÊN 27] Màn rộng (web): tiêu đề + ô chỉ số trải hết bề ngang ở đầu, các cặp thẻ (_Hang) nằm
    //   cạnh nhau theo từng hàng (thẻ cùng chủ đề đứng cạnh nhau, không lệch cột), thẻ lớn trải ngang
    child: LayoutBuilder(
      builder: (context, c) {
        var k = 0;
        Widget hien(Widget w) => XuatHien.thuTu(k, key: ValueKey('${_tenKy}_${k++}'), child: w);

        if (c.maxWidth < 1100) {
          final phang = [for (final w in cacThe) ...(w is _Hang ? w.the : [w])];
          return ListView(
            padding: const EdgeInsets.only(top: 6, bottom: 88),
            children: [for (final w in phang) hien(w)],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
          children: [
            for (final w in cacThe)
              if (w is _ToanBo) hien(w),
            for (final w in cacThe)
              if (w is _Hang)
                hien(Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final t in w.the) Expanded(child: t)],
                ))
              else if (w is! _ToanBo && w is! _Cuoi)
                hien(w),
            for (final w in cacThe)
              if (w is _Cuoi) hien(w),
          ],
        );
      },
    ),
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
      title: _ky['kind'] == 'custom'
          ? 'Báo cáo nhận trong kỳ'
          : 'Báo cáo nhận trong ${_theoThang ? _tenKy : _tenKy.replaceAll(' qua', '')}',
      value: '$tong',
      delta: DeltaText(kpi: kpi, better: 0, compact: true),
      caption: '${_soVoi[0].toUpperCase()}${_soVoi.substring(1)}: ${_soNguyen(kpi['previous'])}',
      chart: DonutChart(slices: phan, size: 120, centerValue: '$tong', centerLabel: 'báo cáo'),
      legend: DonutLegend(phan, hideZero: true),
      info:
          '• Số báo cáo người dân gửi trong kỳ đang xem.\n'
          '• Biểu đồ tròn: các báo cáo đó hiện đang ở đâu: chờ duyệt, chờ xử lý, đã xử lý hay '
          'bị từ chối. Chạm vào biểu đồ để xem từng phần.\n'
          '• Con số nhỏ bên dưới là số của $_soVoi để so sánh.',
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
          '• Báo cáo đã nhận nhưng sự cố chưa được khắc phục: đang chờ duyệt, hoặc đã duyệt và '
          'đang chờ xử lý.\n'
          '• Tính tại thời điểm hiện tại nên không đổi theo bộ lọc.\n'
          '• Biểu đồ tròn chia theo mức độ nguy hiểm để biết phần nào cần ưu tiên xử lý trước.',
    );
  }

  String _infoKpi() =>
      '• Mỗi ô có so sánh với $_soVoi: xanh là tốt lên, đỏ là xấu đi.\n'
      '• Báo cáo đã xử lý: báo cáo thuộc sự cố được khắc phục xong trong kỳ.\n'
      '• Thời gian xử lý trung bình: từ lúc có báo cáo đầu tiên đến lúc sự cố được khắc phục.\n'
      '• Xử lý đúng hạn: trong các sự cố đóng qua nghiệm thu trong kỳ, phần đóng trước hạn theo '
      'mức độ (hạn tính từ lúc duyệt).\n'
      '• Người dân tham gia: số người đã gửi ít nhất 1 báo cáo trong kỳ.\n'
      '• Chỉ số kiểm duyệt và AI xem ở tab tương ứng.';

  String _infoKpiKiemDuyet() =>
      '• Mỗi ô có so sánh với $_soVoi.\n'
      '• Tỉ lệ được duyệt: phần báo cáo được duyệt trong số báo cáo đã duyệt hoặc từ chối.\n'
      '• Thời gian kiểm duyệt: từ lúc người dân gửi đến lúc kiểm duyệt viên duyệt (trung vị), '
      'không tính báo cáo AI tự duyệt.';

  Widget _luoiKpiKiemDuyet() {
    Map<String, dynamic> kpi(String key) => _kpi(key);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: TwoColumnGrid(
        children: [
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
            icon: Icons.fact_check_outlined,
            iconColor: DashColors.s4,
            label: 'Thời gian kiểm duyệt',
            value: Fmt.thoiGian(kpi('median_review_hours')['value']),
            delta: DeltaText(kpi: kpi('median_review_hours'), better: -1, compact: true),
            caption: 'Trung vị, không tính AI tự duyệt',
          ),
        ],
      ),
    );
  }

  String _infoKpiAI() =>
      '• Mỗi ô có so sánh với $_soVoi: xanh là tốt lên, đỏ là xấu đi.\n'
      '• AI nhận diện đúng: trong các báo cáo kiểm duyệt viên đã kiểm tra, AI đoán đúng loại '
      'sự cố bao nhiêu phần trăm. Báo cáo AI tự duyệt chỉ được tính khi kiểm duyệt viên mở sự cố ra '
      'xác nhận lại (lấy kết quả AI để chấm chính AI thì luôn đúng 100%).\n'
      '• AI tự động duyệt: phần báo cáo AI duyệt ngay, không cần kiểm duyệt viên.\n'
      '• Tỉ lệ người dân hoàn tất gửi báo cáo xem ở thẻ Tiến độ bên dưới.';

  Map<String, dynamic> _kpi(String key) => _m(_m(_d!['kpis'])[key]);

  Widget _luoiKpi() {
    Map<String, dynamic> kpi(String key) => _kpi(key);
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
            icon: Icons.timer_outlined,
            iconColor: DashColors.s4,
            label: 'Thời gian xử lý trung bình',
            value: Fmt.thoiGian(kpi('avg_resolve_hours')['value']),
            delta: DeltaText(kpi: kpi('avg_resolve_hours'), better: -1, compact: true),
            caption: 'Trung vị ${Fmt.thoiGian(kpi('median_resolve_hours')['value'])}',
          ),
          KpiTile(
            icon: Icons.alarm_on_outlined,
            iconColor: DashColors.good,
            label: 'Xử lý đúng hạn',
            value: Fmt.phanTram(kpi('on_time_rate')['value']),
            ratio: Fmt.thuc(kpi('on_time_rate')['value']),
            delta: DeltaText(kpi: kpi('on_time_rate'), better: 1, laTiLe: true, compact: true),
            caption: (kpi('on_time_samples')['value'] ?? 0) == 0
                ? 'Chưa có việc nào đóng qua nghiệm thu'
                : 'Trên ${_soNguyen(kpi('on_time_samples')['value'])} việc nghiệm thu xong',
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

  Widget _luoiKpiAI() {
    Map<String, dynamic> kpi(String key) => _kpi(key);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: TwoColumnGrid(
        children: [
          KpiTile(
            icon: Icons.image_search,
            iconColor: DashColors.s1,
            label: 'AI nhận diện đúng',
            value: Fmt.phanTram(kpi('ai_accuracy')['value']),
            ratio: Fmt.thuc(kpi('ai_accuracy')['value']),
            delta: DeltaText(kpi: kpi('ai_accuracy'), better: 1, laTiLe: true, compact: true),
            caption: (kpi('ai_samples')['value'] ?? 0) == 0
                ? 'Chưa có báo cáo nào được kiểm duyệt viên xác nhận'
                : 'Trên ${_soNguyen(kpi('ai_samples')['value'])} báo cáo đã xác nhận',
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
        ],
      ),
    );
  }

  // [PHIÊN 26] CẦN XỬ LÝ NGAY: gom các việc gấp, chạm vào để sang tab liên quan
  Widget _theCanXuLy() {
    final viec = viecCanXuLy(_d!); // dùng chung với báo cáo PDF

    return DashCard(
      title: 'Cần xử lý ngay',
      subtitle: 'Tính tại lúc cập nhật · chạm vào 1 dòng để xem chi tiết',
      info:
          '• Gom các việc Ban quản lý nên xem trước: sự cố quá hạn, việc chờ nghiệm thu, báo cáo '
          'chờ duyệt quá 1 ngày, kiểm duyệt viên bị hệ thống gắn cờ, yêu cầu kiểm tra lại của người '
          'dân bị khóa.\n'
          '• Dòng đỏ là gấp nhất. Không phụ thuộc kỳ đang chọn.',
      child: viec.isEmpty
          ? const HighlightRow(type: 'good', text: 'Không có việc gấp, mọi sự cố đều trong hạn')
          : Builder(
              builder: (ctx) => Column(
                children: [
                  for (final (muc, noiDung, tab) in viec)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => DefaultTabController.of(ctx).animateTo(tab),
                      child: Row(
                        children: [
                          Expanded(child: HighlightRow(type: muc, text: noiDung)),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: DashColors.ink3),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _theNoiBat() {
    // [PHIÊN 26] Dòng việc gấp (action) đã nằm ở "Cần xử lý ngay"
    final ds = _l(_d!['highlights']).map(_m).where((h) => h['action'] != true).toList();
    return DashCard(
      title: 'Điểm nổi bật',
      subtitle: 'Hệ thống tự rút ra từ số liệu $_tenKy',
      // [PHIÊN 14E] Hỏi trợ lý nên làm gì từ các điểm nổi bật
      trailing: TextButton.icon(
        onPressed: () =>
            _moTroLy(cauHoi: 'Từ các điểm nổi bật kỳ này, Ban quản lý nên làm gì trước?'),
        icon: const Icon(Icons.auto_awesome_rounded, size: 16, color: kMauTroLy),
        label: const Text('Hỏi trợ lý', style: TextStyle(color: kMauTroLy)),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      ),
      info:
          'Hệ thống tự tóm tắt những điều đáng chú ý nhất của kỳ đang xem: báo cáo tăng hay giảm, '
          'lượng báo cáo còn tồn, người dân có gửi trọn vẹn không, AI làm tốt đến đâu, sự cố nguy '
          'hiểm bị để quá lâu, khu vực có nhiều báo cáo nhất. Việc gấp xem ở thẻ "Cần xử lý ngay".',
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
          '• Hiện các tháng của năm đang xem.\n'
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
          '• 4 loại sự cố: ổ gà, sụt lún, cây đổ, nứt đường.\n'
          '• Thanh nhạt = số báo cáo nhận; phần đậm = số đã được xử lý.\n'
          '• Số bên phải: tổng nhận · chiếm bao nhiêu phần trăm.',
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
  // [PHIÊN 27] BẢN ĐỒ SỰ CỐ ĐANG MỞ: Ban quản lý thấy ngay sự cố nằm ở đâu, chỗ nào dày, chỗ nào quá hạn
  Widget _theBanDoSuCo() {
    final ds = [
      for (final x in _l(_d!['open_map']).map(_m))
        if (x['lat'] is num && x['lng'] is num) x,
    ];
    final soQuaHan = ds.where((x) => x['overdue'] == true).length;
    final diem = [for (final x in ds) LatLng((x['lat'] as num).toDouble(), (x['lng'] as num).toDouble())];
    return DashCard(
      title: 'Bản đồ sự cố đang mở',
      subtitle: ds.isEmpty
          ? 'Tính tại lúc cập nhật'
          : '${ds.length} sự cố chưa xử lý xong · $soQuaHan quá hạn · chạm 1 điểm để xem chi tiết',
      info: '• Tính tại thời điểm hiện tại, không phụ thuộc kỳ đang chọn.\n'
          '• Gồm sự cố chờ duyệt, chờ nhận việc, đang xử lý, chờ nghiệm thu.\n'
          '• Màu chấm theo mức độ; viền đỏ đậm là sự cố đã quá hạn xử lý.\n'
          '• Kéo để di chuyển, bấm đúp để phóng to.',
      child: ds.isEmpty
          ? const DashEmpty('Không có sự cố nào đang mở')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 380,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: diem.first,
                        initialZoom: 15,
                        initialCameraFit: diem.length >= 2
                            ? CameraFit.coordinates(
                                coordinates: diem,
                                padding: const EdgeInsets.all(40),
                                maxZoom: 16,
                              )
                            : null,
                        // Cuộn chuột để cuộn trang, không phóng bản đồ (tránh "kẹt" khi cuộn dashboard)
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate & ~InteractiveFlag.scrollWheelZoom,
                        ),
                      ),
                      children: [
                        lopNenBanDo(),
                        MarkerLayer(
                          markers: [
                            for (var i = ds.length - 1; i >= 0; i--) // nguy hiểm vẽ sau cùng (nằm trên)
                              Marker(
                                point: diem[i],
                                width: 24,
                                height: 24,
                                child: Tooltip(
                                  message: '${kCategoryNames['${ds[i]['category_code']}'] ?? 'Sự cố'}'
                                      ' · ${kSeverityNames['${ds[i]['severity']}'] ?? 'Chưa có mức'}'
                                      '${ds[i]['overdue'] == true ? ' · quá hạn' : ''}',
                                  child: GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => IncidentDetailScreen(incidentId: '${ds[i]['id']}'),
                                      ),
                                    ),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: kSeverityColors['${ds[i]['severity']}'] ?? DashColors.ink3,
                                        border: Border.all(
                                          color: ds[i]['overdue'] == true ? const Color(0xFFB00020) : Colors.white,
                                          width: ds[i]['overdue'] == true ? 3.5 : 2.5,
                                        ),
                                        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        ghiNguonBanDo(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (final m in const ['danger', 'high', 'medium', 'low'])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(color: kSeverityColors[m], shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${kSeverityNames[m]}: ${ds.where((x) => x['severity'] == m).length}',
                            style: const TextStyle(fontSize: 12.5, color: DashColors.ink2),
                          ),
                        ],
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFB00020), width: 2.5),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text('Quá hạn: $soQuaHan', style: const TextStyle(fontSize: 12.5, color: DashColors.ink2)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
    );
  }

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
          '• Khu vực lấy từ địa chỉ trong báo cáo (Quận/Huyện, địa chỉ mới thì lấy Phường). '
          'Không đọc được thì ghi "Chưa rõ".\n'
          '• Đang tồn: báo cáo chưa xử lý xong. Tỉ lệ xử lý: phần báo cáo hợp lệ đã xử lý xong.\n'
          '• Hiện 6 khu vực nhiều báo cáo nhất, còn lại gộp vào "Khu vực khác".',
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
                // [PHIÊN 27] Chỉ 1 khu vực thì biểu đồ tròn 100% không thêm thông tin: ẩn
                if (ds.length >= 2) ...[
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
      ('Thời gian kiểm duyệt', 'median_review_hours', 2, -1),
      ('Thời gian xử lý TB', 'avg_resolve_hours', 2, -1),
      ('Xử lý đúng hạn', 'on_time_rate', 1, 1),
      ('Hoàn tất gửi báo cáo', 'submission_rate', 1, 1),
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
      title: _ky['kind'] == 'compare' ? 'So sánh 2 tháng' : 'So sánh với kỳ trước',
      subtitle: '$_tenKy so với $_soVoi',
      info:
          '• So sánh 2 tháng: tháng chọn trước so với tháng chọn sau. Nếu tháng đang xem chưa hết '
          'thì chỉ so cùng số ngày đầu tháng (vd hôm nay ngày 15 thì so ngày 1–15) cho công bằng.\n'
          '• Theo tháng: so với tháng liền trước.\n'
          '• Khoảng ngày, 7 ngày qua: so với khoảng dài bằng nhau ngay trước đó.\n'
          '• Xanh = tốt lên, đỏ = xấu đi, xám = không tốt không xấu.',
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
              o(Text(_tenCot(false), textAlign: TextAlign.right, style: dam)),
              o(Text(_tenCot(true), textAlign: TextAlign.right, style: dam)),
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

  // ================= TAB 4: NGƯỜI DÂN & AI =================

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
      title: 'Tiến độ người dân gửi báo cáo',
      subtitle: 'Mỗi bước hoàn thành = 20% · $batDau lượt bắt đầu trong $_tenKy',
      info:
          '• Mỗi lần gửi báo cáo có 5 bước, mỗi bước 20%: chụp ảnh, AI nhận diện, chọn loại, '
          'chọn vị trí, gửi.\n'
          '• Thanh % cho biết bao nhiêu lượt đi được tới từng bước.\n'
          '• Bỏ dở: chưa gửi và quá ${Fmt.so(s['abandon_minutes'])} phút không thao tác.\n'
          '• Bước người dân hay dừng nhất là chỗ nên cải thiện để gửi báo cáo dễ hơn.',
      child: batDau == 0
          ? const DashEmpty('Chưa có lượt gửi báo cáo nào trong kỳ này')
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
          '• Khi người dân chọn ảnh, AI xem ảnh ngay và điền sẵn loại sự cố.\n'
          '• Tỉ lệ nhận ra: phần ảnh AI thấy được sự cố.\n'
          '• Giữ gợi ý của AI: phần lượt gửi giữ nguyên loại AI điền sẵn. Cao nghĩa là AI gợi ý '
          'đúng, người dân gửi nhanh hơn.\n'
          '• Loại model AI chưa học (vd nứt đường với model cũ) thì ảnh loại đó tính vào '
          '"Chưa thấy sự cố".',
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

  // [PHIÊN 14B] AI TỰ ĐỘNG DUYỆT: bao nhiêu báo cáo AI duyệt luôn, bao nhiêu chuyển QTV và vì sao
  static const List<(String, String, Color)> _lyDoChuyenQTV = [
    ('no_detection', 'AI không nhận ra sự cố', DashColors.s2),
    ('category_mismatch', 'Người gửi đổi loại khác AI', DashColors.s4),
    ('low_confidence', 'AI chưa chắc (< 50%)', DashColors.s5),
    ('unsupported', 'Loại AI chưa học', DashColors.s1),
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
      DonutSlice('Chuyển kiểm duyệt viên', chuyen, DashColors.s2),
    ];

    return DashCard(
      title: 'AI tự động duyệt',
      subtitle: 'Báo cáo AI duyệt luôn và báo cáo chuyển kiểm duyệt viên · $tong báo cáo',
      info:
          '• AI tự duyệt khi nhận ra trong ảnh đúng loại người gửi chọn (độ tin cậy từ '
          '${Fmt.phanTram(t['threshold'])}). Người dân nhận kết quả ngay.\n'
          '• Các trường hợp còn lại chuyển kiểm duyệt viên duyệt, lý do xem ở cuối thẻ.\n'
          '• Bị lật lại: AI đã duyệt nhưng kiểm duyệt viên kiểm tra lại và từ chối. Càng ít càng tốt.\n'
          '• AI duyệt càng nhiều thì kiểm duyệt viên càng đỡ việc, chỉ phải xem các báo cáo AI '
          'chưa chắc chắn.',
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
                            'Kiểm duyệt viên duyệt mất trung vị '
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
                      caption: '${Fmt.so(t['overturned'])}/$tuDuyet bị kiểm duyệt viên lật lại',
                      accent: (Fmt.so(t['overturned']) == 0) ? DashColors.good : DashColors.warning,
                    ),
                    BigMetric(
                      value: '${Fmt.so(t['manual_pending'])}',
                      label: 'Chờ kiểm duyệt viên',
                      caption:
                          '${Fmt.so(t['manual_confirmed'])} đã duyệt · '
                          '${Fmt.so(t['manual_rejected'])} từ chối',
                      accent: DashColors.s2,
                    ),
                  ],
                ),
                const DashSubtitle('Vì sao chuyển kiểm duyệt viên'),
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

  // [PHIÊN 14D] ĐỘ CHÍNH XÁC CỦA AI: 3 con số dễ hiểu thay cho ma trận, precision/recall...
  Widget _theChatLuongAI() {
    final ai = _m(_d!['ai']);
    final loai = _m(ai['category']);
    final muc = _m(ai['severity']);
    final soBaoCao = Fmt.so(loai['samples']);
    final soSuCo = Fmt.so(muc['samples']);

    return DashCard(
      title: 'Độ chính xác của AI',
      subtitle: 'So với kết quả kiểm duyệt viên kiểm tra · $_tenKy',
      info:
          '• Chỉ tính các báo cáo, sự cố do kiểm duyệt viên tự kiểm tra (không tính phần AI tự duyệt).\n'
          '• AI nhận đúng loại: AI đoán đúng loại sự cố (chỉ tính các loại model AI đã học).\n'
          '• AI đánh giá đúng mức độ: mức nguy hiểm AI đưa ra trùng với mức kiểm duyệt viên chốt.\n'
          '• Đánh giá nhẹ hơn thực tế là trường hợp cần chú ý nhất vì dễ bỏ sót sự cố nguy hiểm, '
          'càng thấp càng tốt.',
      child: soBaoCao == 0 && soSuCo == 0
          ? const DashEmpty('Chưa có báo cáo nào được kiểm duyệt viên kiểm tra trong kỳ')
          : TwoColumnGrid(
              children: [
                BigMetric(
                  value: Fmt.phanTram(loai['accuracy']),
                  label: 'AI nhận đúng loại',
                  caption: 'Trên $soBaoCao báo cáo',
                  accent: DashColors.s1,
                ),
                BigMetric(
                  value: Fmt.phanTram(muc['exact_rate']),
                  label: 'AI đánh giá đúng mức độ',
                  caption: 'Trên $soSuCo sự cố',
                  accent: DashColors.good,
                ),
                BigMetric(
                  value: Fmt.phanTram(muc['within_one_rate']),
                  label: 'Lệch không quá 1 mức',
                  caption: 'Vd Cao thành Trung bình',
                  accent: DashColors.s3,
                ),
                BigMetric(
                  value: Fmt.phanTram(muc['under_rate']),
                  label: 'Đánh giá nhẹ hơn thực tế',
                  caption: 'Càng thấp càng tốt',
                  accent: DashColors.critical,
                ),
              ],
            ),
    );
  }

  // ================= TAB 3: VẬN HÀNH =================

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
          '• Giúp bố trí người trực duyệt vào khung giờ cao điểm.',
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
            backgroundColor: AppColors.chu2,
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

  // ================= [PHIÊN 21] LUỒNG XỬ LÝ =================

  // Băng chuyền 5 trạm: Chờ duyệt -> Chờ nhận -> Đang xử lý -> Chờ nghiệm thu -> Đã xử lý (kỳ)
  Widget _theLuongXuLy() {
    final o = _m(_d!['operations']);
    final p = _m(o['pipeline']);
    final q = _m(o['overdue']);
    final tram = [
      ('Chờ duyệt', Fmt.so(p['pending_review']), Icons.hourglass_top_rounded, DashColors.s4),
      ('Chờ nhận', Fmt.so(p['unassigned']), Icons.assignment_outlined, DashColors.s1),
      ('Đang xử lý', Fmt.so(p['in_progress']), Icons.construction_rounded, DashColors.s2),
      ('Nghiệm thu', Fmt.so(p['pending_verification']), Icons.fact_check_outlined, DashColors.s3),
      ('Đã xử lý', Fmt.so(p['resolved_in_period']), Icons.task_alt_rounded, DashColors.good),
    ];
    return DashCard(
      title: 'Luồng xử lý: Tiếp nhận → Xử lý → Nghiệm thu',
      subtitle: '4 trạm đầu tính hiện tại · "Đã xử lý" tính trong $_tenKy',
      info:
          '• Chờ duyệt: AI chưa chắc, chờ Kiểm duyệt viên.\n'
          '• Chờ nhận: đã lên bản đồ, chưa có Nhân viên hiện trường nhận.\n'
          '• Đang xử lý: 1 nhân viên đã nhận (chỉ 1 người nhận được 1 việc).\n'
          '• Nghiệm thu: nhân viên đã gửi ảnh sau khi sửa (chụp tại chỗ, GPS trong 50 m), '
          'AI kiểm lại ảnh, chờ Kiểm duyệt viên so trước / sau.\n'
          '• Đã xử lý: sự cố đóng trong kỳ (nghiệm thu đạt, hoặc người dân xác nhận đã hết).\n'
          '• Quá hạn: chờ nhận / đang xử lý mà quá hạn theo mức độ; hệ thống tự báo Kiểm duyệt viên để điều phối.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < tram.length; i++) ...[
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: tram[i].$4.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(tram[i].$3, size: 20, color: tram[i].$4),
                      ),
                      const SizedBox(height: 6),
                      SoChay(
                        tram[i].$2,
                        kieu: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: DashColors.ink,
                        ),
                      ),
                      Text(
                        tram[i].$1,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, color: DashColors.ink2, height: 1.2),
                      ),
                    ],
                  ),
                ),
                if (i < tram.length - 1)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Icon(Icons.chevron_right_rounded, size: 18, color: DashColors.ink3),
                  ),
              ],
            ],
          ),
          if (Fmt.so(q['total']) > 0) ...[
            const SizedBox(height: 12),
            HighlightRow(
              type: 'critical',
              text:
                  '${Fmt.so(q['total'])} sự cố quá hạn: ${Fmt.so(q['unassigned'])} chưa có người nhận, '
                  '${Fmt.so(q['in_progress'])} nhân viên đang làm',
            ),
          ],
        ],
      ),
    );
  }

  Widget _theHieuQuaXuLy() {
    final o = _m(_d!['operations']);
    final via = _m(o['resolved_via']);
    final tong = Fmt.so(via['verification']) + Fmt.so(via['citizens']) + Fmt.so(via['moderator']);
    return DashCard(
      title: 'Hiệu quả xử lý',
      subtitle: 'Các việc đóng trong $_tenKy',
      info:
          '• Thời gian nhận việc: từ lúc sự cố được duyệt tới lúc có nhân viên nhận (trung vị).\n'
          '• Thời gian sửa: từ lúc nhân viên nhận tới lúc nghiệm thu đạt (trung vị).\n'
          '• Tổng thời gian: từ lúc duyệt tới lúc đóng qua nghiệm thu.\n'
          '• Đúng hạn: phần việc đóng qua nghiệm thu trước hạn theo mức độ.\n'
          '• Cách đóng: nghiệm thu đạt / người dân xác nhận "Đã hết" / Kiểm duyệt viên đóng không cần ra hiện trường.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnGrid(
            children: [
              BigMetric(
                value: Fmt.thoiGian(o['median_claim_hours']),
                label: 'Thời gian nhận việc',
                caption: 'Duyệt → có người nhận',
                accent: DashColors.s1,
              ),
              BigMetric(
                value: Fmt.thoiGian(o['median_work_hours']),
                label: 'Thời gian sửa',
                caption: 'Nhận → nghiệm thu đạt',
                accent: DashColors.s2,
              ),
              BigMetric(
                value: Fmt.thoiGian(o['median_total_hours']),
                label: 'Tổng thời gian xử lý',
                caption: 'Duyệt → đóng',
                accent: DashColors.s4,
              ),
              BigMetric(
                value: Fmt.phanTram(o['on_time_rate']),
                label: 'Xử lý đúng hạn',
                caption: 'Trên ${Fmt.so(o['on_time_samples'])} việc',
                accent: DashColors.good,
              ),
            ],
          ),
          const DashSubtitle('Sự cố được đóng bằng cách nào'),
          tong == 0
              ? const DashEmpty('Chưa có sự cố nào được đóng trong kỳ')
              : SegmentBar([
                  SegmentPart(Fmt.so(via['verification']), DashColors.s3, 'Nghiệm thu đạt'),
                  SegmentPart(Fmt.so(via['citizens']), DashColors.s1, 'Người dân xác nhận'),
                  SegmentPart(Fmt.so(via['moderator']), DashColors.s4, 'Kiểm duyệt viên đóng'),
                ]),
        ],
      ),
    );
  }

  Widget _theQuaHan() {
    final o = _m(_d!['operations']);
    final q = _m(o['overdue']);
    final theoMuc = _m(q['by_severity']);
    final han = _m(o['sla_hours']);
    final lonNhat = theoMuc.values.fold<int>(0, (a, x) => Fmt.so(x) > a ? Fmt.so(x) : a);
    final tuoi = _m(_m(_d!['backlog'])['aging']); // [PHIÊN 26] chuyển từ thẻ Tồn đọng
    final mauTuoi = DashColors.ordinal(4);
    return DashCard(
      title: 'Quá hạn xử lý',
      subtitle: 'Tính tại lúc cập nhật · hạn theo mức độ, tính từ lúc duyệt',
      info:
          '• Hạn: Nguy hiểm ${Fmt.so(han['danger'])} giờ · Cao ${Fmt.so(han['high'])} giờ · '
          'Trung bình ${Fmt.so(han['medium'])} giờ · Thấp ${Fmt.so(han['low'])} giờ.\n'
          '• Quá hạn thì hệ thống tự gửi thông báo cho Ban quản lý (và nhân viên đang giữ việc).\n'
          '• Ban quản lý thu hồi / giao lại ở tab Điều phối.\n'
          '• Sự cố đang mở đã bao lâu: tính từ lúc tạo đến hiện tại.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnGrid(
            children: [
              BigMetric(
                value: '${Fmt.so(q['unassigned'])}',
                label: 'Quá hạn, chưa ai nhận',
                caption: 'Nên giao thẳng cho nhân viên',
                accent: DashColors.critical,
              ),
              BigMetric(
                value: '${Fmt.so(q['in_progress'])}',
                label: 'Quá hạn, đang làm',
                caption: 'Có thể thu hồi giao người khác',
                accent: DashColors.warning,
              ),
            ],
          ),
          const DashSubtitle('Theo mức độ'),
          for (final m in kSeverityLevels.reversed)
            RankBar(
              leading: CircleAvatar(radius: 6, backgroundColor: kSeverityColors[m]),
              label: kSeverityNames[m] ?? m,
              value: Fmt.so(theoMuc[m]),
              max: lonNhat,
              color: kSeverityColors[m] ?? DashColors.s1,
              trailing: 'hạn ${Fmt.so(han[m])} giờ',
            ),
          const DashSubtitle('Sự cố đang mở đã bao lâu'),
          SegmentBar([
            SegmentPart(Fmt.so(tuoi['lt_1d']), mauTuoi[0], 'Dưới 1 ngày'),
            SegmentPart(Fmt.so(tuoi['d1_3']), mauTuoi[1], '1–3 ngày'),
            SegmentPart(Fmt.so(tuoi['d3_7']), mauTuoi[2], '3–7 ngày'),
            SegmentPart(Fmt.so(tuoi['gt_7d']), mauTuoi[3], 'Trên 7 ngày'),
          ]),
        ],
      ),
    );
  }

  Widget _theNghiemThu() {
    final v = _m(_m(_d!['operations'])['verification']);
    return DashCard(
      title: 'Nghiệm thu',
      subtitle: 'Kiểm duyệt viên so ảnh trước / sau · $_tenKy',
      info:
          '• Gửi nghiệm thu: số lần nhân viên gửi ảnh sau khi sửa (1 việc có thể gửi nhiều lần nếu bị trả lại).\n'
          '• Tỉ lệ đạt = số lần đạt ÷ (đạt + chưa đạt).\n'
          '• Đạt ngay lần đầu: phần việc đóng qua nghiệm thu mà không bị trả lại lần nào.\n'
          '• AI gắn cờ: số lần AI chạy lại trên ảnh sau sửa mà vẫn thấy sự cố, để Kiểm duyệt viên xem kỹ.',
      child: TwoColumnGrid(
        children: [
          BigMetric(
            value: '${Fmt.so(v['submitted'])}',
            label: 'Lần gửi nghiệm thu',
            accent: DashColors.s3,
          ),
          BigMetric(
            value: Fmt.phanTram(v['pass_rate']),
            label: 'Tỉ lệ đạt',
            caption: '${Fmt.so(v['passed'])} đạt · ${Fmt.so(v['failed'])} chưa đạt',
            accent: DashColors.good,
          ),
          BigMetric(
            value: Fmt.phanTram(v['first_pass_rate']),
            label: 'Đạt ngay lần đầu',
            caption: 'Không bị trả lại',
            accent: DashColors.s1,
          ),
          BigMetric(
            value: '${Fmt.so(v['ai_flagged'])}',
            label: 'AI gắn cờ ảnh sau sửa',
            caption: 'AI vẫn thấy sự cố',
            accent: DashColors.warning,
          ),
        ],
      ),
    );
  }

  Widget _theNhanVien() {
    final o = _m(_d!['operations']);
    final ds = _l(o['officers']).map(_m).toList();
    return DashCard(
      title: 'Nhân viên hiện trường',
      subtitle: '${Fmt.so(o['officer_count'])} người · việc xong tính trong $_tenKy',
      info:
          '• Đang làm / chờ nghiệm thu / quá hạn: tính hiện tại.\n'
          '• Xong: việc nghiệm thu đạt trong kỳ. Đạt lần đầu: không bị trả lại lần nào.\n'
          '• TB: thời gian trung bình từ lúc nhận tới lúc nghiệm thu đạt.',
      child: ds.isEmpty
          ? const DashEmpty('Chưa có Nhân viên hiện trường')
          : Column(
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _dongNhanVien(ds[i]),
                ],
              ],
            ),
    );
  }

  Widget _dongNhanVien(Map<String, dynamic> x) {
    final ten = (x['name'] ?? '').toString();
    final anh = (x['avatar_url'] ?? '').toString();
    final quaHan = Fmt.so(x['overdue']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0x29EE8A1E),
            backgroundImage: anh.isEmpty ? null : NetworkImage(AppConfig.imageUrl(anh)),
            child: anh.isEmpty
                ? const Icon(Icons.engineering_rounded, size: 18, color: Color(0xFFEE8A1E))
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
                    fontWeight: FontWeight.w700,
                    color: DashColors.ink,
                  ),
                ),
                Text(
                  'Đang làm ${Fmt.so(x['in_progress'])} · chờ NT ${Fmt.so(x['pending_verification'])}'
                  '${quaHan > 0 ? ' · $quaHan quá hạn' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: quaHan > 0 ? DashColors.critical : DashColors.ink2,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${Fmt.so(x['completed'])} xong',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: DashColors.ink,
                ),
              ),
              Text(
                'Đạt lần đầu ${Fmt.phanTram(x['first_pass_rate'])} · TB ${Fmt.thoiGian(x['avg_hours'])}',
                style: const TextStyle(fontSize: 11, color: DashColors.ink2),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ================= [PHIÊN 21] KIỂM DUYỆT + VI PHẠM =================

  static const Map<String, String> _tenViPham = {
    'fake_image': 'Ảnh giả / không phải hiện trường',
    'spam': 'Spam',
    'false_location': 'Sai vị trí',
    'wrong_type_warned': 'Sai loại dù AI đã cảnh báo',
  };
  static const Map<String, String> _tenLyDoTuChoi = {
    'fake_image': 'Ảnh giả',
    'spam': 'Spam',
    'false_location': 'Sai vị trí',
    'wrong_type': 'Sai loại',
    'duplicate': 'Trùng sự cố',
    'already_resolved': 'Đã xử lý',
    'insufficient_info': 'Thiếu thông tin',
    'other': 'Khác (lý do cũ)',
  };

  Widget _theViPham() {
    final md = _m(_d!['moderation']);
    final theoVP = _m(md['violations_by_reason']);
    final theoLyDo = _m(md['rejected_by_reason']);
    final lonVP = theoVP.values.fold<int>(0, (a, x) => Fmt.so(x) > a ? Fmt.so(x) : a);
    final lonLD = theoLyDo.values.fold<int>(0, (a, x) => Fmt.so(x) > a ? Fmt.so(x) : a);
    return DashCard(
      title: 'Vi phạm và khóa quyền gửi báo cáo',
      subtitle: 'Vi phạm ghi trong $_tenKy · tài khoản bị khóa tính hiện tại',
      info:
          '• Chỉ lỗi cố ý mới tính vi phạm: ảnh giả, spam, sai vị trí, sai loại dù AI đã cảnh báo. '
          'Trùng, đã xử lý, thiếu thông tin không tính.\n'
          '• AI không bao giờ tự ghi vi phạm; chỉ Kiểm duyệt viên ghi (có lưu người ghi).\n'
          '• Đủ ${Fmt.so(md['strike_limit'])} vi phạm trong 1 tháng: khóa QUYỀN GỬI BÁO CÁO (vẫn đăng nhập, '
          'xem bản đồ, nhận cảnh báo); Ban quản lý mở khóa kèm lý do. Chưa đủ thì sang tháng mới đếm lại từ 0.\n'
          '• Thu hồi: Ban quản lý thấy kiểm duyệt từ chối nhầm.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnGrid(
            children: [
              BigMetric(
                value: '${Fmt.so(md['locked_accounts'])}',
                label: 'Đang khóa gửi báo cáo',
                caption: '${Fmt.so(md['newly_locked'])} bị khóa trong kỳ',
                accent: DashColors.critical,
              ),
              BigMetric(
                value: '${Fmt.so(md['near_lock'])}',
                label: 'Sắp bị khóa',
                caption: 'Còn 1 vi phạm nữa',
                accent: DashColors.warning,
              ),
              BigMetric(
                value: '${Fmt.so(md['violations'])}',
                label: 'Vi phạm ghi trong kỳ',
                caption: '${Fmt.so(md['revoked'])} bị Ban quản lý thu hồi',
                accent: DashColors.s2,
              ),
              BigMetric(
                value: '${Fmt.so(md['rejected_not_counted'])}',
                label: 'Từ chối không tính vi phạm',
                caption: 'Trùng, đã xử lý, thiếu thông tin...',
                accent: DashColors.s1,
              ),
            ],
          ),
          const DashSubtitle('Vi phạm theo lý do'),
          if (lonVP == 0)
            const DashEmpty('Chưa có vi phạm nào trong kỳ')
          else
            for (final e in _tenViPham.entries)
              RankBar(
                label: e.value,
                value: Fmt.so(theoVP[e.key]),
                max: lonVP,
                color: DashColors.s2,
              ),
          const DashSubtitle('Mọi báo cáo bị từ chối theo lý do'),
          if (lonLD == 0)
            const DashEmpty('Chưa có báo cáo bị từ chối trong kỳ')
          else
            for (final e in _tenLyDoTuChoi.entries)
              if (Fmt.so(theoLyDo[e.key]) > 0)
                RankBar(
                  label: e.value,
                  value: Fmt.so(theoLyDo[e.key]),
                  max: lonLD,
                  color:
                      [
                        'duplicate',
                        'already_resolved',
                        'insufficient_info',
                        'other',
                      ].contains(e.key)
                      ? DashColors.neutral
                      : DashColors.s2,
                ),
        ],
      ),
    );
  }

  Widget _theKiemDuyetVien() {
    final ds = _l(_m(_d!['moderation'])['moderators']).map(_m).toList();
    return DashCard(
      title: 'Kiểm tra chéo kiểm duyệt viên',
      subtitle: 'Ai duyệt / từ chối / nghiệm thu bao nhiêu trong $_tenKy',
      info:
          '• Duyệt / từ chối: số báo cáo người đó xét (không tính phần AI tự duyệt).\n'
          '• Ghi vi phạm: số vi phạm người đó ghi. Bị thu hồi: số vi phạm bị xác định ghi nhầm '
          '(qua kiểm tra lại hoặc Ban quản lý thu hồi). Tỉ lệ bị thu hồi càng cao càng cần xem lại.\n'
          '• Từ chối ngược với AI: từ chối vì ảnh giả / sai loại / spam trong khi AI nhận đúng loại người dân '
          'chọn (độ tin cậy từ 60%).\n'
          '• Gắn cờ đỏ khi: từ 30% vi phạm đã ghi bị thu hồi (ít nhất 2), tỉ lệ từ chối cao gấp đôi '
          'trung bình nhóm (xét từ 10 báo cáo), hoặc từ 3 lần từ chối ngược với AI.\n'
          '• Bấm vào từng người để xem nhật ký, thu hồi vi phạm sai hoặc gửi cảnh cáo.\n'
          '• Nghiệm thu: đạt / chưa đạt người đó quyết định.',
      child: ds.isEmpty
          ? const DashEmpty('Chưa có hoạt động kiểm duyệt trong kỳ')
          : Column(
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _dongKiemDuyet(ds[i]),
                ],
              ],
            ),
    );
  }

  Widget _dongKiemDuyet(Map<String, dynamic> x) {
    final biThuHoi = Fmt.so(x['overturned']);
    final coCo = _l(x['flags']).map((e) => '$e').toList(); // [PHIÊN 25] dấu hiệu từ chối sai
    final aiKhac = Fmt.so(x['ai_disagree']);
    final canhCao = Fmt.so(x['warnings']);
    return InkWell(
      // [PHIÊN 25] Bấm vào: nhật ký kiểm duyệt trong kỳ đang xem
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ModeratorLogScreen(
            id: '${x['id']}',
            ten: '${x['name']}',
            tenKy: _tenKy,
            from: _ky['from']?.toString(),
            to: _ky['to']?.toString(),
          ),
        ),
      ),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            kRoleIcons[x['role']] ?? Icons.fact_check_rounded,
            size: 22,
            color: kRoleColors[x['role']],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${x['name']}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: DashColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Duyệt ${Fmt.so(x['approved'])} · từ chối ${Fmt.so(x['rejected'])} '
                  '(${Fmt.phanTram(x['reject_rate'])}) · ghi ${Fmt.so(x['violations'])} vi phạm',
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                ),
                Text(
                  'Nghiệm thu: ${Fmt.so(x['verified_pass'])} đạt · ${Fmt.so(x['verified_fail'])} chưa đạt',
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                ),
                // [PHIÊN 25] tỉ lệ bị thu hồi, AI không đồng ý, cảnh cáo
                if (Fmt.so(x['violations']) > 0 || aiKhac > 0 || canhCao > 0)
                  Text(
                    [
                      if (Fmt.so(x['violations']) > 0) 'bị thu hồi ${Fmt.phanTram(x['overturn_rate'])}',
                      if (aiKhac > 0) '$aiKhac lần từ chối ngược với AI',
                      if (canhCao > 0) '$canhCao lần bị cảnh cáo',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                  ),
                for (final c in coCo)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      c,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.nguy,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (biThuHoi > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: DashColors.warning.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$biThuHoi bị thu hồi',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: DashColors.warningText,
                ),
              ),
            ),
          const Icon(Icons.chevron_right_rounded, color: DashColors.ink2),
        ],
      ),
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
            'Toàn hệ thống: ${Fmt.so(t['users'])} tài khoản (${Fmt.so(t['report_locked_users'])} khóa gửi báo cáo, '
            '${Fmt.so(t['locked_users'])} khóa tài khoản) · '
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

// [PHIÊN 14D] Các chế độ của bộ lọc thời gian
enum _CheDo { thang, soSanh, khoang, nhanh }

// [PHIÊN 27] Đánh dấu thẻ trải hết bề ngang / nằm cuối khi dashboard chia 2 cột trên màn rộng
class _ToanBo extends StatelessWidget {
  final Widget child;
  const _ToanBo(this.child);
  @override
  Widget build(BuildContext context) => child;
}

class _Cuoi extends StatelessWidget {
  final Widget child;
  const _Cuoi(this.child);
  @override
  Widget build(BuildContext context) => child;
}

// [PHIÊN 27] Các thẻ đặt cạnh nhau thành 1 hàng trên màn rộng (điện thoại: xếp dọc)
class _Hang extends StatelessWidget {
  final List<Widget> the;
  const _Hang(this.the);
  @override
  Widget build(BuildContext context) => Column(children: the);
}
