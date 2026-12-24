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
import '../services/auth_storage.dart'; // [PHIÊN 21]
import '../widgets/xu_ly_widgets.dart'; // [PHIÊN 21]
import '../widgets/lop_ban_do.dart'; // [PHIÊN 23]

// Chi tiết 1 sự cố cho admin: xem tất cả báo cáo, chốt loại + mức, từ chối, đã xử lý
// [PHIÊN 13C] Thêm: địa chỉ, bản đồ nhỏ, so sánh Người gửi / AI / Admin, dòng thời gian
// [PHIÊN 21] Luồng 4 vai trò:
//   - Kiểm duyệt viên: duyệt / từ chối bằng lý do chuẩn (thấy rõ lý do nào tính vi phạm),
//     NGHIỆM THU: so ảnh trước / sau, xem AI kiểm lại ảnh sau sửa, Đạt / Chưa đạt (kèm lý do)
//   - Kiểm duyệt viên: thêm Giao việc / Giao lại / Thu hồi việc của nhân viên hiện trường (điều phối)
//   - Báo cáo của người đang bị khóa quyền gửi vẫn duyệt bình thường, có nhãn để biết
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
  String _role = 'moderator'; // [PHIÊN 21] vai trò người đang xem

  // [PHIÊN 21] Trạng thái theo luồng Tiếp nhận -> Xử lý -> Nghiệm thu (app_constants.dart)
  static const Map<String, String> _trangThaiSuCo = kIncidentStatusNames;
  static const Map<String, Color> _mauTrangThai = kIncidentStatusColors;
  static const List<String> _dangXuLy = ['in_progress', 'pending_verification'];

  bool get _dieuPhoi => _role == 'moderator'; // chỉ Kiểm duyệt viên điều phối
  bool get _duocDuyet => coQuyenDuyet(_role);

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
    'severity_uncertain': 'AI nhận đúng loại nhưng chưa chắc mức độ (tin cậy dưới 60%), cần chốt mức', // [PHIÊN 27]
    'unsupported': 'loại AI chưa được huấn luyện nhận diện (nứt đường)',
    'ai_error': 'AI lỗi, chưa xem được ảnh',
  };

  // [PHIÊN 14B] Sự cố do AI tự duyệt và kiểm duyệt viên chưa xem lại
  bool get _laAIDuyet => _suCo?['auto_approved'] == true;

  @override
  void initState() {
    super.initState();
    _tai();
    AuthStorage.getUser().then((u) {
      if (mounted && u != null) setState(() => _role = chuanHoaRole(u['role']?.toString()));
    });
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

  // [PHIÊN 25] Số người sẽ bị tính vi phạm nếu duyệt với loại đang chọn: người gửi cố tình chọn sai
  // (AI đã cảnh báo khác loại, người gửi vẫn chọn loại khác) và loại đang chọn trùng loại AI nhận ra.
  // Giống luật ở backend (approveIncident)
  int _soBiTinhKhiDuyet([String? loai]) {
    final l = loai ?? _loaiChon;
    return _reports.where((r) =>
        (r['status'] == 'pending_ai' || r['status'] == 'pending_review') &&
        r['auto_approved'] != true &&
        r['auto_decision'] == 'category_mismatch' &&
        r['category_code'] != l &&
        r['ai_predicted_category'] == l).length;
  }

  // [PHIÊN 25] Đổi loại sự cố: hỏi lại cho chắc (đổi loại có thể làm người gửi bị tính vi phạm)
  Future<void> _doiLoai(String? moi) async {
    if (moi == null || moi == _loaiChon) return;
    final tenCu = kCategoryNames[_loaiChon] ?? 'loại hiện tại';
    final tenMoi = kCategoryNames[moi] ?? moi;
    final soBiTinh = _soBiTinhKhiDuyet(moi);
    final dongY = await hienHopThoai<bool>(
      context,
      loai: LoaiThongBao.canhBao,
      icon: Icons.swap_horiz_rounded,
      tieuDe: 'Đổi sang $tenMoi?',
      noiDung: 'Bạn có chắc muốn đổi loại sự cố từ $tenCu sang $tenMoi không?',
      chiTiet: [
        if (soBiTinh > 0)
          '$soBiTinh người gửi đã chọn loại khác dù AI cảnh báo ảnh là $tenMoi. '
              'Khi bấm Duyệt, mỗi người bị tính 1 vi phạm và nhận thông báo đã bị sửa loại.',
        'Loại mới áp dụng khi bạn bấm Duyệt / Cập nhật.',
      ],
      nut: [
        const NutHopThoai('Hủy', false),
        NutHopThoai('Đổi sang $tenMoi', true, chinh: true),
      ],
    );
    if (dongY == true && mounted) setState(() => _loaiChon = moi);
  }

  void _duyet() {
    if (_mucChon == null) {
      _bao('Chọn mức độ trước khi duyệt', loai: LoaiThongBao.canhBao);
      return;
    }
    _thucHien(() => ApiService.approveIncident(widget.incidentId, _mucChon!, _loaiChon));
  }

  // [PHIÊN 21] Từ chối bằng lý do chuẩn: thấy trước lý do nào tính vi phạm cho người gửi
  Future<void> _tuChoiSuCo() async {
    final conHieuLuc = _reports.where((r) => r['status'] != 'rejected').toList();
    final mot = conHieuLuc.length == 1 ? conHieuLuc.first : null;
    final chon = await hienChonLyDoTuChoi(
      context,
      tieuDe: 'Từ chối cả sự cố',
      soBaoCao: conHieuLuc.length,
      aiDaCanhBao: mot == null ? null : mot['auto_decision'] == 'category_mismatch',
      aiDaTuDuyet: conHieuLuc.isNotEmpty && conHieuLuc.every((r) => r['auto_approved'] == true),
    );
    if (chon == null) return;
    _thucHien(() => ApiService.rejectIncident(widget.incidentId, chon.$1, chon.$2));
  }

  Future<void> _loaiReport(dynamic r) async {
    final chon = await hienChonLyDoTuChoi(
      context,
      tieuDe: 'Loại báo cáo của ${r['user'] ?? 'người gửi'}',
      aiDaCanhBao: r['auto_decision'] == 'category_mismatch',
      aiDaTuDuyet: r['auto_approved'] == true,
    );
    if (chon == null) return;
    _thucHien(() => ApiService.rejectReport(r['id'], chon.$1, chon.$2), dongMan: false);
  }

  // [PHIÊN 21] Đóng sự cố KHÔNG cần ra hiện trường (chỉ khi chưa có nhân viên nhận)
  Future<void> _daXuLy() async {
    final ghiChu = await hienNhapLyDo(
      context,
      tieuDe: 'Đóng sự cố không cần xử lý?',
      moTa: 'Dùng khi sự cố đã hết mà không cần nhân viên ra hiện trường. '
          'Tất cả ${_reports.where((r) => r['status'] != 'rejected').length} báo cáo cùng chuyển '
          'sang "Đã xử lý" và người gửi nhận được thông báo.',
      nutChinh: 'Đóng sự cố',
      loai: LoaiThongBao.thanhCong,
      icon: Icons.task_alt_rounded,
      hint: 'Vì sao đóng (ghi vào nhật ký)',
      goiY: const ['Người dân đã tự xử lý', 'Sự cố đã tự hết', 'Đơn vị khác đã xử lý xong'],
    );
    if (ghiChu == null) return;
    _thucHien(() => ApiService.resolveIncident(widget.incidentId, note: ghiChu));
  }

  // [PHIÊN 21] NGHIỆM THU: đạt -> đóng sự cố, báo người dân; chưa đạt -> trả đúng nhân viên kèm lý do
  Future<void> _nghiemThu(bool dat) async {
    final c = _suCo!['completion'] ?? {};
    if (dat) {
      final aiConThay = c['ai_status'] == 'still_detected';
      final dongY = await hienHopThoai<bool>(
        context,
        loai: aiConThay ? LoaiThongBao.canhBao : LoaiThongBao.thanhCong,
        icon: Icons.task_alt_rounded,
        tieuDe: 'Nghiệm thu đạt?',
        noiDung: 'Sự cố sẽ đóng, ${_suCo!['report_count']} người đã báo nhận thông báo đã xử lý xong.',
        chiTiet: [
          if (aiConThay) 'AI vẫn thấy sự cố trong ảnh sau sửa. Hãy xem kỹ trước khi đồng ý.',
          'Nhân viên ${_suCo!['assignee']?['name'] ?? ''} nhận thông báo nghiệm thu đạt.',
        ],
        nut: const [
          NutHopThoai('Đạt, đóng sự cố', true, chinh: true, icon: Icons.task_alt_rounded),
          NutHopThoai('Xem lại', false),
        ],
      );
      if (dongY != true) return;
      _thucHien(() => ApiService.verifyIncident(widget.incidentId, 'pass'));
      return;
    }
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Nghiệm thu chưa đạt',
      moTa: 'Việc quay lại cho nhân viên ${_suCo!['assignee']?['name'] ?? ''} kèm lý do này để sửa lại.',
      nutChinh: 'Trả lại việc',
      loai: LoaiThongBao.loi,
      icon: Icons.replay_rounded,
      hint: 'Cần sửa gì thêm',
      goiY: const [
        'Sự cố vẫn còn, chưa sửa xong',
        'Ảnh không rõ, chụp lại toàn cảnh',
        'Chưa dọn sạch vật liệu tại chỗ',
        'Ảnh không đúng vị trí sự cố',
      ],
    );
    if (lyDo == null) return;
    _thucHien(() => ApiService.verifyIncident(widget.incidentId, 'fail', reason: lyDo));
  }

  // [PHIÊN 21] Kiểm duyệt viên giao việc / giao lại cho nhân viên hiện trường
  Future<void> _giaoViec() async {
    final ds = await ApiService.getFieldOfficers();
    if (!mounted) return;
    if (ds == null) {
      _bao('Không tải được danh sách nhân viên', loai: LoaiThongBao.loi);
      return;
    }
    final id = await hienChonNhanVien(context, ds: ds, dangGiu: _suCo!['assignee']?['id']?.toString());
    if (id == null) return;
    _thucHien(() => ApiService.assignIncident(widget.incidentId, id), dongMan: false);
  }

  Future<void> _thuHoi() async {
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Thu hồi việc?',
      moTa: 'Sự cố về lại "Chờ nhận việc" để nhân viên khác nhận, hoặc bạn giao thẳng cho người khác. '
          '${_suCo!['assignee']?['name'] ?? 'Nhân viên'} nhận thông báo kèm lý do.',
      nutChinh: 'Thu hồi',
      icon: Icons.undo_rounded,
      hint: 'Lý do thu hồi',
      goiY: const ['Quá hạn mà chưa xử lý', 'Nhân viên bận việc khác', 'Cần đội chuyên trách xử lý'],
    );
    if (lyDo == null) return;
    _thucHien(() => ApiService.revokeIncident(widget.incidentId, lyDo), dongMan: false);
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

  // [PHIÊN 21] Sự cố đang xử lý / chờ nghiệm thu: chỉ hiện khung duyệt khi có báo cáo trùng mới chờ duyệt
  bool get _coBaoCaoCho =>
      _reports.any((r) => r['status'] == 'pending_ai' || r['status'] == 'pending_review');
  bool get _coTheDuyet =>
      _suCo != null &&
      _duocDuyet &&
      (['pending_review', 'approved'].contains(_suCo!['status']) ||
          (_dangXuLy.contains(_suCo!['status']) && _coBaoCaoCho));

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
                    // [PHIÊN 21] Việc chính khi chờ nghiệm thu: so ảnh trước / sau
                    if (_suCo!['completion'] != null &&
                        ['pending_verification', 'resolved', 'in_progress'].contains(_suCo!['status']))
                      XuatHien.thuTu(1, child: _phanNghiemThu()),
                    if (['approved', 'in_progress', 'pending_verification'].contains(_suCo!['status']))
                      XuatHien.thuTu(1, child: _phanXuLy()),
                    XuatHien.thuTu(2, child: _banDoNho()),
                    XuatHien.thuTu(2, child: _soSanh()),
                    if (_coTheDuyet) XuatHien.thuTu(3, child: _phanDuyet()),
                    if (_suCo!['status'] == 'approved' && _duocDuyet) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _dangGui ? null : _daXuLy,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.tot,
                            side: const BorderSide(color: AppColors.tot, width: 1.4),
                            minimumSize: const Size.fromHeight(50),
                          ),
                          icon: const Icon(Icons.task_alt_rounded),
                          label: const Text('Đóng sự cố (không cần ra hiện trường)'),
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

  // ---------- [PHIÊN 21] Xử lý tại hiện trường: ai giữ việc, hạn, giao / thu hồi ----------
  Widget _phanXuLy() {
    final s = _suCo!;
    final tt = s['status'];
    final nguoi = s['assignee'];
    final soLanLai = (s['return_count'] as num?)?.toInt() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const OBieuTuong(Icons.engineering_rounded, Color(0xFFEE8A1E), size: 36),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Xử lý tại hiện trường',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                if (tt != 'pending_verification')
                  HanXuLyChip(deadlineAt: s['deadline_at'], overdue: s['overdue'] == true),
              ],
            ),
            const SizedBox(height: 12),
            if (nguoi == null)
              Text(
                'Chưa có nhân viên nhận. Sự cố đang nằm trong "Việc cần làm" của nhân viên hiện trường'
                '${s['deadline_at'] != null ? ', hạn ${gioNgan(docGio(s['deadline_at']))}' : ''}.',
                style: const TextStyle(color: AppColors.chu2, fontSize: 13),
              )
            else
              NguoiNhanViec(
                nguoi: nguoi,
                phu: 'Nhận lúc ${gioNgan(docGio(s['assigned_at']))}'
                    '${soLanLai > 0 ? ' · làm lại $soLanLai lần' : ''}',
              ),
            if (_dieuPhoi && tt != 'pending_verification') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (tt == 'in_progress') ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _dangGui ? null : _thuHoi,
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.nguy),
                        icon: const Icon(Icons.undo_rounded, size: 18),
                        label: const Text('Thu hồi'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _dangGui ? null : _giaoViec,
                      icon: const Icon(Icons.assignment_ind_rounded, size: 18),
                      label: Text(nguoi == null ? 'Giao việc' : 'Giao người khác'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------- [PHIÊN 21] Nghiệm thu: so ảnh trước / sau ----------
  Widget _phanNghiemThu() {
    final s = _suCo!;
    final c = Map<String, dynamic>.from(s['completion']);
    final choNghiemThu = s['status'] == 'pending_verification';
    final goc = _baoCaoGoc;
    final anhTruoc = (goc?['images'] as List?)?.firstOrNull?.toString();
    final ver = s['verification'];
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: BorderSide(
          color: choNghiemThu ? AppColors.ngoc : AppColors.vien,
          width: choNghiemThu ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              choNghiemThu
                  ? 'Nghiệm thu: so ảnh trước / sau'
                  : s['status'] == 'resolved'
                      ? 'Kết quả xử lý: trước / sau'
                      : 'Lần gửi nghiệm thu trước',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            if (s['assignee'] != null || choNghiemThu)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 10),
                child: Text(
                  '${s['assignee']?['name'] ?? 'Nhân viên'} báo đã sửa xong'
                  '${((s['return_count'] as num?) ?? 0) > 0 ? ' (lần ${(s['return_count'] as num) + 1})' : ''}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                ),
              )
            else
              const SizedBox(height: 10),
            TheTruocSau(
              anhTruoc: anhTruoc,
              anhSau: (c['images'] as List?) ?? [],
              aiStatus: c['ai_status'],
              aiConfidence: c['ai_confidence'],
              distanceM: c['distance_m'],
              note: (c['note'] ?? '').toString(),
              submittedAt: c['submitted_at'],
            ),
            if (!choNghiemThu && ver != null) ...[
              const SizedBox(height: 10),
              KhungThongBao(
                loai: ver['result'] == 'pass' ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
                tieuDe: ver['result'] == 'pass' ? 'Nghiệm thu đạt' : 'Nghiệm thu chưa đạt',
                noiDung: '${ver['by_name'] ?? ''} · ${gioNgan(docGio(ver['at']))}'
                    '${(ver['reason'] ?? '').toString().isNotEmpty ? '\n${ver['reason']}' : ''}',
              ),
            ],
            if (choNghiemThu && _duocDuyet) ...[
              if (c['ai_status'] == 'still_detected') ...[
                const SizedBox(height: 10),
                const KhungThongBao(
                  loai: LoaiThongBao.canhBao,
                  icon: Icons.report_rounded,
                  tieuDe: 'AI vẫn thấy sự cố trong ảnh sau sửa',
                  noiDung: 'Có thể chưa sửa xong, hoặc ảnh chụp cả phần chưa sửa. Hãy so kỹ 2 ảnh.',
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _dangGui ? null : () => _nghiemThu(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.nguy,
                        side: const BorderSide(color: Color(0xFFF2B8B8), width: 1.4),
                        minimumSize: const Size.fromHeight(50),
                      ),
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Chưa đạt'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _dangGui ? null : () => _nghiemThu(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.tot,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      icon: const Icon(Icons.task_alt_rounded),
                      label: const Text('Nghiệm thu đạt'),
                    ),
                  ),
                ],
              ),
            ],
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
                lopNenBanDo(), // [PHIÊN 23] nền bản đồ dùng chung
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
              // Cột hẹp (3 cột chung 1 hàng): tiêu đề dài như "Kiểm duyệt" tự thu nhỏ cho vừa
              _vuaCot(Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: AppColors.xanh),
                  const SizedBox(width: 4),
                  Text(tieuDe, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ],
              )),
              const SizedBox(height: 8),
              ...noiDung,
            ],
          ),
        ),
      );

  // Không cho nội dung tràn khỏi cột: rộng quá thì thu nhỏ vừa khung, canh trái
  Widget _vuaCot(Widget con) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: con,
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
                    _vuaCot(SeverityChip(aiSeverity: s['ai_severity'])),
                  ]),
                  const SizedBox(width: 6),
                  _cot(aiDuyet ? 'AI tự duyệt' : 'Kiểm duyệt',
                      aiDuyet ? Icons.smart_toy : Icons.verified_user_outlined, [
                    _chuNho('Chốt loại',
                        daDuyet ? (kCategoryNames[s['category_code']] ?? '—') : 'Chưa duyệt'),
                    const Text('Chốt mức', style: TextStyle(fontSize: 11, color: AppColors.chu3)),
                    const SizedBox(height: 2),
                    s['severity'] != null
                        ? _vuaCot(SeverityChip(severity: s['severity']))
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
    final daDuyet = _suCo!['status'] != 'pending_review'; // [PHIÊN 21] gồm cả đang xử lý
    final aiGoiY = kSeverityNames[_suCo!['ai_severity']];
    // [PHIÊN 14B] Sự cố AI tự duyệt: kiểm duyệt viên vẫn kiểm tra lại được (xác nhận hoặc từ chối)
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
                  'AI đã tự duyệt vì nhận đúng loại người gửi chọn. '
                  'Bấm "Xác nhận" để chốt lại, hoặc "Từ chối" nếu AI duyệt sai (người gửi không bị tính vi phạm).',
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
              // [PHIÊN 21] Đã có nhân viên nhận việc thì không đổi loại nữa
              onChanged: _dangGui || _dangXuLy.contains(_suCo!['status'])
                  ? null
                  : _doiLoai, // [PHIÊN 25] hỏi lại trước khi đổi loại
            ),
            // [PHIÊN 25] Báo trước: duyệt với loại này sẽ tính vi phạm cho người cố tình chọn sai loại
            if (_soBiTinhKhiDuyet() > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Text(
                  '${_soBiTinhKhiDuyet()} người gửi đã chọn loại khác dù AI cảnh báo đây là '
                  '${kCategoryNames[_loaiChon] ?? 'loại này'}. Duyệt với loại này sẽ tính mỗi người 1 vi phạm '
                  '(sự cố vẫn được giữ để xử lý).',
                  style: const TextStyle(fontSize: 12, color: AppColors.nguy, height: 1.4),
                ),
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
                if ((!daDuyet || aiDuyet) && !_dangXuLy.contains(_suCo!['status'])) ...[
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

    // [PHIÊN 14B] AI tự duyệt (giữ mốc này kể cả khi kiểm duyệt viên xem lại sau)
    final tAIDuyet = _docGio(s['auto_approved_at']);
    if (tAIDuyet != null) {
      suKien.add(_SuKien(tAIDuyet, Icons.auto_awesome_rounded, AppColors.ngoc, 'AI tự duyệt',
          'AI nhận diện đúng loại người gửi chọn'));
    }

    // Admin duyệt hoặc từ chối (AI tự duyệt thì không có người duyệt: mốc đã thêm ở trên)
    final tDuyet = _docGio(s['reviewed_at']);
    if (tDuyet != null && !(tAIDuyet != null && s['reviewed_by_name'] == null)) {
      final nguoi = s['reviewed_by_name'] ?? 'kiểm duyệt viên';
      if (s['status'] == 'rejected') {
        suKien.add(_SuKien(tDuyet, Icons.cancel, AppColors.nguy, 'Bị từ chối',
            'bởi $nguoi · ${s['reject_reason'] ?? ''}'));
      } else {
        suKien.add(_SuKien(tDuyet, Icons.verified, AppColors.tot, 'Kiểm duyệt viên duyệt',
            'bởi $nguoi · mức ${kSeverityNames[s['severity']] ?? '—'}'));
      }
    }

    // [PHIÊN 21] Các bước xử lý + nghiệm thu (nhận việc, giao, gửi ảnh, đạt / chưa đạt, thu hồi, quá hạn)
    const buoc = {
      'claimed': ('Nhân viên nhận việc', Icons.pan_tool_alt_rounded, Color(0xFFEE8A1E)),
      'assigned': ('Được giao việc', Icons.assignment_ind_rounded, Color(0xFFEE8A1E)),
      'submitted': ('Gửi ảnh nghiệm thu', Icons.photo_camera_rounded, AppColors.ngoc),
      'verified_pass': ('Nghiệm thu đạt', Icons.task_alt_rounded, AppColors.tot),
      'verified_fail': ('Nghiệm thu chưa đạt', Icons.replay_rounded, AppColors.nguy),
      'revoked': ('Thu hồi việc', Icons.undo_rounded, AppColors.chu2),
      'overdue': ('Quá hạn xử lý', Icons.alarm_rounded, AppColors.nguy),
    };
    for (final h in (s['history'] as List?) ?? []) {
      final b = buoc[h['action']];
      final t = _docGio(h['at']);
      if (b == null || t == null) continue;
      final chiTiet = [
        if (h['by_name'] != null) 'bởi ${h['by_name']}',
        if (h['to_name'] != null && h['action'] != 'claimed') 'cho ${h['to_name']}',
        if ((h['note'] ?? '').toString().isNotEmpty) h['note'],
      ].join(' · ');
      suKien.add(_SuKien(t, b.$2, b.$3, b.$1, chiTiet));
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
          s['resolved_via'] == 'verification'
              ? 'Đóng qua nghiệm thu${s['resolved_by_name'] != null ? ' · ${s['resolved_by_name']}' : ''}'
              : s['resolved_by_name'] != null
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
            // [PHIÊN 21] Người gửi đang bị khóa quyền gửi: báo cáo cũ vẫn duyệt bình thường
            if (r['user_report_locked'] == true || r['violation_counted'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (r['user_report_locked'] == true)
                      const NhanTrangThai('Người gửi đang bị khóa quyền gửi', AppColors.nguy,
                          icon: Icons.lock_person_rounded),
                    if (r['violation_counted'] == true)
                      const NhanTrangThai('Đã tính vi phạm', AppColors.cam, icon: Icons.gpp_maybe_rounded),
                  ],
                ),
              ),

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
                  const Text('Mức AI gợi ý: ', style: TextStyle(fontWeight: FontWeight.w600)),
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

            // [PHIÊN 14B] Báo cáo được AI tự duyệt hay chuyển kiểm duyệt viên, vì sao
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
                            : 'Chuyển kiểm duyệt viên duyệt: '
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
                  onPressed: _dangGui ? null : () => _loaiReport(r),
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
