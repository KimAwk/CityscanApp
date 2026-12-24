import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../app_constants.dart';
// [PHIÊN 27] Web không chạy được AI trên máy: dùng bản rỗng để biên dịch được
import '../services/ai_tren_may_web.dart' if (dart.library.io) '../services/ai_tren_may.dart'; // [PHIÊN 22]
import '../services/api_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/severity_chip.dart';
import '../widgets/su_co_quanh_ban.dart' show soMet;
import '../widgets/thong_bao_app.dart';
import '../widgets/xu_ly_widgets.dart';
import '../widgets/lop_ban_do.dart'; // [PHIÊN 23]
import '../services/vi_tri.dart'; // [PHIÊN 23]

// [PHIÊN 21] CHI TIẾT 1 VIỆC (Nhân viên hiện trường)
// Xem ảnh người dân chụp, vị trí, hạn xử lý, nhật ký; nhận việc; báo đã sửa xong bằng ảnh chụp
// TẠI CHỖ: chỉ mở camera (không chọn ảnh thư viện), GPS lúc chụp phải trong 50 m quanh vị trí sự cố
class FieldTaskDetailScreen extends StatefulWidget {
  final String taskId;
  final bool moChupAnhNgay; // bấm "Báo đã sửa xong" ở danh sách: mở luôn bảng chụp ảnh
  final void Function(dynamic viec)? onXemBanDo;

  const FieldTaskDetailScreen({
    super.key,
    required this.taskId,
    this.moChupAnhNgay = false,
    this.onXemBanDo,
  });

  @override
  State<FieldTaskDetailScreen> createState() => _FieldTaskDetailScreenState();
}

class _FieldTaskDetailScreenState extends State<FieldTaskDetailScreen> {
  Map<String, dynamic>? _d; // { incident, reports, can_claim, is_mine }
  bool _loi = false;
  bool _dangGui = false;
  bool _daThayDoi = false; // báo cho danh sách tải lại khi quay về
  LatLng? _toi;

  Map<String, dynamic> get _s => Map<String, dynamic>.from(_d!['incident']);
  List<dynamic> get _reports => (_d!['reports'] as List?) ?? [];

  @override
  void initState() {
    super.initState();
    _tai(moChup: widget.moChupAnhNgay);
    _layViTri();
  }

  Future<void> _tai({bool moChup = false}) async {
    final kq = await ApiService.getTask(widget.taskId);
    if (!mounted) return;
    setState(() {
      _loi = kq['success'] != true;
      if (kq['success'] == true) _d = Map<String, dynamic>.from(kq['data']);
    });
    if (moChup && _coTheGui) _baoXong();
  }

  Future<void> _layViTri() async {
    try {
      final quyen = await Geolocator.checkPermission();
      if (quyen == LocationPermission.denied || quyen == LocationPermission.deniedForever) return;
      final p = await layViTriHienTai(); // [PHIÊN 23] có giới hạn thời gian chờ GPS
      if (p != null && mounted) setState(() => _toi = LatLng(p.latitude, p.longitude));
    } catch (_) {}
  }

  LatLng get _diem =>
      LatLng((_s['latitude'] as num).toDouble(), (_s['longitude'] as num).toDouble());

  bool get _coTheNhan => _d?['can_claim'] == true;
  bool get _laCuaToi => _d?['is_mine'] == true;
  bool get _coTheGui => _d != null && _laCuaToi && _s['status'] == 'in_progress';

  Future<void> _nhan() async {
    setState(() => _dangGui = true);
    final kq = await ApiService.claimTask(widget.taskId);
    if (!mounted) return;
    setState(() => _dangGui = false);
    hienThongBaoNhanh(
      context,
      kq['message'] ?? '',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.canhBao,
    );
    if (kq['success'] == true) _daThayDoi = true;
    _tai();
  }

