import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../app_constants.dart';
import '../services/api_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/notification_bell.dart';
import '../widgets/severity_chip.dart';
import '../widgets/su_co_quanh_ban.dart' show soMet;
import '../widgets/thong_bao_app.dart';
import '../widgets/xu_ly_widgets.dart';
import 'field_task_detail_screen.dart';

// [PHIÊN 21] DANH SÁCH VIỆC CỦA NHÂN VIÊN HIỆN TRƯỜNG
// cuaToi = false: "Việc cần làm" - sự cố đã duyệt chưa ai nhận, quá hạn và nguy hiểm lên đầu
// cuaToi = true : "Việc của tôi" - đang làm / chờ nghiệm thu / đã xong; việc bị trả lại lên đầu
class FieldTasksScreen extends StatefulWidget {
  final bool cuaToi;
  final void Function(dynamic viec)? onXemBanDo;
  final VoidCallback? onThayDoi; // nhận việc / gửi nghiệm thu xong: khung cập nhật số trên tab
  final VoidCallback? onMoViecCuaToi;
  final VoidCallback? onMoViecCanLam;

  const FieldTasksScreen({
    super.key,
    required this.cuaToi,
    this.onXemBanDo,
    this.onThayDoi,
    this.onMoViecCuaToi,
    this.onMoViecCanLam,
  });

  @override
  State<FieldTasksScreen> createState() => _FieldTasksScreenState();
}

class _FieldTasksScreenState extends State<FieldTasksScreen> {
  List<dynamic>? _ds; // null = đang tải
  List<dynamic>? _daXong; // tab "Đã xong" của Việc của tôi
  Map<String, dynamic> _dem = {};
  Map<String, dynamic>? _thongKe;
  bool _loi = false;
  String _loc = 'tat_ca'; // tat_ca | nguy | qua_han
  bool _ganToi = false; // sắp theo khoảng cách
  bool _xemDaXong = false;
  LatLng? _toi;
  final Set<String> _dangNhan = {};

  @override
  void initState() {
    super.initState();
    _tai();
    _layViTri();
  }

  Future<void> _tai() async {
    setState(() => _loi = false);
    final kq = await ApiService.getTasks(widget.cuaToi ? 'mine' : 'open');
    final xong = widget.cuaToi ? await ApiService.getTasks('done') : null;
    final tk = widget.cuaToi ? await ApiService.getMyTaskStats() : null;
    if (!mounted) return;
    setState(() {
      _loi = kq['success'] != true;
      _ds = kq['success'] == true ? (kq['data']['items'] as List? ?? []) : [];
      _dem = kq['success'] == true ? Map<String, dynamic>.from(kq['data']['counts'] ?? {}) : {};
      _daXong = xong?['success'] == true ? (xong!['data']['items'] as List? ?? []) : _daXong;
      if (tk?['success'] == true) _thongKe = Map<String, dynamic>.from(tk!['data']);
    });
  }

  // Vị trí hiện tại để hiện "cách bạn ... km" (đã cấp quyền thì lấy, không hỏi lại)
  Future<void> _layViTri() async {
    try {
      final quyen = await Geolocator.checkPermission();
      if (quyen == LocationPermission.denied || quyen == LocationPermission.deniedForever) return;
      final p = await Geolocator.getLastKnownPosition() ?? await Geolocator.getCurrentPosition();
      if (mounted) setState(() => _toi = LatLng(p.latitude, p.longitude));
    } catch (_) {}
  }

  double? _cach(dynamic v) {
    if (_toi == null || v['latitude'] == null) return null;
    return soMet(
      _toi!,
      LatLng((v['latitude'] as num).toDouble(), (v['longitude'] as num).toDouble()),
    );
  }

  String _chuCach(double m) => m < 1000
      ? '${(m / 10).round() * 10} m'
      : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

  String _muc(dynamic v) => (v['severity'] ?? v['ai_severity'] ?? 'none').toString();

