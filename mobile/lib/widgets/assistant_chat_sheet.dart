import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_constants.dart';
import '../services/api_service.dart';
import 'dashboard_widgets.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import 'thong_bao_app.dart'; // [PHIÊN 16]

// [PHIÊN 14E] TRỢ LÝ ĐIỀU HÀNH AI CHO BAN QUẢN LÝ (mở từ nút nổi ở Dashboard)
// - Mở ra là có ngay "việc cần chú ý", "điểm nóng" (tuyến đường nhiều sự cố chưa xử lý) và
//   "nên xử lý trước": server TỰ TÍNH từ số liệu, không cần AI nên luôn nhanh và chính xác
// - Hỏi tự do: server gửi bản tóm tắt số liệu cho Google Gemini để trả lời bằng tiếng Việt;
//   Gemini lỗi / hết lượt miễn phí thì server tự trả lời bằng gợi ý theo luật
// - Đọc đúng kỳ đang lọc trên Dashboard (tháng, so sánh 2 tháng, khoảng ngày...)
// - Không gửi thông tin cá nhân người dân ra ngoài; khóa AI chỉ nằm ở server

// Cuộc trò chuyện được giữ lại trong lúc màn Dashboard còn mở (đóng bảng chat rồi mở lại vẫn còn)
class HoiThoaiTroLy {
  final List<TinNhanTroLy> tinNhan = [];
  Map<String, dynamic>? goiY; // kết quả /assistant/insights
  String? khoaKy; // kỳ của gợi ý đang giữ, đổi kỳ thì tải lại
}

class TinNhanTroLy {
  final bool laNguoiDung;
  final String noiDung;
  final String? nguon; // 'gemini' | 'rules'
  final String? model;
  final String? ghiChu;
  final bool loi;
  final String? cauHoiLoi; // câu hỏi bị lỗi, để bấm "Thử lại"
  final DateTime luc;

  TinNhanTroLy({
    required this.laNguoiDung,
    required this.noiDung,
    this.nguon,
    this.model,
    this.ghiChu,
    this.loi = false,
    this.cauHoiLoi,
  }) : luc = DateTime.now();
}

// Màu chủ đạo của trợ lý (tím, cùng màu với quyền Ban quản lý)
// [PHIÊN 15] Xanh ngọc: màu chung cho mọi thứ liên quan tới AI trong app (thay màu tím cũ)
const Color kMauTroLy = AppColors.ngoc;

Future<void> moTroLyDieuHanh(
  BuildContext context, {
  required HoiThoaiTroLy hoiThoai,
  required Map<String, String> ky,
  required String khoaKy,
  required String tenKy,
  String? cauHoiDau,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: DashColors.page,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.94,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      builder: (ctx, cuon) => _BangTroLy(
        hoiThoai: hoiThoai,
        ky: ky,
        khoaKy: khoaKy,
        tenKy: tenKy,
        cuon: cuon,
        cauHoiDau: cauHoiDau,
      ),
    ),
  );
}

class _BangTroLy extends StatefulWidget {
  final HoiThoaiTroLy hoiThoai;
  final Map<String, String> ky;
  final String khoaKy;
  final String tenKy;
  final ScrollController cuon;
  final String? cauHoiDau;

  const _BangTroLy({
    required this.hoiThoai,
    required this.ky,
    required this.khoaKy,
    required this.tenKy,
    required this.cuon,
    this.cauHoiDau,
  });

  @override
  State<_BangTroLy> createState() => _BangTroLyState();
}

class _BangTroLyState extends State<_BangTroLy> {
  final _o = TextEditingController();
  bool _dangTaiGoiY = false;
  String? _loiGoiY;
  bool _dangTraLoi = false;

  HoiThoaiTroLy get _ht => widget.hoiThoai;
  Map<String, dynamic>? get _gy => _ht.goiY;
  Map<String, dynamic> _m(dynamic x) =>
      x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
  List<Map<String, dynamic>> _l(dynamic x) => x is List ? x.map(_m).toList() : const [];