  // Mở bảng gửi nghiệm thu: chụp ảnh + kiểm tra GPS + ghi chú
  Future<void> _baoXong() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      isDismissible: false,
      builder: (_) => _BangNghiemThu(taskId: widget.taskId, diemSuCo: _diem),
    );
    if (ok != true || !mounted) return;
    _daThayDoi = true;
    await hienThanhCong(
      context,
      tieuDe: 'Đã gửi nghiệm thu',
      noiDung: 'Kiểm duyệt viên sẽ so ảnh trước / sau. Không đạt thì việc quay lại "Việc của tôi" kèm lý do.',
      nut: 'Đóng',
    );
    if (mounted) _tai();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (daDong, _) {
        if (!daDong) Navigator.pop(context, _daThayDoi);
      },
      child: Scaffold(
        backgroundColor: AppColors.nen,
        body: _d == null
            ? (_loi
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Không tải được việc'),
                          TextButton(onPressed: _tai, child: const Text('Thử lại')),
                        ],
                      ),
                    )
                  : const SafeArea(child: DanhSachXuong(anh: 0, soThe: 4)))
            : RefreshIndicator(
                onRefresh: _tai,
                child: CustomScrollView(
                  slivers: [
                    _dau(),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
                      sliver: SliverList.list(
                        children: [
                          if (_s['status'] == 'in_progress' &&
                              _s['verification']?['result'] == 'fail')
                            XuatHien(child: _traLai()),
                          XuatHien.thuTu(0, child: _theViTri()),
                          if (_s['completion'] != null) XuatHien.thuTu(1, child: _theTruocSau()),
                          XuatHien.thuTu(2, child: _theAnhNguoiDan()),
                          XuatHien.thuTu(3, child: _theNhatKy()),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: _d == null ? null : _thanhHanhDong(),
      ),
    );
  }

  // Đầu trang: ảnh lớn + loại + mức + trạng thái + hạn
  Widget _dau() {
    final s = _s;
    final anh = _reports
        .where((r) => r['status'] != 'rejected')
        .expand((r) => (r['images'] as List?) ?? [])
        .toList();
    final tt = s['status'].toString();
    return SliverAppBar(
      pinned: true,
      expandedHeight: 270,
      backgroundColor: AppColors.nhua,
      foregroundColor: Colors.white,
      leading: BackButton(onPressed: () => Navigator.pop(context, _daThayDoi)),
      title: Text(kCategoryNames[s['category_code']] ?? 'Việc'),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (anh.isNotEmpty)
              AnhBo(duongDan: anh.first.toString(), height: 270, bo: 0, tieuDe: 'Ảnh người dân báo')
            else
              Container(color: AppColors.nhua2),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0x00000000), Color(0xE61C2630)],
                  stops: [0, 0.35, 1],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                      const SizedBox(width: 6),
                      _vienSang(
                        kIncidentStatusNames[tt] ?? tt,
                        kIncidentStatusIcons[tt] ?? Icons.circle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (s['address_text'] ?? '').toString().isEmpty
                        ? 'Chưa có địa chỉ'
                        : s['address_text'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (['approved', 'in_progress'].contains(tt))
                    HanXuLyChip(
                      deadlineAt: s['deadline_at'],
                      overdue: s['overdue'] == true,
                      lon: true,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vienSang(String chu, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 4),
        Text(
          chu,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _traLai() {
    final v = Map<String, dynamic>.from(_s['verification']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: KhungThongBao(
        loai: LoaiThongBao.loi,
        icon: Icons.replay_rounded,
        tieuDe: 'Nghiệm thu chưa đạt (lần ${_s['return_count'] ?? 1}), cần làm lại',
        noiDungRieng: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${v['reason']}\n',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: '${v['by_name'] ?? 'Kiểm duyệt viên'} · ${gioNgan(docGio(v['at']))}'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _the(String tieuDe, Widget noiDung, {IconData? icon, Widget? phai}) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19, color: AppColors.chu2),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  tieuDe,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              ?phai,
            ],
          ),
          const SizedBox(height: 10),
          noiDung,
        ],
      ),
    ),
  );

  // Bản đồ nhỏ: vị trí sự cố + vị trí của tôi, khoảng cách
  Widget _theViTri() {
    final diem = _diem;
    final mau = kSeverityColors[_s['severity'] ?? _s['ai_severity']] ?? AppColors.chu2;
    final met = _toi == null ? null : soMet(_toi!, diem);
    return _the(
      'Vị trí hiện trường',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.boO),
            child: SizedBox(
              height: 170,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: diem,
                  initialZoom: 16,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  lopNenBanDo(), // [PHIÊN 23] nền bản đồ dùng chung
                  MarkerLayer(
                    markers: [
                      if (_toi != null)
                        Marker(
                          point: _toi!,
                          width: 40,
                          height: 40,
                          child: const VongLan(
                            mau: AppColors.xanh,
                            size: 40,
                            child: CircleAvatar(radius: 7, backgroundColor: AppColors.xanh),
                          ),
                        ),
                      Marker(
                        point: diem,
                        width: 42,
                        height: 42,
                        child: Container(
                          decoration: BoxDecoration(
                            color: mau,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                          ),
                          child: Icon(
                            kCategoryIcons[_s['category_code']] ?? Icons.report,
                            color: Colors.white,
                            size: 21,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (met != null)
                NhanTrangThai(
                  met <= kBanKinhNghiemThu ? 'Bạn đang ở hiện trường' : 'Bạn cách ${_chuMet(met)}',
                  met <= kBanKinhNghiemThu ? AppColors.tot : AppColors.xanh,
                  icon: Icons.near_me_rounded,
                ),
              NhanTrangThai(
                '${_s['report_count'] ?? 1} người báo',
                AppColors.chu2,
                icon: Icons.people_alt_rounded,
              ),
              if (_s['approved_at'] != null)
                NhanTrangThai(
                  'Duyệt ${gioNgan(docGio(_s['approved_at']))}',
                  AppColors.chu2,
                  icon: Icons.verified_outlined,
                ),
            ],
          ),
          if (widget.onXemBanDo != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.pop(context, _daThayDoi);
                  widget.onXemBanDo!(_s);
                },
                icon: const Icon(Icons.map_rounded),
                label: const Text('Xem trên bản đồ lớn'),
              ),
            ),
          ],
        ],
      ),
      icon: Icons.place_outlined,
    );
  }

  String _chuMet(double m) => m < 1000
      ? '${(m / 10).round() * 10} m'
      : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

  Widget _theTruocSau() {
    final c = Map<String, dynamic>.from(_s['completion']);
    final goc = _reports.firstWhere((r) => r['status'] != 'rejected', orElse: () => null);
    final anhTruoc = (goc?['images'] as List?)?.firstOrNull?.toString();
    return _the(
      _s['status'] == 'resolved' ? 'Kết quả: trước / sau' : 'Ảnh đã gửi nghiệm thu',
      TheTruocSau(
        anhTruoc: anhTruoc,
        anhSau: (c['images'] as List?) ?? [],
        aiStatus: c['ai_status'],
        aiConfidence: c['ai_confidence'],
        distanceM: c['distance_m'],
        note: (c['note'] ?? '').toString(),
        submittedAt: c['submitted_at'],
      ),
      icon: Icons.compare_rounded,
    );
  }

  // Ảnh + mô tả của các người dân đã báo
  Widget _theAnhNguoiDan() {
    final hopLe = _reports.where((r) => r['status'] != 'rejected').toList();
    return _the(
      'Người dân báo (${hopLe.length})',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: hopLe.map((r) {
          final anh = (r['images'] as List?) ?? [];
          final moTa = (r['description'] ?? '').toString();
          final traLoi = kAnswerNames[r['user_answer']];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnhBo(
                  duongDan: anh.isEmpty ? null : anh.first.toString(),
                  width: 72,
                  height: 72,
                  bo: 12,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gioNgan(docGio(r['created_at'])),
                        style: const TextStyle(fontSize: 12, color: AppColors.chu3),
                      ),
                      if (traLoi != null)
                        Text(
                          traLoi,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      if (moTa.isNotEmpty) Text(moTa, style: const TextStyle(fontSize: 13)),
                      if (traLoi == null && moTa.isEmpty)
                        const Text(
                          'Không có mô tả',
                          style: TextStyle(fontSize: 13, color: AppColors.chu3),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
      icon: Icons.photo_library_outlined,
    );
  }

  static const Map<String, (String, IconData, Color)> _hanhDong = {
    'approved': ('Sự cố được duyệt', Icons.verified_rounded, AppColors.xanh),
    'claimed': ('Nhận việc', Icons.pan_tool_alt_rounded, Color(0xFFEE8A1E)),
    'assigned': ('Được giao việc', Icons.assignment_ind_rounded, Color(0xFFEE8A1E)),
    'submitted': ('Gửi ảnh nghiệm thu', Icons.photo_camera_rounded, AppColors.ngoc),
    'verified_pass': ('Nghiệm thu đạt', Icons.task_alt_rounded, AppColors.tot),
    'verified_fail': ('Nghiệm thu chưa đạt', Icons.replay_rounded, AppColors.nguy),
    'revoked': ('Thu hồi việc', Icons.undo_rounded, AppColors.chu2),
    'overdue': ('Quá hạn xử lý', Icons.alarm_rounded, AppColors.nguy),
    'closed_citizens': ('Người dân xác nhận đã hết', Icons.how_to_vote_rounded, AppColors.tot),
    'closed_moderator': ('Kiểm duyệt viên đóng sự cố', Icons.task_alt_rounded, AppColors.tot),
  };

  Widget _theNhatKy() {
    final ls = ((_s['history'] as List?) ?? []).reversed.toList();
    if (ls.isEmpty) return const SizedBox.shrink();
    return _the(
      'Nhật ký xử lý',
      Column(
        children: List.generate(ls.length, (i) {
          final h = ls[i];
          final (ten, icon, mau) =
              _hanhDong[h['action']] ?? ('Cập nhật', Icons.circle, AppColors.chu2);
          final ai = [
            if (h['by_name'] != null) h['by_name'],
            if (h['to_name'] != null && h['action'] != 'claimed') '→ ${h['to_name']}',
          ].join(' ');
          final note = (h['note'] ?? '').toString();
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 28,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: mau.withValues(alpha: 0.14),
                        child: Icon(icon, size: 15, color: mau),
                      ),
                      if (i < ls.length - 1)
                        Expanded(child: Container(width: 2, color: AppColors.vien)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < ls.length - 1 ? 12 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ten, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${gioNgan(docGio(h['at']))}${ai.isEmpty ? '' : ' · $ai'}',
                          style: const TextStyle(fontSize: 12, color: AppColors.chu3),
                        ),
                        if (note.isNotEmpty) Text(note, style: const TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
      icon: Icons.history_rounded,
    );
  }

  Widget _thanhHanhDong() {
    final tt = _s['status'];
    Widget nut;
    if (_coTheNhan) {
      nut = ElevatedButton.icon(
        onPressed: _dangGui ? null : _nhan,
        icon: const Icon(Icons.pan_tool_alt_rounded),
        label: const Text('Nhận việc này'),
      );
    } else if (_coTheGui) {
      nut = ElevatedButton.icon(
        onPressed: _baoXong,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.tot,
          foregroundColor: Colors.white,
        ),
        icon: const Icon(Icons.photo_camera_rounded),
        label: Text(
          _s['verification']?['result'] == 'fail' ? 'Chụp lại sau khi sửa' : 'Chụp ảnh sau khi sửa',
        ),
      );
    } else {
      final (String chu, IconData icon) = switch (tt) {
        'pending_verification' => (
          'Đang chờ Kiểm duyệt viên nghiệm thu',
          Icons.hourglass_top_rounded,
        ),
        'resolved' => ('Đã nghiệm thu đạt', Icons.task_alt_rounded),
        'in_progress' => (
          '${_s['assignee']?['name'] ?? 'Người khác'} đang xử lý',
          Icons.engineering_rounded,
        ),
        _ => (kIncidentStatusNames[tt] ?? '', Icons.info_outline),
      };
      nut = OutlinedButton.icon(onPressed: null, icon: Icon(icon), label: Text(chu));
    }
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.vien)),
        ),
        child: SizedBox(height: 52, child: nut),
      ),
    );
  }
}

// ===================== BẢNG GỬI NGHIỆM THU =====================
// 1. Chụp ảnh bằng camera (tối đa 3 ảnh). Mỗi lần chụp xong lấy lại GPS ngay tại chỗ chụp
// 2. GPS phải trong 50 m quanh vị trí sự cố (server kiểm tra lại lần nữa)
// 3. Ghi chú (không bắt buộc) -> Gửi
class _BangNghiemThu extends StatefulWidget {
  final String taskId;
  final LatLng diemSuCo;
  const _BangNghiemThu({required this.taskId, required this.diemSuCo});

  @override
  State<_BangNghiemThu> createState() => _BangNghiemThuState();
}

class _BangNghiemThuState extends State<_BangNghiemThu> {
  final List<File> _anh = [];
  final _ghiChu = TextEditingController();
  Position? _viTri;
  bool _dangLayViTri = false;
  String? _loiViTri;
  bool _dangGui = false;
  bool _dangKiemAI = false; // [PHIÊN 22] AI trên máy đang kiểm lại ảnh sau sửa
  String? _loiGui;

  double? get _met =>
      _viTri == null ? null : soMet(LatLng(_viTri!.latitude, _viTri!.longitude), widget.diemSuCo);
  bool get _trongVung => _met != null && _met! <= kBanKinhNghiemThu;

  @override
  void initState() {
    super.initState();
    _layViTri();
  }

  @override
  void dispose() {
    _ghiChu.dispose();
    super.dispose();
  }

  Future<void> _layViTri() async {
    setState(() {
      _dangLayViTri = true;
      _loiViTri = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _loiViTri = 'GPS đang tắt. Hãy bật định vị để gửi nghiệm thu';
        return;
      }
      var quyen = await Geolocator.checkPermission();
      if (quyen == LocationPermission.denied) quyen = await Geolocator.requestPermission();
      if (quyen == LocationPermission.denied || quyen == LocationPermission.deniedForever) {
        _loiViTri = 'Chưa cấp quyền vị trí cho CityScan';
        return;
      }
      // [PHIÊN 23] Ảnh nghiệm thu cần vị trí mới, chính xác: chờ GPS tối đa 30 giây, không dùng vị trí cũ
      _viTri = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 30),
        ),
      );
    } catch (_) {
      _loiViTri = 'Không lấy được GPS, thử lại';
    } finally {
      if (mounted) setState(() => _dangLayViTri = false);
    }
  }

  // Chỉ chụp bằng camera: ảnh nghiệm thu phải chụp tại hiện trường, không chọn ảnh cũ trong máy
  Future<void> _chup() async {
    final anh = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 85,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (anh == null || !mounted) return;
    setState(() {
      _anh.add(File(anh.path));
      _loiGui = null;
    });
    _layViTri(); // vị trí ngay lúc vừa chụp
  }

  Future<void> _gui() async {
    if (_viTri == null || _anh.isEmpty) return;
    setState(() {
      _dangGui = true;
      _dangKiemAI = true;
      _loiGui = null;
    });
    // [PHIÊN 22] AI chạy trên điện thoại kiểm lại ảnh đầu tiên (còn thấy sự cố thì gắn cờ cho
    // người nghiệm thu). Máy không chạy được model thì vẫn gửi, kiểm duyệt viên tự so ảnh
    final ketQuaAI = await AiTrenMay.phanTich(_anh.first.path);
    if (!mounted) return;
    setState(() => _dangKiemAI = false);
    final kq = await ApiService.completeTask(
      widget.taskId,
      imagePaths: _anh.map((f) => f.path).toList(),
      latitude: _viTri!.latitude,
      longitude: _viTri!.longitude,
      accuracy: _viTri!.accuracy,
      note: _ghiChu.text.trim(),
      aiResult: ketQuaAI,
    );
    if (!mounted) return;
    setState(() => _dangGui = false);
    if (kq['success'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => _loiGui = kq['message']?.toString() ?? 'Gửi thất bại');
  }

  Widget _buoc(int so, String ten, bool xong, Widget noiDung) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: Nhip.vua,
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: xong ? AppColors.tot : AppColors.nhua,
            borderRadius: BorderRadius.circular(9),
          ),
          child: xong
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
              : Text(
                  '$so',
                  style: const TextStyle(color: AppColors.vang, fontWeight: FontWeight.w800),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ten, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 8),
              noiDung,
            ],
          ),
        ),
      ],
    ),
  );

  Widget _oAnh() {
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < _anh.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(
                      _anh[i],
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: _dangGui ? null : () => setState(() => _anh.removeAt(i)),
                      child: const CircleAvatar(
                        radius: 12,
                        backgroundColor: Color(0xCC1C2630),
                        child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_anh.length < 3)
            GestureDetector(
              onTap: _dangGui ? null : _chup,
              child: VienNetDut(
                mau: AppColors.xanh,
                chay: _anh.isEmpty,
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_camera_rounded, color: AppColors.xanh, size: 28),
                      const SizedBox(height: 4),
                      Text(
                        _anh.isEmpty ? 'Chụp ảnh' : 'Chụp thêm',
                        style: const TextStyle(
                          color: AppColors.xanh,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _oViTri() {
    if (_dangLayViTri) {
      return const Row(
        children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 10),
          Text('Đang xác định vị trí...'),
        ],
      );
    }
    if (_loiViTri != null) {
      return KhungThongBao(
        loai: LoaiThongBao.loi,
        tieuDe: _loiViTri,
        hanhDong: [TextButton(onPressed: _layViTri, child: const Text('Thử lại'))],
      );
    }
    final met = _met?.round();
    final doChinhXac = _viTri?.accuracy.round();
    return KhungThongBao(
      loai: _trongVung ? LoaiThongBao.thanhCong : LoaiThongBao.canhBao,
      icon: _trongVung ? Icons.gps_fixed_rounded : Icons.wrong_location_rounded,
      tieuDe: _trongVung ? 'Đúng hiện trường: cách $met m' : 'Bạn đang cách sự cố $met m',
      noiDung: _trongVung
          ? 'Trong phạm vi ${kBanKinhNghiemThu.round()} m cho phép'
                '${doChinhXac != null ? ' (sai số GPS khoảng $doChinhXac m)' : ''}.'
          : 'Hãy tới gần hơn (trong ${kBanKinhNghiemThu.round()} m) rồi chụp lại để gửi nghiệm thu.',
      hanhDong: [
        TextButton.icon(
          onPressed: _layViTri,
          icon: const Icon(Icons.my_location_rounded, size: 18),
          label: const Text('Lấy lại vị trí'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final coTheGui = !_dangGui && _anh.isNotEmpty && _trongVung && !_dangLayViTri;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          children: [
            const Text(
              'Báo đã sửa xong',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            const SizedBox(height: 2),
            const Text(
              'Chụp ảnh ngay tại chỗ sau khi sửa. Kiểm duyệt viên sẽ so với ảnh người dân đã chụp.',
              style: TextStyle(color: AppColors.chu2, fontSize: 13),
            ),
            const SizedBox(height: 16),
            _buoc(1, 'Chụp ảnh sau khi sửa (1–3 ảnh)', _anh.isNotEmpty, _oAnh()),
            _buoc(2, 'Xác nhận đang ở hiện trường', _trongVung, _oViTri()),
            _buoc(
              3,
              'Ghi chú (không bắt buộc)',
              _ghiChu.text.trim().isNotEmpty,
              TextField(
                controller: _ghiChu,
                maxLines: 2,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'VD: Đã vá bằng bê tông nhựa nóng, dọn sạch mặt đường',
                ),
              ),
            ),
            if (_loiGui != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KhungThongBao(
                  loai: LoaiThongBao.loi,
                  tieuDe: 'Chưa gửi được',
                  noiDung: _loiGui,
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _dangGui ? null : () => Navigator.pop(context, false),
                    child: const Text('Để sau'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: coTheGui ? _gui : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.tot,
                      foregroundColor: Colors.white,
                    ),
                    icon: _dangGui
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      _dangKiemAI
                          ? 'AI đang kiểm tra ảnh...'
                          : _dangGui
                              ? 'Đang gửi...'
                              : 'Gửi nghiệm thu',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