  List<dynamic> get _dsHien {
    final goc = _xemDaXong ? (_daXong ?? []) : (_ds ?? []);
    var ds = goc.where((v) {
      if (_loc == 'nguy') return _muc(v) == 'danger';
      if (_loc == 'qua_han') return v['overdue'] == true;
      return true;
    }).toList();
    if (_ganToi && _toi != null && !_xemDaXong) {
      ds = [...ds]..sort((a, b) => (_cach(a) ?? 1e12).compareTo(_cach(b) ?? 1e12));
    }
    return ds;
  }

  Future<void> _moChiTiet(dynamic v, {bool chupNgay = false}) async {
    final thayDoi = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FieldTaskDetailScreen(
          taskId: v['id'].toString(),
          moChupAnhNgay: chupNgay,
          onXemBanDo: widget.onXemBanDo,
        ),
      ),
    );
    if (!mounted) return;
    if (thayDoi == true) widget.onThayDoi?.call();
    _tai();
  }

  Future<void> _nhan(dynamic v) async {
    final id = v['id'].toString();
    setState(() => _dangNhan.add(id));
    final kq = await ApiService.claimTask(id);
    if (!mounted) return;
    setState(() => _dangNhan.remove(id));
    if (kq['success'] == true) {
      hienThongBaoNhanh(
        context,
        'Việc đã vào "Việc của tôi". Hãy tới hiện trường xử lý',
        tieuDe: 'Đã nhận việc',
        loai: LoaiThongBao.thanhCong,
        nutHanhDong: 'Xem',
        khiBam: widget.onMoViecCuaToi,
      );
      widget.onThayDoi?.call();
    } else {
      hienThongBaoNhanh(
        context,
        kq['message'] ?? 'Nhận việc thất bại',
        loai: kq['code'] == 'ALREADY_CLAIMED' ? LoaiThongBao.canhBao : LoaiThongBao.loi,
      );
    }
    _tai();
  }

  // ================= GIAO DIỆN =================

  // Đầu trang nền nhựa đường + vạch kẻ đường vàng: con số chính của tab
  Widget _dauTrang() {
    final ds = _ds ?? [];
    final quaHan = ds.where((v) => v['overdue'] == true).length;
    final nguy = ds.where((v) => _muc(v) == 'danger').length;
    final traLai = ds.where((v) => v['returned_reason'] != null).length;
    final dangLam = ds.where((v) => v['status'] == 'in_progress').length;
    final choNT = ds.where((v) => v['status'] == 'pending_verification').length;
    final so = widget.cuaToi ? dangLam : ds.length;
    final tk = _thongKe;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      decoration: BoxDecoration(
        color: AppColors.nhua,
        borderRadius: BorderRadius.circular(AppTheme.boBang),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SoChay(
                  so,
                  kieu: const TextStyle(
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    color: AppColors.vang,
                    height: 1,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      widget.cuaToi ? 'việc bạn đang làm' : 'việc đang chờ người nhận',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4, child: VachKeDuong(day: 4, dai: 22, cach: 14)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.cuaToi
                  ? [
                      if (traLai > 0)
                        _oNho('$traLai cần làm lại', AppColors.nguy, Icons.replay_rounded),
                      _oNho('$choNT chờ nghiệm thu', AppColors.ngoc, Icons.fact_check_outlined),
                      if (tk != null)
                        _oNho('${tk['completed'] ?? 0} đã xong', AppColors.tot, Icons.task_alt),
                      if (tk?['first_pass_rate'] != null)
                        _oNho(
                          'Đạt ngay lần đầu ${(((tk!['first_pass_rate']) as num) * 100).round()}%',
                          AppColors.vang,
                          Icons.workspace_premium_rounded,
                        ),
                    ]
                  : [
                      _oNho(
                        '$quaHan quá hạn',
                        quaHan > 0 ? AppColors.nguy : const Color(0xFF8E9BA7),
                        Icons.alarm_rounded,
                      ),
                      _oNho(
                        '$nguy nguy hiểm',
                        nguy > 0 ? AppColors.cam : const Color(0xFF8E9BA7),
                        Icons.warning_amber_rounded,
                      ),
                      _oNho(
                        '${(_dem['mine'] as num?)?.toInt() ?? 0} việc của bạn',
                        AppColors.vang,
                        Icons.construction_rounded,
                        onTap: widget.onMoViecCuaToi,
                      ),
                    ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _oNho(String chu, Color mau, IconData icon, {VoidCallback? onTap}) => Material(
    color: AppColors.nhua2,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: mau),
            const SizedBox(width: 5),
            Text(
              chu,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (onTap != null)
              const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF8E9BA7)),
          ],
        ),
      ),
    ),
  );

  Widget _thanhLoc() {
    final soDaXong = (_dem['done'] as num?)?.toInt() ?? (_daXong?.length ?? 0);
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          if (widget.cuaToi) ...[
            ChoiceChip(
              showCheckmark: false,
              label: Text('Đang giữ  ${_ds?.length ?? 0}'),
              selected: !_xemDaXong,
              onSelected: (_) => setState(() => _xemDaXong = false),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              showCheckmark: false,
              avatar: const Icon(Icons.task_alt_rounded, size: 16, color: AppColors.tot),
              label: Text('Đã xong 30 ngày  $soDaXong'),
              selected: _xemDaXong,
              onSelected: (_) => setState(() => _xemDaXong = true),
            ),
          ] else ...[
            for (final (ma, ten) in const [
              ('tat_ca', 'Tất cả'),
              ('nguy', 'Nguy hiểm'),
              ('qua_han', 'Quá hạn'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  label: Text(ten),
                  selected: _loc == ma,
                  onSelected: (_) => setState(() => _loc = ma),
                ),
              ),
            FilterChip(
              showCheckmark: false,
              avatar: Icon(
                Icons.near_me_rounded,
                size: 16,
                color: _ganToi ? AppColors.xanh : AppColors.chu2,
              ),
              label: Text(_toi == null ? 'Gần tôi (chưa có vị trí)' : 'Gần tôi trước'),
              selected: _ganToi,
              onSelected: _toi == null ? null : (v) => setState(() => _ganToi = v),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ds = _dsHien;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.cuaToi ? 'Việc của tôi' : 'Việc cần làm'),
        actions: [
          const NotificationBell(),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Tải lại', onPressed: _tai),
        ],
      ),
      body: _ds == null
          ? const DanhSachXuong(anh: 84)
          : RefreshIndicator(
              onRefresh: _tai,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  XuatHien(child: _dauTrang()),
                  _thanhLoc(),
                  if (_loi)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: KhungThongBao(
                        loai: LoaiThongBao.loi,
                        tieuDe: 'Không tải được danh sách việc',
                        noiDung: 'Kéo xuống để thử lại.',
                      ),
                    ),
                  if (ds.isEmpty && !_loi) _trong(),
                  for (var i = 0; i < ds.length; i++)
                    XuatHien.thuTu(
                      i,
                      key: ValueKey('${_xemDaXong}_${_loc}_${ds[i]['id']}'),
                      child: _theViec(ds[i]),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _trong() {
    final (IconData icon, String tieuDe, String phu) = widget.cuaToi
        ? _xemDaXong
              ? (
                  Icons.inventory_2_outlined,
                  'Chưa có việc hoàn thành',
                  'Việc nghiệm thu đạt trong 30 ngày sẽ hiện ở đây',
                )
              : (
                  Icons.construction_rounded,
                  'Bạn chưa giữ việc nào',
                  'Vào "Việc cần làm" để nhận việc mới',
                )
        : _loc == 'tat_ca'
        ? (Icons.verified_rounded, 'Không còn việc chờ nhận', 'Mọi sự cố đã có người xử lý')
        : (
            Icons.filter_alt_off_rounded,
            'Không có việc khớp bộ lọc',
            'Chọn "Tất cả" để xem mọi việc',
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 20),
      child: Column(
        children: [
          OBieuTuong(icon, AppColors.tot, size: 64),
          const SizedBox(height: 14),
          Text(tieuDe, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            phu,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.chu2),
          ),
          if (widget.cuaToi && !_xemDaXong && widget.onMoViecCanLam != null) ...[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: widget.onMoViecCanLam,
              icon: const Icon(Icons.assignment_rounded),
              label: const Text('Xem việc cần làm'),
            ),
          ],
        ],
      ),
    );
  }

  // 1 thẻ việc kiểu "phiếu công việc": dải màu mức độ, ảnh, loại, địa chỉ, hạn xử lý, nút hành động
  Widget _theViec(dynamic v) {
    final muc = _muc(v);
    final mau = kSeverityColors[muc] ?? AppColors.chu3;
    final cach = _cach(v);
    final traLai = v['returned_reason'] != null;
    final choNT = v['status'] == 'pending_verification';
    final daXong = v['status'] == 'resolved';
    final diaChi = (v['address_text'] ?? '').toString();
    final dangNhan = _dangNhan.contains(v['id'].toString());

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
      child: NhanNhun(
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.boThe),
            side: BorderSide(
              color: traLai ? AppColors.nguy.withValues(alpha: 0.5) : AppColors.vien,
              width: traLai ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _moChiTiet(v),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (traLai)
                  Container(
                    color: AppColors.nguyNhat,
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.replay_rounded, size: 17, color: AppColors.nguy),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Nghiệm thu chưa đạt: ${v['returned_reason']}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFA32626),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 6, color: mau),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: AnhBo(
                          duongDan: daXong
                              ? (v['completion']?['image_url'] ?? v['image_url'])
                              : v['image_url'],
                          width: 84,
                          height: 84,
                          bo: 14,
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    kCategoryIcons[v['category_code']] ?? Icons.report,
                                    size: 18,
                                    color: AppColors.chu,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      kCategoryNames[v['category_code']] ?? 'Sự cố',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  SeverityChip(
                                    severity: v['severity'],
                                    aiSeverity: v['ai_severity'],
                                  ),
                                ],
                              ),
                              if (diaChi.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  diaChi,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (daXong)
                                    NhanTrangThai(
                                      'Xong ${gioNgan(docGio(v['resolved_at']))}',
                                      AppColors.tot,
                                      icon: Icons.task_alt_rounded,
                                    )
                                  else if (choNT)
                                    const NhanTrangThai(
                                      'Chờ nghiệm thu',
                                      AppColors.ngoc,
                                      icon: Icons.fact_check_outlined,
                                    )
                                  else
                                    HanXuLyChip(
                                      deadlineAt: v['deadline_at'],
                                      overdue: v['overdue'] == true,
                                    ),
                                  if (cach != null && !daXong)
                                    NhanTrangThai(
                                      _chuCach(cach),
                                      AppColors.chu2,
                                      icon: Icons.near_me_rounded,
                                    ),
                                  if (((v['report_count'] as num?) ?? 0) > 1)
                                    NhanTrangThai(
                                      '${v['report_count']} người báo',
                                      AppColors.chu2,
                                      icon: Icons.people_alt_rounded,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Nút hành động chính của thẻ
                if (!daXong)
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.vien)),
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Row(
                      children: [
                        TextButton.icon(
                          onPressed: widget.onXemBanDo == null ? null : () => widget.onXemBanDo!(v),
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: const Text('Bản đồ'),
                        ),
                        const Spacer(),
                        if (!widget.cuaToi)
                          ElevatedButton.icon(
                            onPressed: dangNhan ? null : () => _nhan(v),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            icon: dangNhan
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.pan_tool_alt_rounded, size: 18),
                            label: const Text('Nhận việc'),
                          )
                        else if (!choNT)
                          ElevatedButton.icon(
                            onPressed: () => _moChiTiet(v, chupNgay: true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.tot,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            icon: const Icon(Icons.photo_camera_rounded, size: 18),
                            label: Text(traLai ? 'Chụp lại sau khi sửa' : 'Báo đã sửa xong'),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Text(
                              'Đang chờ Kiểm duyệt viên xem',
                              style: TextStyle(fontSize: 12.5, color: AppColors.chu2),
                            ),
                          ),
                      ],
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