  @override
  void initState() {
    super.initState();
    if (_gy == null || _ht.khoaKy != widget.khoaKy) _taiGoiY();
    if (widget.cauHoiDau != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _hoi(widget.cauHoiDau!));
    }
  }

  @override
  void dispose() {
    _o.dispose();
    super.dispose();
  }

  Future<void> _taiGoiY() async {
    setState(() {
      _dangTaiGoiY = true;
      _loiGoiY = null;
    });
    final kq = await ApiService.getAssistantInsights(widget.ky);
    if (!mounted) return;
    setState(() {
      _dangTaiGoiY = false;
      if (kq['success'] == true) {
        _ht.goiY = Map<String, dynamic>.from(kq['data']);
        _ht.khoaKy = widget.khoaKy;
      } else {
        _loiGoiY = (kq['message'] ?? 'Không tải được gợi ý').toString();
      }
    });
  }

  void _cuonXuong() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!widget.cuon.hasClients) return;
      widget.cuon.animateTo(
        widget.cuon.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _hoi(String cauHoi) async {
    final q = cauHoi.trim();
    if (q.isEmpty || _dangTraLoi) return;
    // Lịch sử gửi kèm: các lượt hỏi - đáp thành công gần nhất (server chỉ lấy 10 lượt)
    final lichSu = _ht.tinNhan
        .where((t) => !t.loi)
        .map((t) => {'role': t.laNguoiDung ? 'user' : 'model', 'text': t.noiDung})
        .toList();
    setState(() {
      _ht.tinNhan.add(TinNhanTroLy(laNguoiDung: true, noiDung: q));
      _dangTraLoi = true;
      _o.clear();
    });
    _cuonXuong();

    final kq = await ApiService.chatAssistant(
      q,
      lichSu.length > 10 ? lichSu.sublist(lichSu.length - 10) : lichSu,
      widget.ky,
    );
    if (!mounted) return;
    setState(() {
      _dangTraLoi = false;
      if (kq['success'] == true) {
        _ht.tinNhan.add(
          TinNhanTroLy(
            laNguoiDung: false,
            noiDung: (kq['answer'] ?? '').toString(),
            nguon: kq['source']?.toString(),
            model: kq['model']?.toString(),
            ghiChu: kq['note']?.toString(),
          ),
        );
      } else {
        _ht.tinNhan.add(
          TinNhanTroLy(
            laNguoiDung: false,
            noiDung: (kq['message'] ?? 'Trợ lý chưa trả lời được').toString(),
            loi: true,
            cauHoiLoi: q,
          ),
        );
      }
    });
    _cuonXuong();
  }

  // ================= GIAO DIỆN =================

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _dauBang(),
        const Divider(height: 1, color: DashColors.grid),
        Expanded(
          child: ListView(
            controller: widget.cuon,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            children: [_khoiChao(), ..._ht.tinNhan.map(_bongChat), if (_dangTraLoi) _dangGo()],
          ),
        ),
        _oNhap(),
      ],
    );
  }

  Widget _dauBang() {
    final ai = _m(_gy?['ai']);
    final coAI = ai['enabled'] == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(
        children: [
          // [PHIÊN 15] Ô nhựa đường + biểu tượng vàng, giống nút mở trợ lý trên Dashboard
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.nhua,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.auto_awesome_rounded, color: AppColors.vang, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Trợ lý điều hành',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: DashColors.ink,
                  ),
                ),
                Text(
                  _gy == null
                      ? 'Đang đọc số liệu ${widget.tenKy}...'
                      : '${coAI ? 'Google Gemini' : 'Gợi ý tự động'}, số liệu ${widget.tenKy}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Đọc lại số liệu',
            onPressed: _dangTaiGoiY ? null : _taiGoiY,
            icon: const Icon(Icons.refresh, color: DashColors.ink2),
          ),
          IconButton(
            tooltip: 'Đóng',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: DashColors.ink2),
          ),
        ],
      ),
    );
  }

  // ---------- Khối chào: việc cần chú ý, điểm nóng, nên xử lý trước ----------
  Widget _khoiChao() {
    if (_gy == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: _loiGoiY == null
              ? const Column(
                  children: [
                    CircularProgressIndicator(color: kMauTroLy),
                    SizedBox(height: 12),
                    Text('Trợ lý đang đọc số liệu...', style: TextStyle(color: DashColors.ink2)),
                  ],
                )
              : Column(
                  children: [
                    Text(_loiGoiY!, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _taiGoiY,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ],
                ),
        ),
      );
    }
    final tt = _m(_gy!['summary']);
    final deXuat = _l(_gy!['recommendations']);
    final diemNong = _l(_gy!['hotspots']);
    final uuTien = _l(_gy!['priorities']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bongTroLy(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chào bạn 👋 Mình đã đọc số liệu ${widget.tenKy} và tình hình tồn đọng hiện tại. '
                'Đây là những việc cần chú ý:',
                style: const TextStyle(fontSize: 14, height: 1.4, color: DashColors.ink),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _oSo('${tt['open_reports'] ?? 0}', 'BC tồn', DashColors.s1),
                  _oSo('${tt['pending_review'] ?? 0}', 'Chờ duyệt', DashColors.s4),
                  _oSo('${tt['danger_open'] ?? 0}', 'Nguy hiểm', DashColors.critical),
                  _oSo('${tt['overdue'] ?? 0}', 'Quá hạn', DashColors.s2),
                ],
              ),
            ],
          ),
        ),
        _tieuDe('Việc cần chú ý', Icons.flag_outlined),
        ...deXuat.map(_theDeXuat),
        if (diemNong.isNotEmpty) ...[
          _tieuDe(
            'Điểm nóng ${widget.tenKy} · tuyến đường nhiều sự cố chưa xử lý',
            Icons.local_fire_department_outlined,
          ),
          SizedBox(
            height: 134,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: diemNong.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _theDiemNong(i, diemNong[i]),
            ),
          ),
        ],
        if (uuTien.isNotEmpty) ...[
          _tieuDe('Nên xử lý trước', Icons.priority_high),
          ...uuTien.take(3).map(_theUuTien),
        ],
        const SizedBox(height: 6),
        const Text(
          'Bấm vào một mục để hỏi trợ lý chi tiết, hoặc chọn câu hỏi gợi ý bên dưới.',
          style: TextStyle(fontSize: 12, color: DashColors.ink3),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _oSo(String so, String nhan, Color mau) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: mau.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            so,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: mau),
          ),
          Text(nhan, style: const TextStyle(fontSize: 11, color: DashColors.ink2)),
        ],
      ),
    ),
  );

  Widget _tieuDe(String chu, IconData icon) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
    child: Row(
      children: [
        Icon(icon, size: 18, color: DashColors.ink2),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            chu,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: DashColors.ink2,
            ),
          ),
        ),
      ],
    ),
  );

  static const Map<String, (Color, IconData)> _kieuMuc = {
    'critical': (DashColors.critical, Icons.error),
    'warning': (DashColors.s2, Icons.warning_amber_rounded),
    'info': (DashColors.s1, Icons.info_outline),
    'good': (DashColors.good, Icons.check_circle_outline),
  };

  Widget _theDeXuat(Map<String, dynamic> x) {
    final (mau, icon) = _kieuMuc[x['level']] ?? _kieuMuc['info']!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _hoi('Giải thích và đề xuất cách làm cụ thể cho việc: ${x['title']}'),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: mau),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 18, color: mau),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${x['title']}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: DashColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${x['action']}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: DashColors.ink2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18, color: DashColors.ink3),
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

  Widget _theDiemNong(int i, Map<String, dynamic> g) {
    final loai = _m(g['by_category']);
    final nguyHiem = (g['danger'] as num?)?.toInt() ?? 0;
    final mau = nguyHiem > 0 ? DashColors.critical : DashColors.s2;
    return SizedBox(
      width: 200,
      child: Material(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _hoi('Phân tích đường ${g['street']} (${g['area']}) và đề xuất cách xử lý'),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: mau, borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        '#${i + 1}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${g['area']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: DashColors.ink3),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Đường ${g['street']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: DashColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${g['open']} sự cố chưa xử lý'
                  '${nguyHiem > 0 ? ' · $nguyHiem nguy hiểm' : ''}'
                  '${(g['overdue'] ?? 0) > 0 ? ' · ${g['overdue']} quá hạn' : ''}',
                  maxLines: 2,
                  style: TextStyle(fontSize: 12, color: mau, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Row(
                  children: [
                    for (final e in loai.entries) ...[
                      Icon(kCategoryIcons[e.key] ?? Icons.report, size: 15, color: DashColors.ink2),
                      Text(
                        ' ${e.value}  ',
                        style: const TextStyle(fontSize: 12, color: DashColors.ink2),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _theUuTien(Map<String, dynamic> x) {
    final loai = x['category_code']?.toString();
    final mau = kSeverityColors[x['severity']] ?? DashColors.neutral;
    final noi = (x['address'] ?? '').toString().isNotEmpty ? x['address'] : x['area'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _hoi('Nên xử lý sự cố ${kCategoryNames[loai] ?? loai} tại $noi thế nào?'),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: mau.withValues(alpha: 0.15),
                  child: Icon(kCategoryIcons[loai] ?? Icons.report, size: 18, color: mau),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${kCategoryNames[loai] ?? loai} · $noi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: DashColors.ink,
                        ),
                      ),
                      Text(
                        (x['reasons'] as List? ?? []).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: DashColors.ink2),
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

  // ---------- Bong bóng chat ----------
  Widget _bongTroLy(Widget noiDung, {Widget? chan, VoidCallback? onLongPress}) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.nhua,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.auto_awesome_rounded, size: 15, color: AppColors.vang),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: DashColors.card,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                    topLeft: Radius.circular(6),
                  ),
                  border: Border.all(color: AppColors.vien),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    noiDung,
                    if (chan != null) ...[const SizedBox(height: 8), chan],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _bongChat(TinNhanTroLy t) {
    if (t.laNguoiDung) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: AppColors.xanh, // [PHIÊN 15] câu hỏi của Ban quản lý: xanh chỉ dẫn
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(18),
              topRight: Radius.circular(6),
            ),
          ),
          child: Text(
            t.noiDung,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.35),
          ),
        ),
      );
    }
    if (t.loi) {
      return _bongTroLy(
        Text(t.noiDung, style: const TextStyle(fontSize: 13, color: DashColors.critical)),
        chan: t.cauHoiLoi == null
            ? null
            : TextButton.icon(
                onPressed: _dangTraLoi ? null : () => _hoi(t.cauHoiLoi!),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Thử lại'),
              ),
      );
    }
    final laAI = t.nguon == 'gemini';
    return _bongTroLy(
      _VanBanTroLy(t.noiDung),
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: t.noiDung.replaceAll('**', '')));
        hienThongBaoNhanh(context, 'Đã sao chép câu trả lời', loai: LoaiThongBao.thanhCong);
      },
      chan: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (t.ghiChu != null && t.ghiChu!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                t.ghiChu!,
                style: const TextStyle(fontSize: 11, color: DashColors.warningText, height: 1.3),
              ),
            ),
          Row(
            children: [
              Icon(laAI ? Icons.auto_awesome : Icons.rule, size: 12, color: DashColors.ink3),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${laAI ? 'Gemini${t.model != null ? ' (${t.model})' : ''}' : 'Gợi ý tự động từ số liệu'}'
                  ' · ${t.luc.hour.toString().padLeft(2, '0')}:${t.luc.minute.toString().padLeft(2, '0')}'
                  ' · giữ để sao chép',
                  style: const TextStyle(fontSize: 11, color: DashColors.ink3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dangGo() => _bongTroLy(
    const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: kMauTroLy),
        ),
        SizedBox(width: 10),
        Text(
          'Trợ lý đang phân tích số liệu...',
          style: TextStyle(fontSize: 13, color: DashColors.ink2),
        ),
      ],
    ),
  );

  // ---------- Ô nhập + câu hỏi gợi ý ----------
  Widget _oNhap() {
    final goiY = (_gy?['quick_questions'] as List? ?? []).map((e) => e.toString()).toList();
    return Container(
      decoration: const BoxDecoration(
        color: DashColors.card,
        border: Border(top: BorderSide(color: DashColors.grid)),
      ),
      padding: EdgeInsets.fromLTRB(10, 8, 10, 8 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (goiY.isNotEmpty)
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: goiY.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) => ActionChip(
                  label: Text(goiY[i], style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: kMauTroLy.withValues(alpha: 0.35)),
                  backgroundColor: kMauTroLy.withValues(alpha: 0.06),
                  onPressed: _dangTraLoi ? null : () => _hoi(goiY[i]),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _o,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 600,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _hoi,
                  decoration: InputDecoration(
                    hintText: 'Hỏi về sự cố, tuyến đường, cách xử lý...',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: DashColors.page,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    // [PHIÊN 15] Theme chung có viền cho ô nhập, ô chat thì giữ dạng viên thuốc không viền
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppColors.xanh, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _dangTraLoi ? null : () => _hoi(_o.text),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.nhua,
                  disabledBackgroundColor: AppColors.vien,
                ),
                icon: const Icon(Icons.send_rounded, color: AppColors.vang),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Trợ lý chỉ đọc số liệu tổng hợp, không gửi thông tin cá nhân người dân. '
            'Kết quả mang tính gợi ý, quyết định thuộc Ban quản lý.',
            style: TextStyle(fontSize: 10.5, color: DashColors.ink3),
          ),
        ],
      ),
    );
  }
}

