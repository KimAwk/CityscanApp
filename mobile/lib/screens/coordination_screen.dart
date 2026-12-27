import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/luoi_rong.dart'; // [PHIÊN 27]
import '../widgets/notification_bell.dart';
import '../widgets/severity_chip.dart';
import '../widgets/thong_bao_app.dart';
import '../widgets/xu_ly_widgets.dart';
import 'incident_detail_screen.dart';

// [PHIÊN 21] ĐIỀU PHỐI XỬ LÝ (Kiểm duyệt viên)
// - Băng chuyền trạng thái: Chờ nhận · Đang xử lý · Chờ nghiệm thu · Quá hạn (bấm để lọc)
// - Nhân viên hiện trường: đang làm bao nhiêu việc, quá hạn, đã xong, đạt ngay lần đầu
// - Danh sách việc: giao việc / giao lại / thu hồi ngay trên thẻ
class CoordinationScreen extends StatefulWidget {
  final VoidCallback? onThayDoi; // báo khung cập nhật số trên tab
  const CoordinationScreen({super.key, this.onThayDoi});

  @override
  State<CoordinationScreen> createState() => _CoordinationScreenState();
}

class _CoordinationScreenState extends State<CoordinationScreen> {
  List<dynamic>? _viec; // approved + in_progress
  List<dynamic> _nghiemThu = [];
  List<dynamic> _nhanVien = [];
  bool _loi = false;
  String _loc = 'chu_y'; // chu_y | cho_nhan | dang_lam | nghiem_thu | qua_han
  final Set<String> _dangGui = {};

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final kq = await Future.wait([
      ApiService.getAdminIncidents('approved'),
      ApiService.getAdminIncidents('verify'),
      ApiService.getFieldOfficers(),
    ]);
    if (!mounted) return;
    setState(() {
      _loi = kq[0] == null;
      _viec = kq[0] ?? [];
      _nghiemThu = kq[1] ?? [];
      _nhanVien = kq[2] ?? _nhanVien;
    });
  }

  String _muc(dynamic s) => (s['severity'] ?? s['ai_severity'] ?? 'none').toString();
  static const _diem = {'danger': 4, 'high': 3, 'medium': 2, 'low': 1};

  List<dynamic> get _ds {
    final viec = _viec ?? [];
    List<dynamic> ds = switch (_loc) {
      'cho_nhan' => viec.where((s) => s['status'] == 'approved').toList(),
      'dang_lam' => viec.where((s) => s['status'] == 'in_progress').toList(),
      'nghiem_thu' => _nghiemThu,
      'qua_han' => viec.where((s) => s['overdue'] == true).toList(),
      // Cần chú ý: quá hạn, hoặc nguy hiểm / cao mà chưa ai nhận
      _ =>
        viec
            .where(
              (s) =>
                  s['overdue'] == true || (s['status'] == 'approved' && (_diem[_muc(s)] ?? 0) >= 3),
            )
            .toList(),
    };
    // Quá hạn lên đầu, rồi mức nặng trước
    ds = [...ds]
      ..sort((a, b) {
        final q = _so01(b['overdue'] == true) - _so01(a['overdue'] == true);
        return q != 0 ? q : (_diem[_muc(b)] ?? 0) - (_diem[_muc(a)] ?? 0);
      });
    return ds;
  }

  Future<void> _giao(dynamic s) async {
    final id = await hienChonNhanVien(
      context,
      ds: _nhanVien,
      dangGiu: s['assignee']?['id']?.toString(),
    );
    if (id == null || !mounted) return;
    await _lam(s, () => ApiService.assignIncident(s['id'].toString(), id));
  }

  Future<void> _thuHoi(dynamic s) async {
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Thu hồi việc của ${s['assignee']?['name'] ?? 'nhân viên'}?',
      moTa: 'Sự cố về lại "Chờ nhận việc". Nhân viên nhận thông báo kèm lý do.',
      nutChinh: 'Thu hồi',
      icon: Icons.undo_rounded,
      goiY: const [
        'Quá hạn mà chưa xử lý',
        'Nhân viên bận việc khác',
        'Cần đội chuyên trách xử lý',
      ],
    );
    if (lyDo == null || !mounted) return;
    await _lam(s, () => ApiService.revokeIncident(s['id'].toString(), lyDo));
  }

  Future<void> _lam(dynamic s, Future<Map<String, dynamic>> Function() goi) async {
    final id = s['id'].toString();
    setState(() => _dangGui.add(id));
    final kq = await goi();
    if (!mounted) return;
    setState(() => _dangGui.remove(id));
    hienThongBaoNhanh(
      context,
      kq['message'] ?? '',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
    );
    if (kq['success'] == true) widget.onThayDoi?.call();
    _tai();
  }

  Future<void> _moChiTiet(dynamic s) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => IncidentDetailScreen(incidentId: s['id'].toString())),
    );
    if (mounted) _tai();
  }

  // ================= GIAO DIỆN =================

  // Băng chuyền: 4 trạm của luồng xử lý, nối bằng vạch kẻ đường
  Widget _bangChuyen() {
    final viec = _viec ?? [];
    final choNhan = viec.where((s) => s['status'] == 'approved').length;
    final dangLam = viec.where((s) => s['status'] == 'in_progress').length;
    final quaHan = viec.where((s) => s['overdue'] == true).length;
    Widget tram(String ma, String ten, int so, IconData icon, Color mau) {
      final chon = _loc == ma;
      return Expanded(
        child: NhanNhun(
          child: GestureDetector(
            onTap: () => setState(() => _loc = chon ? 'chu_y' : ma),
            child: AnimatedContainer(
              duration: Nhip.nhanh,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              decoration: BoxDecoration(
                color: chon ? AppColors.vang : AppColors.nhua2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: chon ? AppColors.nhua : mau),
                  const SizedBox(height: 8),
                  SoChay(
                    so,
                    kieu: TextStyle(
                      fontSize: 26,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: chon ? AppColors.nhua : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    ten,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: chon ? AppColors.nhua : const Color(0xFFB7C2CC),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.nhua,
        borderRadius: BorderRadius.circular(AppTheme.boBang),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              'Luồng xử lý lúc này',
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          Row(
            children: [
              tram(
                'cho_nhan',
                'Chờ nhận',
                choNhan,
                Icons.assignment_outlined,
                const Color(0xFF8DB5FF),
              ),
              const SizedBox(width: 6),
              tram('dang_lam', 'Đang xử lý', dangLam, Icons.construction_rounded, AppColors.vang),
              const SizedBox(width: 6),
              tram(
                'nghiem_thu',
                'Nghiệm thu',
                _nghiemThu.length,
                Icons.fact_check_outlined,
                const Color(0xFF6FD6C9),
              ),
              const SizedBox(width: 6),
              tram('qua_han', 'Quá hạn', quaHan, Icons.alarm_rounded, const Color(0xFFFF8A8A)),
            ],
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 3, child: VachKeDuong(day: 3, dai: 16, cach: 10)),
        ],
      ),
    );
  }

  Widget _nhanVienNgang() {
    if (_nhanVien.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(14, 8, 14, 4),
        child: KhungThongBao(
          loai: LoaiThongBao.thongTin,
          icon: Icons.engineering_rounded,
          tieuDe: 'Chưa có Nhân viên hiện trường',
          noiDung: 'Nhờ Ban quản lý cấp quyền "Nhân viên hiện trường" cho người phụ trách sửa chữa.',
        ),
      );
    }
    // Chiều cao hàng = phần cố định (khung, ảnh đại diện, thanh tiến độ) + 2 dòng chữ.
    // Chữ tính theo cỡ chữ máy đang đặt, để máy để chữ to vẫn không bị tràn đáy thẻ
    final caoChu = MediaQuery.textScalerOf(context).scale(12 + 11.5) * 1.6;
    return SizedBox(
      height: 100 + caoChu,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
        itemCount: _nhanVien.length,
        itemBuilder: (_, i) {
          final n = _nhanVien[i];
          final dangLam = (n['in_progress'] as num?)?.toInt() ?? 0;
          final quaHan = (n['overdue'] as num?)?.toInt() ?? 0;
          final tiLe = n['first_pass_rate'] as num?;
          final anh = (n['avatar_url'] ?? '').toString();
          return Container(
            width: 236, // [DF_07] đủ chỗ cho họ tên đầy đủ
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppTheme.boThe),
              border: Border.all(
                color: quaHan > 0 ? AppColors.nguy.withValues(alpha: 0.45) : AppColors.vien,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0x29EE8A1E),
                      backgroundImage: anh.isEmpty ? null : NetworkImage(AppConfig.imageUrl(anh)),
                      child: anh.isEmpty
                          ? const Icon(
                              Icons.engineering_rounded,
                              size: 17,
                              color: Color(0xFFEE8A1E),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      // [DF_07] Tên dài thì xuống dòng thứ 2 thay vì bị cắt "..."
                      child: Text(
                        '${n['name']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (dangLam / 5).clamp(0, 1).toDouble(),
                    minHeight: 6,
                    color: dangLam >= 5 ? AppColors.nguy : const Color(0xFFEE8A1E),
                    backgroundColor: AppColors.vien,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Đang làm $dangLam/5${quaHan > 0 ? ' · $quaHan quá hạn' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: quaHan > 0 ? AppColors.nguy : AppColors.chu,
                  ),
                ),
                Text(
                  'Xong ${n['completed'] ?? 0}${tiLe != null ? ' · đạt lần đầu ${(tiLe * 100).round()}%' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.chu2),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _boLoc() {
    const cac = [
      ('chu_y', 'Cần chú ý'),
      ('cho_nhan', 'Chờ nhận'),
      ('dang_lam', 'Đang xử lý'),
      ('nghiem_thu', 'Chờ nghiệm thu'),
      ('qua_han', 'Quá hạn'),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          for (final (ma, ten) in cac)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                showCheckmark: false,
                label: Text(ten),
                selected: _loc == ma,
                onSelected: (_) => setState(() => _loc = ma),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ds = _ds;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Điều phối xử lý'),
        actions: [
          const NotificationBell(),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Tải lại', onPressed: _tai),
        ],
      ),
      body: _viec == null
          ? const DanhSachXuong(anh: 0, soThe: 4)
          : RefreshIndicator(
              onRefresh: _tai,
              // [PHIÊN 27] Màn rộng (web): thẻ việc chia 2-3 cột
              child: LayoutBuilder(builder: (context, c) => ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  XuatHien(child: _bangChuyen()),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
                    child: Text(
                      'Nhân viên hiện trường',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  _nhanVienNgang(),
                  const SizedBox(height: 6),
                  _boLoc(),
                  if (_loi)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 4, 14, 4),
                      child: KhungThongBao(
                        loai: LoaiThongBao.loi,
                        tieuDe: 'Không tải được danh sách việc',
                      ),
                    ),
                  if (ds.isEmpty && !_loi)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(32, 30, 32, 10),
                      child: Column(
                        children: [
                          OBieuTuong(Icons.verified_rounded, AppColors.tot, size: 60),
                          SizedBox(height: 12),
                          Text(
                            'Không có việc nào cần chú ý',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ...hangLuoi([
                    for (var i = 0; i < ds.length; i++)
                      XuatHien.thuTu(i, key: ValueKey('${_loc}_${ds[i]['id']}'), child: _the(ds[i])),
                  ], soCotLuoi(c.maxWidth)),
                ],
              )),
            ),
    );
  }

  Widget _the(dynamic s) {
    final tt = s['status'].toString();
    final mau = kSeverityColors[_muc(s)] ?? AppColors.chu3;
    final dangGui = _dangGui.contains(s['id'].toString());
    final diaChi = (s['address_text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.boThe),
          side: BorderSide(
            color: s['overdue'] == true ? AppColors.nguy.withValues(alpha: 0.5) : AppColors.vien,
            width: s['overdue'] == true ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: () => _moChiTiet(s),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 6, color: mau),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(kCategoryIcons[s['category_code']] ?? Icons.report, size: 18),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                kCategoryNames[s['category_code']] ?? 'Sự cố',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                              ),
                            ),
                            SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                          ],
                        ),
                        if (diaChi.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              diaChi,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            NhanTrangThai(
                              tt == 'in_progress' && s['assignee'] != null
                                  ? '${s['assignee']['name']} đang làm'
                                  : kIncidentStatusNames[tt] ?? tt,
                              kIncidentStatusColors[tt] ?? AppColors.chu2,
                              icon: kIncidentStatusIcons[tt],
                            ),
                            if (tt != 'pending_verification')
                              HanXuLyChip(
                                deadlineAt: s['deadline_at'],
                                overdue: s['overdue'] == true,
                              ),
                            if (tt == 'pending_verification')
                              AiKiemLaiNhan(
                                aiStatus: s['completion']?['ai_status'],
                                confidence: s['completion']?['ai_confidence'],
                              ),
                          ],
                        ),
                        if (tt != 'pending_verification')
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              spacing: 4,
                              children: [
                                if (tt == 'in_progress')
                                  TextButton.icon(
                                    onPressed: dangGui ? null : () => _thuHoi(s),
                                    style: TextButton.styleFrom(foregroundColor: AppColors.nguy),
                                    icon: const Icon(Icons.undo_rounded, size: 18),
                                    label: const Text('Thu hồi'),
                                  ),
                                TextButton.icon(
                                  onPressed: dangGui ? null : () => _giao(s),
                                  icon: const Icon(Icons.assignment_ind_rounded, size: 18),
                                  label: Text(
                                    s['assignee'] == null ? 'Giao việc' : 'Giao người khác',
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Bool -> 0/1 để so sánh khi sắp xếp
int _so01(bool b) => b ? 1 : 0;
