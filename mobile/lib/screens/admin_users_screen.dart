import 'package:flutter/material.dart';
import '../app_constants.dart'; // [PHIÊN 14] tên, màu, icon của 3 quyền
import '../app_navigator.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../widgets/thong_bao_app.dart'; // [PHIÊN 16]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/xu_ly_widgets.dart'; // [PHIÊN 21]

// Admin xem danh sách tài khoản và cấp / bỏ quyền admin
// [PHIÊN 13D] Thêm: thống kê báo cáo từng người, nhãn "Nghi spam", khóa / mở khóa,
//             tìm kiếm (gõ không dấu được) + lọc
// [PHIÊN 21] Chỉ Ban quản lý vào màn này. 4 vai trò: Người dân · Nhân viên hiện trường ·
//   Kiểm duyệt viên · Ban quản lý. Thêm: khóa QUYỀN GỬI BÁO CÁO (đủ 3 vi phạm), lịch sử vi phạm,
//   thu hồi 1 vi phạm (kiểm duyệt nhầm), mở khóa kèm lý do (đếm lại từ 0, lịch sử vẫn giữ)
// [PHIÊN 27] Thành 1 tab riêng "Tài khoản" của Ban quản lý (trước nằm trong nút trên màn Duyệt).
//   Đầu màn: ô tổng số tài khoản theo vai trò (bấm để lọc). Màn hình rộng (web): dạng bảng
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
    'nhan_su': 'Nhân sự', // [PHIÊN 21] Kiểm duyệt viên, Nhân viên hiện trường, Ban quản lý
    'khoa_gui': 'Khóa gửi báo cáo', // [PHIÊN 21] đủ 3 vi phạm
    'gan_khoa': 'Sắp bị khóa', // [PHIÊN 21] còn 1 vi phạm nữa
    'bi_khoa': 'Khóa tài khoản',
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
      _myRole = chuanHoaRole(me?['role']?.toString());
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
      // [PHIÊN 27] Lọc theo 1 vai trò (bấm ô số liệu ở đầu màn)
      if (_boLoc.startsWith('r_') && _role(u) != _boLoc.substring(2)) return false;
      if (_boLoc == 'nhan_su' && !laNhanSu(u['role']?.toString())) return false;
      if (_boLoc == 'khoa_gui' && u['report_locked'] != true) return false;
      if (_boLoc == 'gan_khoa' && (u['report_locked'] == true || _so(u['reject_strikes']) < _gioiHan(u) - 1)) {
        return false;
      }
      if (_boLoc == 'bi_khoa' && u['is_locked'] != true) return false;
      if (_boLoc == 'nghi_spam' && !_nghiSpam(u)) return false;
      if (tu.isEmpty) return true;
      return _boDau('${u['full_name'] ?? ''} ${u['username'] ?? ''} ${u['email'] ?? ''} ${u['phone'] ?? ''}')
          .contains(tu); // [PHIÊN 27] tìm cả theo email, số điện thoại
    }).toList();
  }

  // ---------- [PHIÊN 21] Đổi quyền: 4 vai trò (chỉ Ban quản lý) ----------

  int _gioiHan(Map<String, dynamic> u) => _so(u['strike_limit']) > 0 ? _so(u['strike_limit']) : 3;

  String _role(Map<String, dynamic> u) => chuanHoaRole(u['role']?.toString());

  // Các vai trò đổi được cho tài khoản u (server kiểm tra lại)
  List<String> _quyenDoiDuoc(Map<String, dynamic> u) {
    if (_myRole != 'manager') return [];
    if (u['_id'].toString() == _myId) return []; // không tự đổi quyền mình
    final hienTai = _role(u);
    return kRoleLevels.reversed.where((r) => r != hienTai).toList();
  }

  // "Chuyển thành Kiểm duyệt viên" / "Chuyển về Người dân"
  String _nhanDoiQuyen(String hienTai, String moi) =>
      moi == 'citizen' ? 'Chuyển về ${kRoleNames['citizen']}' : 'Chuyển thành ${kRoleNames[moi]}';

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
          ? 'Đây là tài khoản của bạn. Sau khi đổi, bạn sẽ ${kRoleDescriptions[roleMoi]}.'
          : '${_ten(user)} (@${user['username']}) sẽ ${kRoleDescriptions[roleMoi]}.',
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
                'Người này bị đăng xuất và không đăng nhập được nữa. '
                'Gửi sai báo cáo thì hệ thống đã tự khóa quyền gửi, không cần khóa cả tài khoản.',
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
        noiDung: '${_ten(u)} sẽ đăng nhập lại được. '
            'Số vi phạm giữ nguyên (muốn xóa vi phạm thì dùng "Mở khóa gửi báo cáo").',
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

  // [PHIÊN 21] Mở khóa quyền gửi báo cáo (thu hồi mọi vi phạm còn hiệu lực, lịch sử vẫn giữ)
  Future<void> _moKhoaGui(Map<String, dynamic> u) async {
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Mở khóa gửi báo cáo cho ${_ten(u)}?',
      moTa: 'Mọi vi phạm còn hiệu lực được thu hồi, đếm lại từ 0. Lịch sử vi phạm vẫn giữ để đối chiếu. '
          'Người dân nhận thông báo kèm lý do.',
      nutChinh: 'Mở khóa',
      loai: LoaiThongBao.thanhCong,
      icon: Icons.lock_open_rounded,
      hint: 'Lý do mở khóa',
      goiY: const ['Đã nhắc nhở, cam kết gửi đúng', 'Kiểm duyệt từ chối nhầm', 'Người dân đã giải trình'],
    );
    if (lyDo == null || !mounted) return;
    final kq = await ApiService.unlockReport(u['_id'].toString(), lyDo);
    if (!mounted) return;
    _bao(kq['message'], ok: kq['success'] == true);
    if (kq['success'] == true) _loadUsers();
  }

  Future<void> _xemViPham(Map<String, dynamic> u) async {
    final thayDoi = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LichSuViPham(userId: u['_id'].toString(), ten: _ten(u)),
    );
    if (thayDoi == true && mounted) _loadUsers();
  }

  // Bấm vào 1 tài khoản: menu thao tác
  void _moMenu(Map<String, dynamic> u) {
    final role = _role(u);
    final laChinhMinh = u['_id'].toString() == _myId;
    final biKhoa = u['is_locked'] == true;
    final khoaGui = u['report_locked'] == true;
    final soViPham = _so(u['reject_strikes']);
    final cacQuyen = _quyenDoiDuoc(u);
    // Không tự khóa mình; muốn khóa nhân sự thì phải chuyển về Người dân trước
    final khoaDuoc = !laChinhMinh && (!laNhanSu(role) || biKhoa);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(_ten(u), style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('@${u['username']} · ${kRoleNames[role] ?? role}'),
              ),
              const Divider(height: 1),
              // [PHIÊN 21] Vi phạm + khóa quyền gửi báo cáo
              if (role == 'citizen' || soViPham > 0 || khoaGui) ...[
                ListTile(
                  leading: const Icon(Icons.gpp_maybe_rounded, color: AppColors.cam),
                  title: const Text('Lịch sử vi phạm'),
                  subtitle: Text('Còn hiệu lực $soViPham/${_gioiHan(u)}'
                      '${khoaGui ? ' · đang khóa gửi báo cáo' : ''}'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _xemViPham(u);
                  },
                ),
                if (khoaGui || soViPham > 0)
                  ListTile(
                    leading: const Icon(Icons.lock_open_rounded, color: AppColors.tot),
                    title: Text(khoaGui ? 'Mở khóa gửi báo cáo' : 'Xóa vi phạm (đếm lại từ 0)'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _moKhoaGui(u);
                    },
                  ),
                const Divider(height: 1),
              ],
              if (cacQuyen.isEmpty)
                ListTile(
                  enabled: false,
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Không đổi được quyền tài khoản này'),
                  subtitle: Text(laChinhMinh
                      ? 'Không tự đổi quyền của chính mình'
                      : 'Chỉ Ban quản lý mới đổi được quyền'),
                ),
              ...cacQuyen.map((r) {
                // Tài khoản đang bị khóa không cấp quyền nhân sự được
                final canMoKhoa = (biKhoa || khoaGui) && laNhanSu(r);
                return ListTile(
                  leading: Icon(kRoleIcons[r], color: canMoKhoa ? AppColors.chu3 : kRoleColors[r]),
                  title: Text(_nhanDoiQuyen(role, r)),
                  enabled: !canMoKhoa,
                  subtitle: Text(canMoKhoa ? 'Mở khóa trước khi cấp quyền nhân sự' : kRoleDescriptions[r] ?? ''),
                  onTap: () {
                    Navigator.pop(ctx);
                    _doiQuyen(u, r);
                  },
                );
              }),
              const Divider(height: 1),
              ListTile(
                leading: Icon(biKhoa ? Icons.lock_open : Icons.lock,
                    color: khoaDuoc ? (biKhoa ? AppColors.tot : AppColors.nguy) : AppColors.chu3),
                title: Text(biKhoa ? 'Mở khóa tài khoản' : 'Khóa cả tài khoản'),
                enabled: khoaDuoc,
                subtitle: laChinhMinh
                    ? const Text('Không thể tự khóa tài khoản của mình')
                    : (laNhanSu(role) && !biKhoa)
                        ? const Text('Chuyển về Người dân trước khi khóa')
                        : const Text('Thao tác tay, khác khóa gửi báo cáo do vi phạm'),
                onTap: () {
                  Navigator.pop(ctx);
                  _khoaMoKhoa(u);
                },
              ),
            ],
          ),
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
            // [DF_02] Hết chỗ thì xuống dòng trong nhãn, không tràn đè lên cột bên cạnh
            Flexible(
              child: Text(
                chu,
                style: TextStyle(fontSize: 11.5, color: mau, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );

  // [PHIÊN 27] Ô số liệu: bấm để lọc, bấm lại để bỏ lọc
  Widget _oSo(String nhan, int so, Color mau, IconData icon, String boLoc) {
    final dangChon = _boLoc == boLoc;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _boLoc = dangChon ? 'tat_ca' : boLoc),
      child: Container(
        width: 196, // [DF_02] đủ chỗ cho chữ "Nhân viên hiện trường"
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: dangChon ? mau.withAlpha(30) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: dangChon ? mau : AppColors.vien),
        ),
        child: Row(
          children: [
            Icon(icon, color: mau, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$so', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.1)),
                  Text(nhan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.chu2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _tenNgan = {
    'citizen': 'Người dân',
    'field_officer': 'Hiện trường',
    'moderator': 'Kiểm duyệt',
    'manager': 'BQL',
  };

  // [PHIÊN 27] Ô số gọn cho điện thoại: 5 ô chung 1 hàng, bấm để lọc
  Widget _oSoGon(String nhan, int so, Color mau, IconData icon, String boLoc) {
    final dangChon = _boLoc == boLoc;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _boLoc = dangChon ? 'tat_ca' : boLoc),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: dangChon ? mau.withAlpha(30) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: mau, size: 15),
                const SizedBox(width: 3),
                Flexible(
                  child: Text('$so',
                      maxLines: 1,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.1)),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(nhan,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: dangChon ? mau : AppColors.chu2,
                  fontWeight: dangChon ? FontWeight.w700 : FontWeight.w500,
                )),
          ],
        ),
      ),
    );
  }

  Widget _thanhTimLoc() {
    int dem(String role) => _users.where((u) => chuanHoaRole(u['role']?.toString()) == role).length;
    final soKhoaGui = _users.where((u) => u['report_locked'] == true).length;
    final soKhoa = _users.where((u) => u['is_locked'] == true).length;
    final soSpam = _users.where((u) => _nghiSpam(Map<String, dynamic>.from(u))).length;

    return Container(
      color: AppColors.nen,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // [PHIÊN 27] Tổng tài khoản theo vai trò: điện thoại gộp 1 hàng, màn rộng dạng ô
          LayoutBuilder(builder: (context, c) {
            const vaiTro = ['citizen', 'field_officer', 'moderator', 'manager'];
            if (c.maxWidth < 600) {
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.vien),
                ),
                child: Row(
                  children: [
                    Expanded(child: _oSoGon('Tổng', _users.length, AppColors.nhua, Icons.groups_rounded, 'tat_ca')),
                    Container(width: 1, height: 40, color: AppColors.vien),
                    for (final r in vaiTro)
                      Expanded(child: _oSoGon(_tenNgan[r]!, dem(r), kRoleColors[r]!, kRoleIcons[r]!, 'r_$r')),
                  ],
                ),
              );
            }
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _oSo('Tổng tài khoản', _users.length, AppColors.nhua, Icons.groups_rounded, 'tat_ca'),
                for (final r in vaiTro) _oSo(kRoleNames[r]!, dem(r), kRoleColors[r]!, kRoleIcons[r]!, 'r_$r'),
              ],
            );
          }),
          const SizedBox(height: 10),
          TextField(
            controller: _timController,
            onChanged: (v) => setState(() => _tuKhoa = v),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tìm theo tên, tên đăng nhập, email hoặc SĐT',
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
                          label: Text(switch (e.key) {
                            'khoa_gui' => '${e.value} ($soKhoaGui)',
                            'bi_khoa' => '${e.value} ($soKhoa)',
                            'nghi_spam' => '${e.value} ($soSpam)',
                            _ => e.value,
                          }),
                          selected: _boLoc == e.key,
                          onSelected: (_) => setState(() => _boLoc = e.key),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Text(
            _boLoc == 'tat_ca' && _tuKhoa.isEmpty
                ? 'Bấm 1 tài khoản để cấp quyền, khóa / mở khóa hoặc xem lịch sử vi phạm'
                : 'Đang hiện ${_dsLoc.length}/${_users.length} tài khoản',
            style: const TextStyle(fontSize: 12.5, color: AppColors.chu2),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  // ---------- [PHIÊN 27] Màn hình rộng (web): dạng bảng ----------
  // [PHIÊN 27] thêm cột Liên hệ. [DF_02] Chia lại bề ngang theo chữ dài nhất của từng cột, để ở màn
  // 1280 px tên, email, nhãn vai trò hiện đủ chữ, không tràn cột, ngày gửi gần nhất nằm trên 1 dòng
  static const _cotBang = [21.0, 22.7, 15.6, 13.6, 11.0, 6.2, 9.6, 2.8];

  Widget _hangBang(List<Widget> o, {bool dau = false, VoidCallback? onTap, Color? nen}) {
    final hang = Container(
      color: nen ?? (dau ? AppColors.nen : null),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < o.length; i++)
            Expanded(
              flex: (_cotBang[i] * 10).round(),
              child: Padding(padding: const EdgeInsets.only(right: 10), child: o[i]),
            ),
        ],
      ),
    );
    return onTap == null ? hang : InkWell(onTap: onTap, child: hang);
  }

  // [PHIÊN 27] Email + số điện thoại của tài khoản (chưa có thì ghi rõ)
  Widget _lienHe(Map<String, dynamic> u) {
    final email = (u['email'] ?? '').toString();
    final sdt = (u['phone'] ?? '').toString();
    Widget dong(IconData icon, String chu, bool co) => Row(
          children: [
            Icon(icon, size: 13, color: co ? AppColors.chu2 : AppColors.chu3),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                chu,
                maxLines: 2, // [DF_02] email dài thì xuống dòng, không bị cắt
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: co ? AppColors.chu : AppColors.chu3),
              ),
            ),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        dong(Icons.mail_outline_rounded, email.isEmpty ? 'Chưa có email' : email, email.isNotEmpty),
        const SizedBox(height: 2),
        dong(Icons.phone_outlined, sdt.isEmpty ? 'Chưa có SĐT' : sdt, sdt.isNotEmpty),
      ],
    );
  }

  Widget _dauBang() {
    const kieu = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.chu2);
    return _hangBang(const [
      Text('Tài khoản', style: kieu),
      Text('Email / Số điện thoại', style: kieu),
      Text('Vai trò', style: kieu),
      Text('Trạng thái', style: kieu),
      Text('Báo cáo (gửi / duyệt / từ chối)', style: kieu),
      Text('Vi phạm', style: kieu),
      Text('Gửi gần nhất', style: kieu),
      SizedBox(),
    ], dau: true);
  }

  Widget _dongBang(Map<String, dynamic> u) {
    final role = _role(u);
    final mauQuyen = kRoleColors[role] ?? AppColors.chu2;
    final laChinhMinh = u['_id'].toString() == _myId;
    final biKhoa = u['is_locked'] == true;
    final khoaGui = u['report_locked'] == true;
    final nghiSpam = _nghiSpam(u);
    final ten = _ten(u);
    final avatar = (u['avatar_url'] ?? '').toString();
    final tiLe = u['reject_rate'];
    final viPham = _so(u['reject_strikes']);
    return _hangBang(
      [
        Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: mauQuyen.withValues(alpha: 0.16),
              backgroundImage: avatar.isEmpty ? null : NetworkImage(AppConfig.imageUrl(avatar)),
              child: avatar.isEmpty
                  ? Text(ten.isEmpty ? '?' : ten[0].toUpperCase(),
                      style: TextStyle(color: mauQuyen, fontWeight: FontWeight.w800))
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(laChinhMinh ? '$ten (bạn)' : ten,
                      maxLines: 2, // [DF_02] tên dài thì xuống dòng, không bị cắt
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text('@${u['username']}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.chu3, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
        _lienHe(u),
        Align(
          alignment: Alignment.centerLeft,
          child: _nhan(kRoleNames[role] ?? role, mauQuyen, kRoleIcons[role] ?? Icons.person),
        ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            if (biKhoa) _nhan('Khóa tài khoản', AppColors.nguy, Icons.lock),
            if (khoaGui) _nhan('Khóa gửi báo cáo', AppColors.nguy, Icons.lock_person_rounded),
            if (nghiSpam && !biKhoa) _nhan('Nghi spam', AppColors.cam, Icons.report),
            if (!biKhoa && !khoaGui && !nghiSpam)
              const Text('Bình thường', style: TextStyle(fontSize: 12.5, color: AppColors.chu2)),
          ],
        ),
        Text(
          '${_so(u['report_total'])} / ${_so(u['report_confirmed'])} / ${_so(u['report_rejected'])}'
          '${tiLe != null ? '  (${((tiLe as num) * 100).toStringAsFixed(0)}% từ chối)' : ''}',
          style: TextStyle(
            fontSize: 13,
            color: nghiSpam ? AppColors.nguy : AppColors.chu,
            fontWeight: nghiSpam ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        Text(
          viPham > 0 ? '$viPham/${_gioiHan(u)}' : '—',
          style: TextStyle(
            fontSize: 13,
            fontWeight: viPham > 0 ? FontWeight.w700 : FontWeight.normal,
            color: viPham >= 2 ? AppColors.nguy : (viPham > 0 ? AppColors.cam : AppColors.chu3),
          ),
        ),
        Text(u['last_report_at'] != null ? _ngay(u['last_report_at']) : '—',
            maxLines: 1, // [DF_02]
            softWrap: false,
            style: const TextStyle(fontSize: 13, color: AppColors.chu2)),
        const Align(
          alignment: Alignment.centerRight,
          child: Icon(Icons.more_vert, color: AppColors.chu3, size: 18),
        ),
      ],
      onTap: () => _moMenu(u),
      nen: biKhoa || khoaGui ? const Color(0xFFFFF5F4) : null,
    );
  }

  Widget _theNguoiDung(Map<String, dynamic> u) {
    final role = _role(u); // [PHIÊN 14]
    final mauQuyen = kRoleColors[role] ?? AppColors.chu2;
    final laChinhMinh = u['_id'].toString() == _myId;
    final biKhoa = u['is_locked'] == true; // [DF_01] khóa quyền gửi là trạng thái khác, có nhãn riêng
    final khoaGui = u['report_locked'] == true;
    final nghiSpam = _nghiSpam(u);
    final ten = _ten(u);
    final avatar = (u['avatar_url'] ?? '').toString();
    final tiLe = u['reject_rate'];
    final lyDoKhoa = (u['locked_reason'] ?? '').toString();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      color: biKhoa || khoaGui ? AppColors.nen : null,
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
                    const SizedBox(height: 3),
                    _lienHe(u), // [PHIÊN 27]
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _nhan(kRoleNames[role] ?? role, mauQuyen,
                            kRoleIcons[role] ?? Icons.person),
                        if (biKhoa) _nhan('Khóa tài khoản', AppColors.nguy, Icons.lock),
                        if (khoaGui)
                          _nhan('Khóa gửi báo cáo', AppColors.nguy, Icons.lock_person_rounded),
                        if (nghiSpam && !biKhoa)
                          _nhan('Nghi spam', AppColors.cam, Icons.report),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // [PHIÊN 21] Vi phạm còn hiệu lực: đủ 3 thì tự khóa quyền gửi báo cáo
                    if (_so(u['reject_strikes']) > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          'Vi phạm ${_so(u['reject_strikes'])}/${_gioiHan(u)}'
                          '${u['report_locked'] == true ? ', đã khóa gửi báo cáo' : ''}',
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
                    if (u['report_locked'] == true && '${u['report_locked_reason'] ?? ''}'.isNotEmpty)
                      Text('Khóa gửi: ${u['report_locked_reason']}',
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
        title: const Text('Quản lý tài khoản'), // [PHIÊN 27]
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
                            // [PHIÊN 27] Màn hình rộng: bảng có tiêu đề cột
                            : MediaQuery.sizeOf(context).width >= 900
                                ? Column(
                                    children: [
                                      _dauBang(),
                                      const Divider(height: 1),
                                      Expanded(
                                        child: ListView.separated(
                                          padding: const EdgeInsets.only(bottom: 16),
                                          itemCount: ds.length,
                                          separatorBuilder: (_, _) => const Divider(height: 1),
                                          itemBuilder: (_, i) => _dongBang(ds[i]),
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

// ===================== [PHIÊN 21] LỊCH SỬ VI PHẠM CỦA 1 NGƯỜI =====================
// Mỗi vi phạm: lý do, ai ghi (kiểm tra chéo kiểm duyệt viên), ảnh báo cáo, còn hiệu lực hay đã thu hồi.
// Ban quản lý thu hồi từng vi phạm (từ chối nhầm) hoặc mở khóa toàn bộ
class _LichSuViPham extends StatefulWidget {
  final String userId;
  final String ten;
  const _LichSuViPham({required this.userId, required this.ten});

  @override
  State<_LichSuViPham> createState() => _LichSuViPhamState();
}

class _LichSuViPhamState extends State<_LichSuViPham> {
  Map<String, dynamic>? _d;
  bool _loi = false;
  bool _daThayDoi = false;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final kq = await ApiService.getUserViolations(widget.userId);
    if (!mounted) return;
    setState(() {
      _loi = kq['success'] != true;
      if (kq['success'] == true) _d = Map<String, dynamic>.from(kq['data']);
    });
  }

  Future<void> _thuHoi(dynamic v) async {
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Thu hồi vi phạm này?',
      moTa: 'Dùng khi kiểm duyệt viên từ chối nhầm. Vi phạm vẫn nằm trong lịch sử (đánh dấu đã thu hồi). '
          'Còn dưới mức khóa thì người dân tự được mở khóa gửi báo cáo.',
      nutChinh: 'Thu hồi',
      loai: LoaiThongBao.thanhCong,
      icon: Icons.gpp_good_rounded,
      hint: 'Lý do thu hồi',
      goiY: const ['Kiểm duyệt từ chối nhầm', 'Ảnh thật, đúng hiện trường', 'Người dân đã giải trình hợp lý'],
    );
    if (lyDo == null || !mounted) return;
    final kq = await ApiService.revokeViolation(v['id'].toString(), lyDo);
    if (!mounted) return;
    hienThongBaoNhanh(context, kq['message'] ?? '',
        loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
    if (kq['success'] == true) {
      _daThayDoi = true;
      _tai();
    }
  }

  Future<void> _moKhoa() async {
    final lyDo = await hienNhapLyDo(
      context,
      tieuDe: 'Mở khóa gửi báo cáo?',
      moTa: 'Mọi vi phạm còn hiệu lực được thu hồi, đếm lại từ 0. Lịch sử vẫn giữ.',
      nutChinh: 'Mở khóa',
      loai: LoaiThongBao.thanhCong,
      icon: Icons.lock_open_rounded,
      hint: 'Lý do mở khóa',
      goiY: const ['Đã nhắc nhở, cam kết gửi đúng', 'Kiểm duyệt từ chối nhầm'],
    );
    if (lyDo == null || !mounted) return;
    final kq = await ApiService.unlockReport(widget.userId, lyDo);
    if (!mounted) return;
    hienThongBaoNhanh(context, kq['message'] ?? '',
        loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi);
    if (kq['success'] == true) {
      _daThayDoi = true;
      _tai();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (daDong, _) {
        if (!daDong) Navigator.pop(context, _daThayDoi);
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: _d == null
            ? SizedBox(
                height: 240,
                child: Center(
                  child: _loi ? const Text('Không tải được lịch sử vi phạm') : const CircularProgressIndicator(),
                ),
              )
            : _noiDung(),
      ),
    );
  }

  Widget _noiDung() {
    final u = Map<String, dynamic>.from(_d!['user']);
    final ds = (_d!['violations'] as List?) ?? [];
    final suKien = (_d!['lock_events'] as List?) ?? [];
    final so = (u['strikes'] as num?)?.toInt() ?? 0;
    final gioiHan = (u['strike_limit'] as num?)?.toInt() ?? 3;
    final khoa = u['report_locked'] == true;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      children: [
        Text('Vi phạm của ${widget.ten}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
        const SizedBox(height: 12),
        // Thước vi phạm: n ô / 3 ô
        Row(
          children: [
            for (var i = 0; i < gioiHan; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: Nhip.vua,
                  height: 10,
                  margin: EdgeInsets.only(right: i < gioiHan - 1 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: i < so ? (so >= gioiHan ? AppColors.nguy : AppColors.cam) : AppColors.vien,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          khoa
              ? 'Đang khóa quyền gửi báo cáo · $so/$gioiHan vi phạm còn hiệu lực'
              : '$so/$gioiHan vi phạm còn hiệu lực · vẫn gửi báo cáo bình thường',
          style: TextStyle(fontWeight: FontWeight.w700, color: khoa ? AppColors.nguy : AppColors.chu),
        ),
        if (khoa || so > 0) ...[
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _moKhoa,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.tot, foregroundColor: Colors.white),
            icon: const Icon(Icons.lock_open_rounded),
            label: Text(khoa ? 'Mở khóa gửi báo cáo' : 'Xóa vi phạm, đếm lại từ 0'),
          ),
        ],
        const SizedBox(height: 16),
        if (ds.isEmpty)
          const KhungThongBao(
            loai: LoaiThongBao.thanhCong,
            tieuDe: 'Chưa có vi phạm nào',
            noiDung: 'Báo cáo bị từ chối vì trùng, đã xử lý hoặc thiếu thông tin không tính vi phạm.',
          ),
        for (final v in ds) _dongViPham(v),
        if (suKien.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Khóa / mở khóa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 6),
          for (final e in suKien)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                e['kind'] == 'locked' ? Icons.lock_person_rounded : Icons.lock_open_rounded,
                color: e['kind'] == 'locked' ? AppColors.nguy : AppColors.tot,
              ),
              title: Text('${e['kind'] == 'locked' ? 'Khóa gửi báo cáo' : 'Mở khóa'} · ${gioNgan(docGio(e['at']))}'),
              subtitle: Text('${e['by_name']} · ${e['reason'] ?? ''}'),
            ),
        ],
      ],
    );
  }

  Widget _dongViPham(dynamic v) {
    final thuHoi = v['revoked'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: thuHoi ? AppColors.nen : Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.boO),
        border: Border.all(color: thuHoi ? AppColors.vien : AppColors.cam.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnhBo(duongDan: v['image_url'], width: 56, height: 56, bo: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${v['reason_label']}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    decoration: thuHoi ? TextDecoration.lineThrough : null,
                    color: thuHoi ? AppColors.chu3 : AppColors.chu,
                  ),
                ),
                Text(
                  [
                    if (v['category_name'] != null) v['category_name'],
                    gioNgan(docGio(v['created_at'])),
                    if (v['moderator_name'] != null) 'ghi bởi ${v['moderator_name']}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: AppColors.chu2),
                ),
                if ('${v['note'] ?? ''}'.isNotEmpty) Text('${v['note']}', style: const TextStyle(fontSize: 12.5)),
                if (thuHoi)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: NhanTrangThai(
                      v['revoked_kind'] == 'unlock'
                          ? 'Thu hồi khi mở khóa · ${v['revoked_by_name'] ?? ''}'
                          : 'Đã thu hồi · ${v['revoked_reason'] ?? ''}',
                      AppColors.tot,
                      icon: Icons.gpp_good_rounded,
                    ),
                  ),
              ],
            ),
          ),
          if (!thuHoi)
            TextButton(onPressed: () => _thuHoi(v), child: const Text('Thu hồi')),
        ],
      ),
    );
  }
}