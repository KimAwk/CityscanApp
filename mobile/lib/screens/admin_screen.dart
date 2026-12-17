import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import 'admin_users_screen.dart';
import 'appeal_review_screen.dart'; // [PHIÊN 25]
import 'incident_detail_screen.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/notification_bell.dart'; // [PHIÊN 21]
import '../widgets/xu_ly_widgets.dart'; // [PHIÊN 21]

// Tab "Duyệt" của admin: duyệt theo SỰ CỐ
// Tab 1: sự cố chờ duyệt (backend đã sắp theo ưu tiên)
// Tab 2: sự cố đã duyệt, đang chờ xử lý
// [PHIÊN 13B] Tìm theo địa chỉ (gõ không dấu được), lọc loại + mức, sắp xếp,
//             hiện "đã chờ bao lâu" đổi màu theo độ gấp
// [PHIÊN 21] 3 tab theo luồng: Chờ duyệt · Chờ nghiệm thu (so ảnh trước / sau) · Đang xử lý
//            (chờ nhận + nhân viên đang làm, kèm hạn xử lý). Nút Quản lý tài khoản chỉ cho Ban quản lý
class AdminScreen extends StatefulWidget {
  final String? locMucBanDau; // VD: 'danger' khi bấm ô "Nguy hiểm đang mở" ở Tổng quan
  final int tabBanDau;        // 0 = Chờ duyệt, 1 = Chờ nghiệm thu, 2 = Đang xử lý
  final bool laBanQuanLy;
  const AdminScreen({super.key, this.locMucBanDau, this.tabBanDau = 0, this.laBanQuanLy = false});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  static const Map<String, String> _cachSapXep = {
    'uu_tien': 'Ưu tiên',
    'cho_lau': 'Chờ lâu nhất',
    'moi_nhat': 'Mới nhất',
    'nhieu_nguoi': 'Nhiều người báo',
  };

  List<dynamic>? _choDuyet; // null = đang tải
  List<dynamic>? _dangXuLy;
  List<dynamic>? _choNghiemThu; // [PHIÊN 21]
  List<dynamic>? _kiemTraLai; // [PHIÊN 25] yêu cầu kiểm tra lại đang chờ mình xem

  final _timController = TextEditingController();
  String _tuKhoa = '';
  String? _locLoai; // null = tất cả loại
  String? _locMuc;  // null = tất cả mức
  String _sapXep = 'uu_tien';

  @override
  void initState() {
    super.initState();
    _locMuc = widget.locMucBanDau;
    _taiLai();
  }

  @override
  void dispose() {
    _timController.dispose();
    super.dispose();
  }

  // Tải cả 2 tab cùng lúc
  Future<void> _taiLai() async {
    setState(() {
      _choDuyet = null;
      _dangXuLy = null;
      _choNghiemThu = null;
      _kiemTraLai = null;
    });
    final ketQua = await Future.wait([
      ApiService.getAdminIncidents('pending'),
      ApiService.getAdminIncidents('approved'),
      ApiService.getAdminIncidents('verify'),
      ApiService.getAppeals(), // [PHIÊN 25]
    ]);
    if (!mounted) return;

    if (ketQua.any((k) => k == null)) {
      hienThongBaoNhanh(context, 'Không tải được danh sách, thử lại sau', loai: LoaiThongBao.loi);
    }
    setState(() {
      _choDuyet = ketQua[0] ?? [];
      _dangXuLy = ketQua[1] ?? [];
      _choNghiemThu = ketQua[2] ?? [];
      _kiemTraLai = ketQua[3] ?? [];
    });
  }