// Hiển thị câu trả lời: dòng bắt đầu bằng "•", "-", "*" thành gạch đầu dòng; **chữ** in đậm
class _VanBanTroLy extends StatelessWidget {
  final String noiDung;
  const _VanBanTroLy(this.noiDung);

  static final _dam = RegExp(r'\*\*(.+?)\*\*');
  static final _dauDong = RegExp(r'^\s*([•\-*]|\d+[.)])\s+');

  List<TextSpan> _spans(String s) {
    final ds = <TextSpan>[];
    var i = 0;
    for (final m in _dam.allMatches(s)) {
      if (m.start > i) ds.add(TextSpan(text: s.substring(i, m.start)));
      ds.add(
        TextSpan(
          text: m.group(1),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
      i = m.end;
    }
    if (i < s.length) ds.add(TextSpan(text: s.substring(i)));
    return ds;
  }

  @override
  Widget build(BuildContext context) {
    const kieu = TextStyle(fontSize: 14, height: 1.4, color: DashColors.ink);
    final dong = noiDung.replaceAll('\r', '').split('\n');
    final ds = <Widget>[];
    for (final raw in dong) {
      final s = raw.replaceFirst(RegExp(r'^\s*#+\s*'), '').trimRight();
      if (s.trim().isEmpty) {
        if (ds.isNotEmpty) ds.add(const SizedBox(height: 6));
        continue;
      }
      final m = _dauDong.firstMatch(s);
      if (m != null) {
        final kyHieu = RegExp(r'\d').hasMatch(m.group(1)!) ? m.group(1)! : '•';
        ds.add(
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: kyHieu == '•' ? 14 : 20,
                  child: Text(
                    kyHieu,
                    style: kieu.copyWith(color: kMauTroLy, fontWeight: FontWeight.w800),
                  ),
                ),
                Expanded(
                  child: Text.rich(TextSpan(children: _spans(s.substring(m.end))), style: kieu),
                ),
              ],
            ),
          ),
        );
      } else {
        ds.add(Text.rich(TextSpan(children: _spans(s.trim())), style: kieu));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: ds);
  }
}
