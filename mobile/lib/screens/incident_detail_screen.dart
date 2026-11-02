import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../theme/app_motion.dart'; // [PHIÊN 16]

// Chi tiết 1 sự cố cho admin: xem tất cả báo cáo, chốt loại + mức, từ chối, đã xử lý
// [PHIÊN 13C] Thêm: địa chỉ, bản đồ nhỏ, so sánh Người gửi / AI / Admin, dòng thời gian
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

  static const Map<String, Color> _mauTrangThai = {
    'pending_review': AppColors.cam,
    'approved': AppColors.xanh,
    'resolved': AppColors.tot,
    'rejected': AppColors.nguy,
    'expired': AppColors.chu3,
  };

  static const Map<String, String> _trangThaiReport = {
    'pending_ai': 'AI đang chấm',
    'pending_review': 'Chờ duyệt',
    'confirmed': 'Đã duyệt',
    'rejected': 'Đã loại',
  };

  // [PHIÊN 14B] Vì sao AI không tự duyệt báo cáo (report.auto_decision)
  static const Map<String, String> _lyDoChuyenAdmin = {
    'no_detection': 'AI không nhận ra sự cố trong ảnh',
    'category_mismatch': 'người gửi chọn loại khác loại AI nhận ra',
    'low_confidence': 'AI chưa đủ chắc chắn (tin cậy dưới 50%)',
    'unsupported': 'loại AI chưa được huấn luyện nhận diện (nứt đường)',
    'ai_error': 'AI lỗi, chưa xem được ảnh',
  };

  // [PHIÊN 14B] Sự cố do AI tự duyệt và quản trị viên chưa xem lại
  bool get _laAIDuyet => _suCo?['auto_approved'] == true;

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

  // [PHIÊN 16] Thanh thông báo chung
  void _bao(String noiDung, {LoaiThongBao loai = LoaiThongBao.thongTin}) {
    hienThongBaoNhanh(context, noiDung, loai: loai);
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

    _bao(kq['message'] ?? '',
        loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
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
      _bao('Chọn mức độ trước khi duyệt', loai: LoaiThongBao.canhBao);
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
    final dongY = await hienHopThoai<bool>(
      context,
      loai: LoaiThongBao.thanhCong,
      icon: Icons.task_alt_rounded,
      tieuDe: 'Đánh dấu đã xử lý?',
      noiDung: 'Tất cả ${_reports.where((r) => r['status'] != 'rejected').length} báo cáo '
          'trong sự cố này sẽ cùng chuyển sang "Đã xử lý" và người gửi nhận được thông báo.',
      chiTiet: const ['Pin trên bản đồ chuyển sang "Đã xử lý" và tự ẩn sau 24 giờ.'],
      nut: const [
        NutHopThoai('Đã xử lý xong', true, chinh: true, icon: Icons.task_alt_rounded),
        NutHopThoai('Hủy', false),
      ],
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
              // [PHIÊN 14B] Nhắc quản trị viên hệ quả của việc từ chối
              helperText: 'Mỗi báo cáo bị từ chối tính 1 lần vi phạm cho người gửi; '
                  'đủ 3 lần tài khoản tự bị khóa',
              helperMaxLines: 3,
              errorText: loi,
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

  DateTime? _docGio(dynamic iso) =>
      iso == null ? null : DateTime.tryParse(iso.toString())?.toLocal();

  // DateTime -> "HH:mm dd/MM/yyyy"
  String _gio(DateTime? t) {
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  String _thoiGian(dynamic iso) => _gio(_docGio(iso));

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

  // Nhãn nhỏ bo tròn: biểu tượng + chữ
  Widget _nhanNho(IconData icon, String chu, {Color mau = AppColors.chu2}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: mau.withAlpha(28),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: mau),
            const SizedBox(width: 4),
            Text(chu, style: TextStyle(fontSize: 12, color: mau, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  bool get _coTheDuyet =>
      _suCo != null && ['pending_review', 'approved'].contains(_suCo!['status']);

  // Báo cáo gốc: báo cáo đầu tiên chưa bị loại (dùng để so sánh Người gửi / AI)
  dynamic get _baoCaoGoc {
    for (final r in _reports) {
      if (r['status'] != 'rejected') return r;
    }
    return _reports.isNotEmpty ? _reports.first : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết sự cố'),
      ),
      body: _loading
          ? const DanhSachXuong(anh: 0, soThe: 4) // [PHIÊN 16]
          : _suCo == null
              ? const Center(child: Text('Không tải được sự cố'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                  children: [
                    XuatHien.thuTu(0, child: _phanTongQuan()),
                    XuatHien.thuTu(1, child: _banDoNho()),
                    XuatHien.thuTu(2, child: _soSanh()),
                    if (_coTheDuyet) XuatHien.thuTu(3, child: _phanDuyet()),
                    if (_suCo!['status'] == 'approved') ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _dangGui ? null : _daXuLy,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.tot,
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.task_alt_rounded),
                          label: const Text('Đánh dấu đã xử lý'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _dongThoiGian(),
                    const SizedBox(height: 12),
                    Text(
                      'Các báo cáo (${_reports.length})',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                    const SizedBox(height: 8),
                    ..._reports.asMap().entries.map(
                      (e) => XuatHien.thuTu(e.key + 4, child: _theReport(e.value)),
                    ),
                  ],
                ),
    );
  }

  // ---------- 1. Thông tin chung ----------
  Widget _phanTongQuan() {
    final s = _suCo!;
    final String diaChi = s['address_text'] ?? '';
    final mauTT = _mauTrangThai[s['status']] ?? AppColors.chu3;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                OBieuTuong(kCategoryIcons[s['category_code']] ?? Icons.report, AppColors.nhua,
                    size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    kCategoryNames[s['category_code']] ?? s['category_code'],
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: -0.3),
                  ),
                ),
                SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _nhanNho(Icons.circle, _trangThaiSuCo[s['status']] ?? s['status'], mau: mauTT),
                if (_laAIDuyet)
                  _nhanNho(Icons.auto_awesome_rounded, 'AI tự duyệt', mau: AppColors.ngoc),
                _nhanNho(Icons.people_outline, '${s['report_count']} người báo'),
                _nhanNho(Icons.report_problem_outlined, 'Vẫn còn ${s['still_count'] ?? 0}'),
                _nhanNho(Icons.check_circle_outline, 'Đã hết ${s['gone_count'] ?? 0}'),
              ],
            ),
            if (diaChi.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.place_outlined, size: 18, color: AppColors.chu2),
                  const SizedBox(width: 4),
                  Expanded(child: Text(diaChi)),
                ],
              ),
            ],
            if (s['reject_reason'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Lý do từ chối: ${s['reject_reason']}',
                    style: const TextStyle(color: AppColors.nguy)),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- 2. Bản đồ nhỏ vị trí sự cố ----------
  Widget _banDoNho() {
    final s = _suCo!;
    final diem = LatLng((s['latitude'] as num).toDouble(), (s['longitude'] as num).toDouble());
    final mau = kSeverityColors[s['severity'] ?? s['ai_severity']] ?? AppColors.chu2;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SizedBox(
            height: 170,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: diem,
                initialZoom: 16,
                // Bản đồ tĩnh: không kéo được, để cuộn trang không bị vướng
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'vn.edu.vlu.cityscan',
                  // [PHIÊN 13E] Server Pháp lỗi thì lấy ô ảnh từ server OSM chính
                  fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  errorTileCallback: (tile, loi, _) =>
                      debugPrint('Lỗi tải ô bản đồ ${tile.coordinates}: $loi'),
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: diem,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: mau,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                        ),
                        child: Icon(kCategoryIcons[s['category_code']] ?? Icons.report,
                            color: Colors.white, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '${diem.latitude.toStringAsFixed(6)}, ${diem.longitude.toStringAsFixed(6)}',
              style: const TextStyle(color: AppColors.chu3, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 3. So sánh đánh giá: Người gửi / AI / Admin ----------
  Widget _cot(String tieuDe, IconData icon, List<Widget> noiDung) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.nen,
            borderRadius: BorderRadius.circular(AppTheme.boO),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: AppColors.xanh),
                  const SizedBox(width: 4),
                  Text(tieuDe, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ],
              ),
              const SizedBox(height: 8),
              ...noiDung,
            ],
          ),
        ),
      );

  Widget _chuNho(String nhan, String giaTri) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nhan, style: const TextStyle(fontSize: 11, color: AppColors.chu3)),
            Text(giaTri, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _soSanh() {
    final s = _suCo!;
    final goc = _baoCaoGoc;
    if (goc == null) return const SizedBox.shrink();

    final aiDaCham = goc['ai_confidence_score'] != null;
    final aiLoai = aiDaCham
        ? (kCategoryNames[goc['ai_predicted_category']] ?? 'Không thấy sự cố')
        : 'Chưa chấm';
    final aiTinCay = aiDaCham
        ? '${((goc['ai_confidence_score'] as num) * 100).toStringAsFixed(0)}%'
        : '—';
    final daDuyet = s['status'] != 'pending_review';
    final aiDuyet = _laAIDuyet && s['reviewed_by_name'] == null;
    // AI nhận ra loại khác với loại người gửi khai báo -> admin cần xem kỹ ảnh
    final khacLoai = aiDaCham && goc['ai_predicted_category'] != goc['category_code'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('So sánh đánh giá',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Text('Theo báo cáo đầu tiên của sự cố',
                style: TextStyle(fontSize: 12, color: AppColors.chu3)),
            const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _cot('Người gửi', Icons.person_outline, [
                    _chuNho('Khai báo loại',
                        kCategoryNames[goc['category_code']] ?? (goc['category_code'] ?? '—')),
                    _chuNho('Trả lời', kAnswerNames[goc['user_answer']] ?? '—'),
                  ]),
                  const SizedBox(width: 6),
                  _cot('AI', Icons.smart_toy_outlined, [
                    _chuNho('Nhận ra', aiLoai),
                    _chuNho('Độ tin cậy', aiTinCay),
                    const Text('Mức gợi ý', style: TextStyle(fontSize: 11, color: AppColors.chu3)),
                    const SizedBox(height: 2),
                    SeverityChip(aiSeverity: s['ai_severity']),
                  ]),
                  const SizedBox(width: 6),
                  _cot(aiDuyet ? 'AI tự duyệt' : 'Admin',
                      aiDuyet ? Icons.smart_toy : Icons.verified_user_outlined, [
                    _chuNho('Chốt loại',
                        daDuyet ? (kCategoryNames[s['category_code']] ?? '—') : 'Chưa duyệt'),
                    const Text('Chốt mức', style: TextStyle(fontSize: 11, color: AppColors.chu3)),
                    const SizedBox(height: 2),
                    s['severity'] != null
                        ? SeverityChip(severity: s['severity'])
                        : const Text('Chưa chốt',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ],
              ),
            ),
            if (khacLoai)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.camNhat,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppColors.cam, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'AI nhận ra loại khác với loại người gửi khai báo. Hãy xem kỹ ảnh trước khi duyệt.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- 4. Khung chốt loại + mức và 2 nút Từ chối / Duyệt ----------
  Widget _phanDuyet() {
    final daDuyet = _suCo!['status'] == 'approved';
    final aiGoiY = kSeverityNames[_suCo!['ai_severity']];
    // [PHIÊN 14B] Sự cố AI tự duyệt: quản trị viên vẫn kiểm tra lại được (xác nhận hoặc từ chối)
    final aiDuyet = daDuyet && _laAIDuyet;

    // [PHIÊN 15] Khung duyệt: viền xanh cho nổi bật, đây là việc chính của màn hình
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: const BorderSide(color: AppColors.xanh, width: 1.6),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              aiDuyet
                  ? 'Kiểm tra sự cố AI đã tự duyệt'
                  : daDuyet
                      ? 'Cập nhật sự cố'
                      : 'Duyệt sự cố',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            if (aiDuyet)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'AI nhận diện đúng loại người gửi chọn nên đã tự duyệt và chốt mức theo KNN. '
                  'Bấm "Xác nhận" để quản trị viên chốt lại, hoặc "Từ chối" nếu AI duyệt sai '
                  '(người gửi không bị tính vi phạm).',
                  style: TextStyle(fontSize: 12, color: AppColors.chu2),
                ),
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
                // [PHIÊN 13E] Sự cố đã duyệt (đang chờ xử lý) thì không từ chối nữa,
                // chỉ cập nhật mức/loại hoặc đánh dấu đã xử lý
                if (!daDuyet || aiDuyet) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _dangGui ? null : _tuChoiSuCo,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.nguy,
                        side: const BorderSide(color: Color(0xFFF2B8B8), width: 1.4),
                      ),
                      child: const Text('Từ chối sự cố'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: _dangGui ? null : _duyet,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.tot,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(aiDuyet
                        ? 'Xác nhận'
                        : daDuyet
                            ? 'Cập nhật'
                            : 'Duyệt'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 5. Dòng thời gian xử lý sự cố ----------
  Widget _dongThoiGian() {
    final s = _suCo!;
    final suKien = <_SuKien>[];

    // Mỗi báo cáo là 1 mốc
    for (var i = 0; i < _reports.length; i++) {
      final r = _reports[i];
      final t = _docGio(r['created_at']);
      if (t == null) continue;
      final biLoai = r['status'] == 'rejected';
      suKien.add(_SuKien(
        t,
        Icons.add_a_photo,
        biLoai ? AppColors.chu3 : AppColors.xanh,
        i == 0 ? 'Báo cáo đầu tiên' : 'Có thêm người báo',
        'bởi ${r['user']}${biLoai ? ' · báo cáo đã bị loại' : ''}',
      ));
    }

    // [PHIÊN 14B] AI tự duyệt (giữ mốc này kể cả khi quản trị viên xem lại sau)
    final tAIDuyet = _docGio(s['auto_approved_at']);
    if (tAIDuyet != null) {
      suKien.add(_SuKien(tAIDuyet, Icons.auto_awesome_rounded, AppColors.ngoc, 'AI tự duyệt',
          'AI nhận diện đúng loại người gửi chọn · mức theo KNN'));
    }

    // Admin duyệt hoặc từ chối (AI tự duyệt thì không có người duyệt: mốc đã thêm ở trên)
    final tDuyet = _docGio(s['reviewed_at']);
    if (tDuyet != null && !(tAIDuyet != null && s['reviewed_by_name'] == null)) {
      final nguoi = s['reviewed_by_name'] ?? 'admin';
      if (s['status'] == 'rejected') {
        suKien.add(_SuKien(tDuyet, Icons.cancel, AppColors.nguy, 'Bị từ chối',
            'bởi $nguoi · ${s['reject_reason'] ?? ''}'));
      } else {
        suKien.add(_SuKien(tDuyet, Icons.verified, AppColors.tot, 'Admin duyệt',
            'bởi $nguoi · mức ${kSeverityNames[s['severity']] ?? '—'}'));
      }
    }

    // Người dân xác nhận "Vẫn còn" gần nhất
    final tXacNhan = _docGio(s['last_confirmed_at']);
    if (tXacNhan != null) {
      suKien.add(_SuKien(tXacNhan, Icons.how_to_vote, AppColors.cam,
          'Người dân xác nhận "Vẫn còn"', 'Tổng ${s['still_count'] ?? 0} phiếu'));
    }

    // Đã xử lý
    final tXuLy = _docGio(s['resolved_at']);
    if (tXuLy != null) {
      suKien.add(_SuKien(tXuLy, Icons.task_alt, AppColors.tot, 'Đã xử lý',
          s['resolved_by_name'] != null
              ? 'bởi ${s['resolved_by_name']}'
              : 'Tự đóng: nhiều người dân xác nhận "Đã hết"'));
    }

    suKien.sort((a, b) => a.thoiDiem.compareTo(b.thoiDiem));
    if (suKien.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dòng thời gian',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            ...List.generate(suKien.length, (i) {
              final e = suKien[i];
              final cuoi = i == suKien.length - 1;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Chấm tròn + đường nối xuống mốc tiếp theo
                    SizedBox(
                      width: 28,
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 13,
                            backgroundColor: e.mau.withAlpha(30),
                            child: Icon(e.icon, size: 15, color: e.mau),
                          ),
                          if (!cuoi)
                            Expanded(child: Container(width: 2, color: AppColors.vien)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: cuoi ? 0 : 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.tieuDe, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(_gio(e.thoiDiem),
                                style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
                            if (e.chiTiet != null && e.chiTiet!.isNotEmpty)
                              Text(e.chiTiet!, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // ---------- 6. 1 báo cáo trong sự cố: người gửi, ảnh, câu trả lời, kết quả AI ----------
  Widget _theReport(dynamic r) {
    final List<dynamic> anh = r['images'] ?? [];
    final choDuyet = r['status'] == 'pending_ai' || r['status'] == 'pending_review';
    final biLoai = r['status'] == 'rejected';
    final String moTa = r['description'] ?? '';
    final String diaChi = r['address_text'] ?? '';
    final diem = r['ai_confidence_score'];

    return Card(
      color: biLoai ? AppColors.vien : null,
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
                // [PHIÊN 13E] Sự cố đã xử lý thì mọi báo cáo (trừ báo cáo bị loại) hiện "Đã xử lý"
                Text(
                  (_suCo!['status'] == 'resolved' && !biLoai)
                      ? 'Đã xử lý'
                      : (_trangThaiReport[r['status']] ?? r['status']),
                  style: TextStyle(
                    fontSize: 12,
                    color: biLoai
                        ? AppColors.nguy
                        : _suCo!['status'] == 'resolved'
                            ? AppColors.tot
                            : AppColors.chu2,
                  ),
                ),
              ],
            ),
            Text(_thoiGian(r['created_at']),
                style: const TextStyle(color: AppColors.chu3, fontSize: 12)),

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
                          cacheHeight: 480, // ảnh gốc rất lớn, chỉ giải mã cỡ vừa khung
                          loadingBuilder: (c, child, tienDo) => tienDo == null
                              ? child
                              : Container(
                                  width: 120,
                                  color: AppColors.vien,
                                  child: const Center(child: CircularProgressIndicator()),
                                ),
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
                  const Text('Mức KNN gợi ý: ', style: TextStyle(fontWeight: FontWeight.w600)),
                  SeverityChip(aiSeverity: r['ai_severity']),
                  if (r['ai_severity_confidence'] != null)
                    Text('  tin cậy ${((r['ai_severity_confidence'] as num) * 100).round()}%',
                        style: const TextStyle(fontSize: 12, color: AppColors.chu2)),
                ],
              ),
              if (r['ai_severity_reason'] != null)
                Text(r['ai_severity_reason'],
                    style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12)),
            ],

            // [PHIÊN 14B] Báo cáo được AI tự duyệt hay chuyển quản trị viên, vì sao
            if (r['auto_decision'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(r['auto_approved'] == true ? Icons.smart_toy : Icons.admin_panel_settings,
                        size: 16, color: r['auto_approved'] == true ? AppColors.ngoc : AppColors.cam),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        r['auto_approved'] == true
                            ? 'AI tự duyệt: nhận diện đúng loại người gửi chọn'
                            : 'Chuyển quản trị viên duyệt: '
                                '${_lyDoChuyenAdmin[r['auto_decision']] ?? r['auto_decision']}',
                        style: TextStyle(
                          fontSize: 12,
                          color: r['auto_approved'] == true ? AppColors.ngoc : AppColors.cam,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (biLoai && r['reject_reason'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Lý do loại: ${r['reject_reason']}',
                    style: const TextStyle(color: AppColors.nguy, fontSize: 12)),
              ),

            if (choDuyet)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _dangGui ? null : () => _loaiReport(r['id']),
                  icon: const Icon(Icons.block, size: 18),
                  label: const Text('Loại báo cáo này'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.nguy),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// [PHIÊN 13C] 1 mốc trên dòng thời gian
class _SuKien {
  final DateTime thoiDiem;
  final IconData icon;
  final Color mau;
  final String tieuDe;
  final String? chiTiet;
  const _SuKien(this.thoiDiem, this.icon, this.mau, this.tieuDe, this.chiTiet);
}