  // Mở chi tiết, quay lại thì tải lại danh sách (vì có thể vừa duyệt/từ chối)
  Future<void> _moChiTiet(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => IncidentDetailScreen(incidentId: id)),
    );
    if (mounted) _taiLai();
  }

  // ================= [PHIÊN 13B] TÌM, LỌC, SẮP XẾP =================

  bool get _dangLoc => _tuKhoa.trim().isNotEmpty || _locLoai != null || _locMuc != null;

  void _xoaLoc() {
    _timController.clear();
    setState(() {
      _tuKhoa = '';
      _locLoai = null;
      _locMuc = null;
    });
  }

  // Bỏ dấu tiếng Việt để gõ "quang ham" vẫn tìm ra "Quảng Hàm"
  static String _boDau(String s) {
    const nhom = {
      'a': 'àáạảãâầấậẩẫăằắặẳẵ',
      'e': 'èéẹẻẽêềếệểễ',
      'i': 'ìíịỉĩ',
      'o': 'òóọỏõôồốộổỗơờớợởỡ',
      'u': 'ùúụủũưừứựửữ',
      'y': 'ỳýỵỷỹ',
      'd': 'đ',
    };
    var kq = s.toLowerCase();
    nhom.forEach((goc, coDau) {
      for (final c in coDau.split('')) {
        kq = kq.replaceAll(c, goc);
      }
    });
    return kq;
  }

  // Mốc tính "đã chờ": tab Chờ duyệt tính từ lúc có sự cố, tab Đang xử lý tính từ lúc được duyệt
  // [PHIÊN 21] tab Chờ nghiệm thu tính từ lúc nhân viên gửi ảnh
  DateTime? _moc(dynamic s, bool laTabXuLy) {
    final iso = s['status'] == 'pending_verification'
        ? (s['completion']?['submitted_at'] ?? s['created_at'])
        : (laTabXuLy ? (s['approved_at'] ?? s['reviewed_at']) : null) ?? s['created_at'];
    return DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
  }

  List<dynamic> _loc(List<dynamic>? ds, bool laTabXuLy) {
    if (ds == null) return [];
    final tu = _boDau(_tuKhoa.trim());

    final kq = ds.where((s) {
      if (_locLoai != null && s['category_code'] != _locLoai) return false;
      if (_locMuc != null && (s['severity'] ?? s['ai_severity']) != _locMuc) return false;
      if (tu.isNotEmpty) {
        final chu = _boDau(
            '${s['address_text'] ?? ''} ${kCategoryNames[s['category_code']] ?? ''}');
        if (!chu.contains(tu)) return false;
      }
      return true;
    }).toList();

    final xa = DateTime(2000);
    switch (_sapXep) {
      case 'cho_lau':
        kq.sort((a, b) => (_moc(a, laTabXuLy) ?? xa).compareTo(_moc(b, laTabXuLy) ?? xa));
        break;
      case 'moi_nhat':
        kq.sort((a, b) => (_moc(b, laTabXuLy) ?? xa).compareTo(_moc(a, laTabXuLy) ?? xa));
        break;
      case 'nhieu_nguoi':
        kq.sort((a, b) =>
            ((b['report_count'] ?? 0) as num).compareTo((a['report_count'] ?? 0) as num));
        break;
      default:
        break; // "Ưu tiên": giữ thứ tự backend đã sắp (mức nặng -> nhiều người báo -> cũ hơn)
    }
    return kq;
  }

  // "3 giờ" + màu: dưới 6 giờ xám, 6-24 giờ cam, quá 1 ngày đỏ (cần xử lý gấp)
  MapEntry<String, Color> _daCho(DateTime? t) {
    if (t == null) return const MapEntry('', AppColors.chu3);
    var phut = DateTime.now().difference(t).inMinutes;
    if (phut < 0) phut = 0;
    final chu = phut < 60
        ? '$phut phút'
        : phut < 1440
            ? '${phut ~/ 60} giờ'
            : '${phut ~/ 1440} ngày';
    final Color mau = phut >= 1440
        ? AppColors.nguy
        : phut >= 360
            ? AppColors.cam
            : AppColors.chu2;
    return MapEntry(chu, mau);
  }

  // ================= GIAO DIỆN =================

  // Nút chọn loại sự cố (bấm mở menu)
  Widget _nutChonLoai() => PopupMenuButton<String>(
        tooltip: 'Lọc theo loại',
        onSelected: (v) => setState(() => _locLoai = v == 'tat_ca' ? null : v),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'tat_ca', child: Text('Tất cả loại')),
          ...kCategoryNames.entries.map((e) => PopupMenuItem(
                value: e.key,
                child: Row(
                  children: [
                    Icon(kCategoryIcons[e.key] ?? Icons.report, size: 18),
                    const SizedBox(width: 8),
                    Text(e.value),
                  ],
                ),
              )),
        ],
        child: Chip(
          avatar: Icon(
            _locLoai == null ? Icons.category_outlined : kCategoryIcons[_locLoai],
            size: 18,
          ),
          label: Text(_locLoai == null ? 'Loại: tất cả' : kCategoryNames[_locLoai]!),
          backgroundColor: _locLoai == null ? null : AppColors.xanhNhat,
          side: BorderSide(color: _locLoai == null ? AppColors.vien : AppColors.xanh),
        ),
      );

  // Nút chọn cách sắp xếp (bấm mở menu)
  Widget _nutSapXep() => PopupMenuButton<String>(
        tooltip: 'Sắp xếp',
        onSelected: (v) => setState(() => _sapXep = v),
        itemBuilder: (_) => _cachSapXep.entries
            .map((e) => CheckedPopupMenuItem(
                  value: e.key,
                  checked: _sapXep == e.key,
                  child: Text(e.value),
                ))
            .toList(),
        child: Chip(
          avatar: const Icon(Icons.sort, size: 18),
          label: Text(_cachSapXep[_sapXep]!),
        ),
      );

  // Thanh tìm kiếm + bộ lọc phía trên danh sách
  Widget _thanhLoc() {
    return Container(
      color: AppColors.nen,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
      child: Column(
        children: [
          TextField(
            controller: _timController,
            onChanged: (v) => setState(() => _tuKhoa = v),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tìm theo địa chỉ hoặc loại (gõ không dấu được)',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _tuKhoa.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _timController.clear();
                        setState(() => _tuKhoa = '');
                      },
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _nutChonLoai(),
                const SizedBox(width: 6),
                // Lọc mức: bấm lại chip đang chọn thì bỏ lọc
                ...kSeverityLevels.reversed.map((m) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        avatar: CircleAvatar(backgroundColor: kSeverityColors[m], radius: 6),
                        showCheckmark: false,
                        label: Text(kSeverityNames[m]!),
                        selected: _locMuc == m,
                        onSelected: (chon) => setState(() => _locMuc = chon ? m : null),
                      ),
                    )),
                _nutSapXep(),
                if (_dangLoc)
                  TextButton.icon(
                    onPressed: _xoaLoc,
                    icon: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text('Xóa lọc'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // "(3)" hoặc "(3/10)" khi đang lọc
  String _dem(List<dynamic>? goc, List<dynamic> daLoc) {
    if (goc == null || goc.isEmpty) return '';
    return _dangLoc ? ' (${daLoc.length}/${goc.length})' : ' (${goc.length})';
  }

  @override
  Widget build(BuildContext context) {
    final choDuyet = _loc(_choDuyet, false);
    final dangXuLy = _loc(_dangXuLy, true);
    final choNghiemThu = _loc(_choNghiemThu, true);

    return DefaultTabController(
      length: 4,
      initialIndex: widget.tabBanDau.clamp(0, 3),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Duyệt và nghiệm thu'),
          actions: [
            const NotificationBell(), // [PHIÊN 21]
            if (widget.laBanQuanLy)
              IconButton(
                icon: const Icon(Icons.manage_accounts),
                tooltip: 'Quản lý tài khoản',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminUsersScreen()),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
              onPressed: _taiLai,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Chờ duyệt${_dem(_choDuyet, choDuyet)}'),
              Tab(text: 'Chờ nghiệm thu${_dem(_choNghiemThu, choNghiemThu)}'),
              Tab(text: 'Đang xử lý${_dem(_dangXuLy, dangXuLy)}'),
              Tab(text: 'Kiểm tra lại${_kiemTraLai == null || _kiemTraLai!.isEmpty ? '' : ' (${_kiemTraLai!.length})'}'),
            ],
          ),
        ),
        body: Column(
          children: [
            _thanhLoc(),
            Expanded(
              child: TabBarView(
                children: [
                  _danhSach(_choDuyet, choDuyet, false, 'Không có sự cố chờ duyệt'),
                  _danhSach(_choNghiemThu, choNghiemThu, true, 'Không có việc chờ nghiệm thu'),
                  _danhSach(_dangXuLy, dangXuLy, true, 'Không có sự cố đang chờ xử lý'),
                  _dsKiemTraLai(), // [PHIÊN 25]
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // [PHIÊN 25] Tab "Kiểm tra lại": người dân bị khóa quyền gửi báo cáo yêu cầu xem lại vi phạm.
  // Kiểm duyệt viên chỉ thấy yêu cầu lần 1 và không phải vi phạm do mình ghi; lần 2 lên Ban quản lý
  Widget _dsKiemTraLai() {
    final ds = _kiemTraLai;
    if (ds == null) return const DanhSachXuong();
    return RefreshIndicator(
      onRefresh: _taiLai,
      child: ds.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(32),
              children: const [
                SizedBox(height: 40),
                Center(child: OBieuTuong(Icons.gavel_rounded, AppColors.tot, size: 60)),
                SizedBox(height: 14),
                Text(
                  'Không có yêu cầu kiểm tra lại',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 6),
                Text(
                  'Người dân bị khóa quyền gửi báo cáo được yêu cầu xem lại tối đa 2 lần. '
                  'Vi phạm do bạn ghi sẽ do người khác xem.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.chu2),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              itemCount: ds.length,
              itemBuilder: (_, i) {
                final a = Map<String, dynamic>.from(ds[i] as Map);
                final u = a['user'] as Map?;
                final soViPham = ((a['violations'] as List?) ?? []).length;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                    title: Text('${u?['name'] ?? 'Người dân'}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Lần ${a['attempt']}/2 · $soViPham vi phạm'
                        '${a['level'] == 'manager' ? ' · chuyển Ban quản lý' : ''}\n${a['message'] ?? ''}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.4),
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final xong = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => AppealReviewScreen(appeal: a)),
                      );
                      if (xong == true && mounted) _taiLai();
                    },
                  ),
                );
              },
            ),
    );
  }

  Widget _danhSach(List<dynamic>? goc, List<dynamic> ds, bool laTabXuLy, String khiTrong) {
    if (goc == null) return const DanhSachXuong(); // [PHIÊN 16] khung xương lúc đang tải

    // Kéo xuống để tải lại
    return RefreshIndicator(
      onRefresh: _taiLai,
      child: ds.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(32),
              children: [
                const SizedBox(height: 40),
                Center(
                  child: OBieuTuong(
                    goc.isEmpty ? Icons.task_alt_rounded : Icons.filter_alt_off_rounded,
                    goc.isEmpty ? AppColors.tot : AppColors.chu2,
                    size: 60,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  goc.isEmpty ? khiTrong : 'Không có sự cố khớp bộ lọc',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                if (goc.isNotEmpty)
                  Center(
                    child: TextButton(onPressed: _xoaLoc, child: const Text('Xóa lọc')),
                  ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
              itemCount: ds.length,
              // [PHIÊN 16] Thẻ hiện lần lượt, bấm có nhún
              itemBuilder: (_, i) => XuatHien.thuTu(
                i,
                key: ValueKey('${laTabXuLy}_${ds[i]['status']}_${ds[i]['id']}'),
                child: NhanNhun(
                  child: ds[i]['status'] == 'pending_verification'
                      ? _theNghiemThu(ds[i])
                      : _theSuCo(ds[i], laTabXuLy),
                ),
              ),
            ),
    );
  }

  // Nhãn nhỏ: biểu tượng + chữ cùng màu
  Widget _nhan(IconData icon, String chu, Color mau) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: mau),
          const SizedBox(width: 3),
          Text(chu,
              style: TextStyle(fontSize: 12, color: mau, fontWeight: FontWeight.w600)),
        ],
      );

  // 1 thẻ sự cố: dải màu mức độ, ảnh, loại, mức, địa chỉ, số người báo, đã chờ bao lâu
  Widget _theSuCo(dynamic s, bool laTabXuLy) {
    final imageUrl = s['image_url'] != null ? AppConfig.imageUrl(s['image_url']) : null;
    final int soMoi = s['pending_count'] ?? 0;
    final coBaoMoi = s['status'] != 'pending_review' && soMoi > 0; // [PHIÊN 21] cả sự cố đang xử lý
    final String diaChi = s['address_text'] ?? '';
    final mauMuc = kSeverityColors[s['severity'] ?? s['ai_severity']] ?? AppColors.chu3;
    final cho = _daCho(_moc(s, laTabXuLy));

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _moChiTiet(s['id']),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: mauMuc), // dải màu mức độ bên trái
              Padding(
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: imageUrl == null
                        ? Container(
                            color: AppColors.vien,
                            child: const Icon(Icons.image_not_supported),
                          )
                        : Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            cacheWidth: 300, // ảnh gốc rất lớn, chỉ giải mã cỡ nhỏ
                            loadingBuilder: (c, child, tienDo) => tienDo == null
                                ? child
                                : Container(color: AppColors.vien),
                            errorBuilder: (c, e, st) => Container(
                              color: AppColors.vien,
                              child: const Icon(Icons.broken_image),
                            ),
                          ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(kCategoryIcons[s['category_code']] ?? Icons.report, size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              kCategoryNames[s['category_code']] ?? s['category_code'],
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                          SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                        ],
                      ),
                      if (diaChi.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.location_on_outlined,
                                  size: 14, color: AppColors.chu3),
                              const SizedBox(width: 2),
                              Expanded(
                                child: Text(diaChi,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          _nhan(Icons.people_outline, '${s['report_count']} người báo',
                              AppColors.chu2),
                          if (cho.key.isNotEmpty)
                            _nhan(Icons.schedule,
                                laTabXuLy ? 'Đã duyệt ${cho.key}' : 'Chờ ${cho.key}',
                                laTabXuLy ? AppColors.chu2 : cho.value),
                          if (coBaoMoi)
                            _nhan(Icons.fiber_new, '$soMoi báo cáo mới', AppColors.xanh),
                          // [PHIÊN 14B] Sự cố AI tự duyệt (kiểm duyệt viên vẫn mở ra kiểm tra lại được)
                          if (s['auto_approved'] == true)
                            _nhan(Icons.auto_awesome_rounded, 'AI tự duyệt', AppColors.ngoc),
                        ],
                      ),
                      // [PHIÊN 21] Tab Đang xử lý: ai đang giữ việc + hạn xử lý
                      if (laTabXuLy) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            s['assignee'] == null
                                ? const NhanTrangThai('Chờ nhân viên nhận', AppColors.xanh,
                                    icon: Icons.assignment_outlined)
                                : NhanTrangThai('${s['assignee']['name']} đang xử lý',
                                    const Color(0xFFB86E00),
                                    icon: Icons.engineering_rounded),
                            HanXuLyChip(deadlineAt: s['deadline_at'], overdue: s['overdue'] == true),
                            if (((s['return_count'] as num?) ?? 0) > 0)
                              NhanTrangThai('Làm lại ${s['return_count']} lần', AppColors.nguy,
                                  icon: Icons.replay_rounded),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // [PHIÊN 21] Thẻ chờ nghiệm thu: ảnh trước / sau cạnh nhau, AI kiểm lại, khoảng cách GPS
  Widget _theNghiemThu(dynamic s) {
    final c = Map<String, dynamic>.from(s['completion'] ?? {});
    final cho = _daCho(_moc(s, true));
    final aiConThay = c['ai_status'] == 'still_detected';
    final String diaChi = s['address_text'] ?? '';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        side: BorderSide(
          color: aiConThay ? AppColors.cam.withValues(alpha: 0.6) : AppColors.vien,
          width: aiConThay ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => _moChiTiet(s['id']),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(kCategoryIcons[s['category_code']] ?? Icons.report, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      kCategoryNames[s['category_code']] ?? s['category_code'],
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                  SeverityChip(severity: s['severity'], aiSeverity: s['ai_severity']),
                ],
              ),
              if (diaChi.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(diaChi,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.chu2)),
                ),
              const SizedBox(height: 10),
              SizedBox(
                height: 104,
                child: Row(
                  children: [
                    Expanded(child: _anhNho(s['image_url'], 'TRƯỚC', false)),
                    const SizedBox(width: 10, child: VachKeDuong(doc: true, day: 3, dai: 9, cach: 6)),
                    Expanded(child: _anhNho(c['image_url'], 'SAU', true)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AiKiemLaiNhan(aiStatus: c['ai_status'], confidence: c['ai_confidence']),
                  if (c['distance_m'] != null)
                    NhanTrangThai('Cách ${(c['distance_m'] as num).round()} m', AppColors.tot,
                        icon: Icons.gps_fixed_rounded),
                  if (s['assignee'] != null)
                    NhanTrangThai('${s['assignee']['name']}', const Color(0xFFB86E00),
                        icon: Icons.engineering_rounded),
                  if (cho.key.isNotEmpty)
                    NhanTrangThai('Chờ ${cho.key}', cho.value, icon: Icons.schedule),
                  if (((s['return_count'] as num?) ?? 0) > 0)
                    NhanTrangThai('Lần ${(s['return_count'] as num) + 1}', AppColors.nguy,
                        icon: Icons.replay_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _anhNho(dynamic duongDan, String nhan, bool sau) => Stack(
    fit: StackFit.expand,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: duongDan == null
            ? Container(color: AppColors.vien, child: const Icon(Icons.image_not_supported))
            : Image.network(
                AppConfig.imageUrl(duongDan),
                fit: BoxFit.cover,
                cacheWidth: 400,
                errorBuilder: (_, _, _) =>
                    Container(color: AppColors.vien, child: const Icon(Icons.broken_image)),
              ),
      ),
      Positioned(
        left: 6,
        top: 6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: sau ? AppColors.vang : AppColors.nhua.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            nhan,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: sau ? AppColors.nhua : Colors.white,
            ),
          ),
        ),
      ),
    ],
  );
}