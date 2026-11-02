import 'package:flutter/material.dart';
import '../app_constants.dart'; // [PHIÊN 14] tên, màu, icon của 3 quyền
import '../app_navigator.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../theme/app_motion.dart'; // [PHIÊN 16]

// Admin xem danh sách tài khoản và cấp / bỏ quyền admin
// [PHIÊN 13D] Thêm: thống kê báo cáo từng người, nhãn "Nghi spam", khóa / mở khóa,
//             tìm kiếm (gõ không dấu được) + lọc
// [PHIÊN 14] 3 quyền: Người dùng · Quản trị viên · Ban quản lý
//   - Quản trị viên chỉ đổi qua lại Người dùng <-> Quản trị viên, không đụng tới Ban quản lý
//   - Ban quản lý đổi được mọi quyền (server kiểm tra lại, app chỉ ẩn bớt lựa chọn)
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  // Nghi spam: bị từ chối ít nhất 3 báo cáo VÀ chiếm từ 50% số báo cáo đã được xét
  static const int _nguongSoTuChoi = 3;
  static const double _nguongTiLe = 0.5;
  static const List<String> _lyDoGoiY = [
    'Gửi ảnh rác nhiều lần',
    'Báo cáo sai sự thật',
    'Gửi spam liên tục',
  ];
  static const Map<String, String> _cacBoLoc = {
    'tat_ca': 'Tất cả',
    'quan_tri': 'Quản trị', // [PHIÊN 14] Quản trị viên + Ban quản lý
    'bi_khoa': 'Bị khóa',
    'nghi_spam': 'Nghi spam',
  };

  List<dynamic> _users = [];
  bool _loading = true;
  bool _loi = false;
  String? _myId;
  String? _myRole; // [PHIÊN 14] quyền của người đang dùng màn này

  final _timController = TextEditingController();
  String _tuKhoa = '';
  String _boLoc = 'tat_ca';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _timController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _loi = false;
    });
    final me = await AuthStorage.getUser();
    final users = await ApiService.getUsers();
    if (!mounted) return;
    setState(() {
      _myId = me?['id']?.toString();
      _myRole = me?['role']?.toString();
      _users = users ?? [];
      _loi = users == null;
      _loading = false;
    });
  }

  // [PHIÊN 16] Thanh thông báo chung
  void _bao(String noiDung, {bool ok = true}) {
    hienThongBaoNhanh(context, noiDung, loai: ok ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
  }

  int _so(dynamic x) => (x as num?)?.toInt() ?? 0;

  String _ten(Map<String, dynamic> u) {
    final ten = (u['full_name'] ?? '').toString();
    return ten.isNotEmpty ? ten : (u['username'] ?? '').toString();
  }

  String _ngay(dynamic iso) {
    final t = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  bool _nghiSpam(Map<String, dynamic> u) =>
      _so(u['report_rejected']) >= _nguongSoTuChoi &&
      ((u['reject_rate'] ?? 0) as num) >= _nguongTiLe;

  // Bỏ dấu tiếng Việt để gõ "cuong" vẫn tìm ra "Cường"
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

  List<Map<String, dynamic>> get _dsLoc {
    final tu = _boDau(_tuKhoa.trim());
    return _users.map((u) => Map<String, dynamic>.from(u)).where((u) {
      if (_boLoc == 'quan_tri' && !laNhanSu(u['role']?.toString())) return false;
      if (_boLoc == 'bi_khoa' && u['is_locked'] != true) return false;
      if (_boLoc == 'nghi_spam' && !_nghiSpam(u)) return false;
      if (tu.isEmpty) return true;
      return _boDau('${u['full_name'] ?? ''} ${u['username'] ?? ''}').contains(tu);
    }).toList();
  }

  // ---------- [PHIÊN 14] Đổi quyền: 3 cấp ----------

  // Hệ quả của từng quyền, hiện trong hộp xác nhận
  static const Map<String, String> _moTaQuyen = {
    'manager': 'có toàn quyền quản trị, xem Dashboard điều hành và cấp quyền Ban quản lý.',
    'admin': 'được duyệt sự cố và quản lý tài khoản người dùng.',
    'user': 'trở thành tài khoản thường, không vào được màn quản trị.',
  };

  String _role(Map<String, dynamic> u) => (u['role'] ?? 'user').toString();

  // Các quyền mà người đang dùng màn này được phép đổi cho tài khoản u
  List<String> _quyenDoiDuoc(Map<String, dynamic> u) {
    final hienTai = _role(u);
    final toiLaBanQuanLy = _myRole == 'manager';
    if (!toiLaBanQuanLy && hienTai == 'manager') return []; // admin không đụng tới Ban quản lý
    final cacQuyen = toiLaBanQuanLy ? kRoleLevels.reversed : const ['admin', 'user'];
    return cacQuyen.where((r) => r != hienTai).toList();
  }

  // "Nâng lên Ban quản lý" / "Hạ xuống Quản trị viên" / "Chuyển về Người dùng"
  String _nhanDoiQuyen(String hienTai, String moi) {
    if (moi == 'user') return 'Chuyển về ${kRoleNames['user']}';
    final nang = kRoleLevels.indexOf(moi) > kRoleLevels.indexOf(hienTai);
    return '${nang ? 'Nâng lên' : 'Hạ xuống'} ${kRoleNames[moi]}';
  }

  Future<void> _doiQuyen(Map<String, dynamic> user, String roleMoi) async {
    final laChinhMinh = user['_id'].toString() == _myId;
    final hienTai = _role(user);

    // Hỏi lại trước khi đổi quyền
    final dongY = await hienHopThoai<bool>(
      context,
      loai: laChinhMinh ? LoaiThongBao.canhBao : LoaiThongBao.thongTin,
      icon: Icons.manage_accounts_rounded,
      tieuDe: '${_nhanDoiQuyen(hienTai, roleMoi)}?',
      noiDung: laChinhMinh
          ? 'Đây là tài khoản của bạn. Sau khi đổi, bạn sẽ ${_moTaQuyen[roleMoi]}'
          : '${_ten(user)} (${user['username']}) sẽ ${_moTaQuyen[roleMoi]}',
      nut: const [
        NutHopThoai('Đồng ý', true, chinh: true, icon: Icons.check_rounded),
        NutHopThoai('Hủy', false),
      ],
    );
    if (dongY != true || !mounted) return;

    final result = await ApiService.setUserRole(user['_id'].toString(), roleMoi);
    if (!mounted) return;
    _bao(result['message'], ok: result['success'] == true);

    if (result['success'] == true) {
      if (laChinhMinh) {
        // Tự đổi quyền của mình: mở lại màn chính đúng với quyền mới
        final me = await AuthStorage.getUser();
        if (me != null) {
          me['role'] = roleMoi;
          await AuthStorage.saveUser(me);
          AppNavigator.openHome(me);
        }
        return;
      }
      _loadUsers();
    }
  }

  // ---------- [PHIÊN 13D] Khóa / mở khóa ----------
  Future<String?> _hoiLyDoKhoa(Map<String, dynamic> u) {
    final controller = TextEditingController();
    String? loi;

    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Khóa tài khoản ${_ten(u)}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Người này sẽ bị đăng xuất, không đăng nhập và không gửi báo cáo được nữa.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              // Bấm lý do gợi ý để điền nhanh
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _lyDoGoiY
                    .map((g) => ActionChip(
                          label: Text(g, style: const TextStyle(fontSize: 12)),
                          onPressed: () => setDialogState(() => controller.text = g),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Lý do khóa (người dùng sẽ thấy)',
                  errorText: loi,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.nguy,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final lyDo = controller.text.trim();
                if (lyDo.length < 5) {
                  setDialogState(() => loi = 'Ít nhất 5 ký tự');
                  return;
                }
                Navigator.pop(ctx, lyDo);
              },
              child: const Text('Khóa'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _khoaMoKhoa(Map<String, dynamic> u) async {
    final dangKhoa = u['is_locked'] == true;
    String lyDo = '';

    if (!dangKhoa) {
      final nhap = await _hoiLyDoKhoa(u);
      if (nhap == null) return;
      lyDo = nhap;
    } else {
      final dongY = await hienHopThoai<bool>(
        context,
        loai: LoaiThongBao.thanhCong,
        icon: Icons.lock_open_rounded,
        tieuDe: 'Mở khóa tài khoản?',
        noiDung: '${_ten(u)} sẽ đăng nhập và gửi báo cáo lại được. '
            'Số lần vi phạm được đếm lại từ 0.',
        nut: const [
          NutHopThoai('Mở khóa', true, chinh: true, icon: Icons.lock_open_rounded),
          NutHopThoai('Hủy', false),
        ],
      );
      if (dongY != true) return;
    }
    if (!mounted) return;

    final kq = await ApiService.setUserLock(u['_id'].toString(), !dangKhoa, lyDo);
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) _loadUsers();
  }

  // Bấm vào 1 tài khoản: menu thao tác
  void _moMenu(Map<String, dynamic> u) {
    final role = _role(u);
    final laChinhMinh = u['_id'].toString() == _myId;
    final biKhoa = u['is_locked'] == true;
    final cacQuyen = _quyenDoiDuoc(u);
    // Không tự khóa mình; muốn khóa nhân sự quản trị thì phải hạ quyền trước
    final khoaDuoc = !laChinhMinh && (!laNhanSu(role) || biKhoa);

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(_ten(u), style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('@${u['username']} · ${kRoleNames[role] ?? role}'),
            ),
            const Divider(height: 1),
            if (cacQuyen.isEmpty)
              const ListTile(
                enabled: false,
                leading: Icon(Icons.lock_outline),
                title: Text('Không đổi được quyền tài khoản này'),
                subtitle: Text('Chỉ Ban quản lý mới thay đổi được quyền Ban quản lý'),
              ),
            // [PHIÊN 14] Mỗi quyền đổi được là 1 dòng
            ...cacQuyen.map((r) {
              final canMoKhoa = biKhoa && laNhanSu(r); // tài khoản đang khóa không cấp quyền quản trị
              return ListTile(
                leading: Icon(kRoleIcons[r], color: canMoKhoa ? AppColors.chu3 : kRoleColors[r]),
                title: Text(_nhanDoiQuyen(role, r)),
                enabled: !canMoKhoa,
                subtitle: canMoKhoa ? const Text('Mở khóa trước khi cấp quyền quản trị') : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _doiQuyen(u, r);
                },
              );
            }),
            ListTile(
              leading: Icon(biKhoa ? Icons.lock_open : Icons.lock,
                  color: khoaDuoc ? (biKhoa ? AppColors.tot : AppColors.nguy) : AppColors.chu3),
              title: Text(biKhoa ? 'Mở khóa tài khoản' : 'Khóa tài khoản'),
              enabled: khoaDuoc,
              subtitle: laChinhMinh
                  ? const Text('Không thể tự khóa tài khoản của mình')
                  : (laNhanSu(role) && !biKhoa)
                      ? const Text('Hạ về Người dùng trước khi khóa')
                      : null,
              onTap: () {
                Navigator.pop(ctx);
                _khoaMoKhoa(u);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ================= GIAO DIỆN =================

  Widget _nhan(String chu, Color mau, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: mau.withAlpha(28),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: mau),
            const SizedBox(width: 3),
            Text(chu, style: TextStyle(fontSize: 11.5, color: mau, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Widget _thanhTimLoc() {
    final soBanQuanLy = _users.where((u) => u['role'] == 'manager').length; // [PHIÊN 14]
    final soAdmin = _users.where((u) => u['role'] == 'admin').length;
    final soKhoa = _users.where((u) => u['is_locked'] == true).length;
    final soSpam = _users.where((u) => _nghiSpam(Map<String, dynamic>.from(u))).length;

    return Container(
      color: AppColors.nen,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _timController,
            onChanged: (v) => setState(() => _tuKhoa = v),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tìm theo tên hoặc tên đăng nhập',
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
              children: _cacBoLoc.entries
                  .map((e) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _boLoc == e.key,
                          onSelected: (_) => setState(() => _boLoc = e.key),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Text(
            '${_users.length} tài khoản, $soBanQuanLy ban quản lý, $soAdmin quản trị viên, '
            '$soKhoa bị khóa, $soSpam nghi spam',
            style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _theNguoiDung(Map<String, dynamic> u) {
    final role = _role(u); // [PHIÊN 14]
    final mauQuyen = kRoleColors[role] ?? AppColors.chu2;
    final laChinhMinh = u['_id'].toString() == _myId;
    final biKhoa = u['is_locked'] == true;
    final nghiSpam = _nghiSpam(u);
    final ten = _ten(u);
    final avatar = (u['avatar_url'] ?? '').toString();
    final tiLe = u['reject_rate'];
    final lyDoKhoa = (u['locked_reason'] ?? '').toString();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      color: biKhoa ? AppColors.nen : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _moMenu(u),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: mauQuyen.withValues(alpha: 0.16),
                backgroundImage: avatar.isEmpty ? null : NetworkImage(AppConfig.imageUrl(avatar)),
                child: avatar.isEmpty
                    ? Text(ten.isEmpty ? '?' : ten[0].toUpperCase(),
                        style: TextStyle(color: mauQuyen, fontWeight: FontWeight.w800, fontSize: 18))
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            laChinhMinh ? '$ten (bạn)' : ten,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                        const Icon(Icons.more_vert, color: AppColors.chu3, size: 18),
                      ],
                    ),
                    Text('@${u['username']}',
                        style: const TextStyle(color: AppColors.chu3, fontSize: 12)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _nhan(kRoleNames[role] ?? role, mauQuyen,
                            kRoleIcons[role] ?? Icons.person),
                        if (biKhoa) _nhan('Đã khóa', AppColors.nguy, Icons.lock),
                        if (nghiSpam && !biKhoa)
                          _nhan('Nghi spam', AppColors.cam, Icons.report),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // [PHIÊN 14B] Số lần vi phạm: đủ 3 lần bị từ chối thì tự khóa
                    if (_so(u['reject_strikes']) > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          'Vi phạm ${_so(u['reject_strikes'])}/3 lần'
                          '${_so(u['reject_strikes']) >= 3 ? ', đã tự khóa' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _so(u['reject_strikes']) >= 2 ? AppColors.nguy : AppColors.cam,
                          ),
                        ),
                      ),
                    Text(
                      'Gửi ${_so(u['report_total'])}, duyệt ${_so(u['report_confirmed'])}, '
                      'từ chối ${_so(u['report_rejected'])}'
                      '${tiLe != null ? ' (${((tiLe as num) * 100).toStringAsFixed(0)}%)' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: nghiSpam ? AppColors.nguy : AppColors.chu,
                        fontWeight: nghiSpam ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    if (biKhoa && lyDoKhoa.isNotEmpty)
                      Text('Lý do khóa: $lyDoKhoa',
                          style: const TextStyle(fontSize: 12, color: AppColors.nguy)),
                    if (u['last_report_at'] != null)
                      Text('Gửi gần nhất: ${_ngay(u['last_report_at'])}',
                          style: const TextStyle(fontSize: 11, color: AppColors.chu3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ds = _dsLoc;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý tài khoản'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Tải lại', onPressed: _loadUsers),
        ],
      ),
      body: _loading
          ? const DanhSachXuong(anh: 48) // [PHIÊN 16]
          : _loi
              ? const Center(child: Text('Không tải được danh sách tài khoản'))
              : Column(
                  children: [
                    _thanhTimLoc(),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _loadUsers,
                        child: ds.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 100),
                                  Center(
                                    child: OBieuTuong(
                                        Icons.person_search_rounded, AppColors.chu2, size: 56),
                                  ),
                                  SizedBox(height: 12),
                                  Center(
                                    child: Text(
                                      'Không có tài khoản khớp bộ lọc',
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
                                itemCount: ds.length,
                                itemBuilder: (_, i) => XuatHien.thuTu(
                                  i,
                                  key: ValueKey('${ds[i]['_id']}'),
                                  child: NhanNhun(child: _theNguoiDung(ds[i])),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
    );
  }
}