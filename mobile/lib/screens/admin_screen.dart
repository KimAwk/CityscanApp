import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import 'admin_users_screen.dart';
import 'incident_detail_screen.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../theme/app_motion.dart'; // [PHIÊN 16]

// Tab "Duyệt" của admin: duyệt theo SỰ CỐ
// Tab 1: sự cố chờ duyệt (backend đã sắp theo ưu tiên)
// Tab 2: sự cố đã duyệt, đang chờ xử lý
// [PHIÊN 13B] Tìm theo địa chỉ (gõ không dấu được), lọc loại + mức, sắp xếp,
//             hiện "đã chờ bao lâu" đổi màu theo độ gấp
class AdminScreen extends StatefulWidget {
  final String? locMucBanDau; // VD: 'danger' khi bấm ô "Nguy hiểm đang mở" ở Tổng quan
  final int tabBanDau;        // 0 = Chờ duyệt, 1 = Đang chờ xử lý
  const AdminScreen({super.key, this.locMucBanDau, this.tabBanDau = 0});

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
    });
    final ketQua = await Future.wait([
      ApiService.getAdminIncidents('pending'),
      ApiService.getAdminIncidents('approved'),
    ]);
    if (!mounted) return;

    if (ketQua[0] == null || ketQua[1] == null) {
      hienThongBaoNhanh(context, 'Không tải được danh sách, thử lại sau', loai: LoaiThongBao.loi);
    }
    setState(() {
      _choDuyet = ketQua[0] ?? [];
      _dangXuLy = ketQua[1] ?? [];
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
  DateTime? _moc(dynamic s, bool laTabXuLy) {
    final iso = (laTabXuLy ? s['reviewed_at'] : null) ?? s['created_at'];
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

    return DefaultTabController(
      length: 2,
      initialIndex: widget.tabBanDau,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Duyệt sự cố'),
          actions: [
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
            tabs: [
              Tab(text: 'Chờ duyệt${_dem(_choDuyet, choDuyet)}'),
              Tab(text: 'Đang chờ xử lý${_dem(_dangXuLy, dangXuLy)}'),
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
                  _danhSach(_dangXuLy, dangXuLy, true, 'Không có sự cố đang chờ xử lý'),
                ],
              ),
            ),
          ],
        ),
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
                key: ValueKey('${laTabXuLy}_${ds[i]['id']}'),
                child: NhanNhun(child: _theSuCo(ds[i], laTabXuLy)),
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
    final coBaoMoi = s['status'] == 'approved' && soMoi > 0;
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
                                laTabXuLy ? 'Chờ xử lý ${cho.key}' : 'Chờ ${cho.key}',
                                cho.value),
                          if (coBaoMoi)
                            _nhan(Icons.fiber_new, '$soMoi báo cáo mới', AppColors.xanh),
                          // [PHIÊN 14B] Sự cố AI tự duyệt (quản trị viên vẫn mở ra kiểm tra lại được)
                          if (s['auto_approved'] == true)
                            _nhan(Icons.auto_awesome_rounded, 'AI tự duyệt', AppColors.ngoc),
                        ],
                      ),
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
}