import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../widgets/report_detail_sheet.dart'; // [PHIÊN 14C]
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]

// Danh sách báo cáo người dùng đã gửi, kèm trạng thái và lý do nếu bị từ chối
// [PHIÊN 14C] Bấm vào thẻ để xem chi tiết: ảnh có khung AI, hành trình báo cáo, kết quả AI, vị trí
class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  List<dynamic>? _ds; // null = đang tải
  bool _loi = false;
  String _loc = 'tat_ca'; // [PHIÊN 16] lọc theo trạng thái

  // [PHIÊN 16] Nhóm trạng thái để lọc: chờ duyệt / đã duyệt / đã xử lý / bị từ chối
  static const List<(String, String)> _cacLoc = [
    ('tat_ca', 'Tất cả'),
    ('cho', 'Chờ duyệt'),
    ('duyet', 'Đã duyệt'),
    ('xong', 'Đã xử lý'),
    ('tu_choi', 'Bị từ chối'),
  ];

  String _nhom(dynamic r) {
    final st = r['status'];
    if (st == 'rejected') return 'tu_choi';
    if (st == 'pending_ai' || st == 'pending_review') return 'cho';
    if (r['incident_status'] == 'resolved' || st == 'resolved') return 'xong';
    return 'duyet';
  }

  int _dem(String nhom) =>
      nhom == 'tat_ca' ? (_ds?.length ?? 0) : (_ds ?? []).where((r) => _nhom(r) == nhom).length;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  // [PHIÊN 14C] imLang = true: tải lại ngầm, giữ danh sách đang xem (dùng sau khi bấm "Vẫn còn/Đã hết")
  Future<void> _tai({bool imLang = false}) async {
    if (!imLang) {
      setState(() {
        _ds = null;
        _loi = false;
      });
    }
    final ds = await ApiService.getMyReports();
    if (!mounted) return;
    if (imLang && ds == null) return; // lỗi khi tải ngầm thì giữ danh sách cũ
    setState(() {
      _ds = ds ?? [];
      _loi = ds == null;
    });
  }

  // Gộp trạng thái báo cáo + trạng thái sự cố thành 1 dòng dễ hiểu
  // [PHIÊN 14C] Dùng chung hàm với bảng chi tiết (widgets/report_detail_sheet.dart)
  MapEntry<String, Color> _trangThai(dynamic r) {
    final tt = trangThaiBaoCao(Map<String, dynamic>.from(r));
    return MapEntry(tt.$1, tt.$2);
  }

  // [PHIÊN 14C] Dòng tóm tắt AI trên thẻ: "AI: 3 ổ gà · tự duyệt"
  String? _tomTatAI(dynamic r) {
    final ai = r['ai'];
    if (ai is! Map) return null;
    final khung = ai['detections'];
    final dacTrung = ai['features'];
    int? so;
    if (khung is List) {
      so = khung.where((k) => k is Map && k['label'] == r['category_code']).length;
    } else if (dacTrung is Map && dacTrung['ai_ok'] == true) {
      so = (dacTrung['count'] as num?)?.toInt();
    }
    if (so == null) return null;
    const donVi = {
      'pothole': 'ổ gà',
      'land_subsidence': 'vùng sụt lún',
      'fallen_tree': 'cây đổ',
      'road_crack': 'vết nứt',
    };
    final phan = so > 0
        ? 'AI thấy $so ${donVi[r['category_code']] ?? 'vật thể'}'
        : 'AI chưa nhận ra sự cố';
    return r['auto_approved'] == true ? '$phan, AI tự duyệt' : phan;
  }

  String _thoiGian(dynamic iso) {
    if (iso == null) return '';
    final t = DateTime.tryParse(iso.toString())?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  // [PHIÊN 16] Thẻ tổng quan trên đầu danh sách: tổng số + 3 con số chính (đếm chạy lên)
  Widget _tongQuan() {
    Widget o(String nhan, int so, Color mau) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoChay(
            so,
            kieu: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: mau, height: 1.1),
          ),
          const SizedBox(height: 2),
          Text(nhan, style: const TextStyle(fontSize: 12.5, color: Color(0xFFB7C2CC))),
        ],
      ),
    );
    return XuatHien(
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
        decoration: BoxDecoration(
          color: AppColors.nhua,
          borderRadius: BorderRadius.circular(AppTheme.boBang - 4),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SoChay(
                        _dem('tat_ca'),
                        kieu: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                          height: 1,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 3),
                        child: Text(
                          'báo cáo bạn đã gửi',
                          style: TextStyle(color: Color(0xFFB7C2CC), fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      o('Chờ duyệt', _dem('cho'), AppColors.vang),
                      o('Đã duyệt', _dem('duyet'), Colors.white),
                      o('Đã xử lý', _dem('xong'), const Color(0xFF6FD3A2)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4, child: VachKeDuong(day: 4, dai: 22, cach: 14)),
          ],
        ),
      ),
    );
  }

  // Hàng chip lọc trạng thái (có số lượng)
  Widget _hangLoc() => SizedBox(
    height: 44,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      itemCount: _cacLoc.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final (ma, ten) = _cacLoc[i];
        final so = _dem(ma);
        final chon = _loc == ma;
        return Center(
          child: NhanNhun(
            child: ChoiceChip(
              showCheckmark: false,
              label: Text(so > 0 && ma != 'tat_ca' ? '$ten  $so' : ten),
              selected: chon,
              onSelected: (_) => setState(() => _loc = ma),
            ),
          ),
        );
      },
    ),
  );

  Widget _trong({
    required IconData icon,
    required Color mau,
    required String tieuDe,
    required String moTa,
  }) => XuatHien(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 32),
      child: Column(
        children: [
          VongLan(mau: mau, size: 96, child: OBieuTuong(icon, mau, size: 64)),
          const SizedBox(height: 14),
          Text(
            tieuDe,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            moTa,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.chu2, height: 1.45),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ds = (_ds ?? []).where((r) => _loc == 'tat_ca' || _nhom(r) == _loc).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo của tôi'),
        actions: const [HelpButton(manHinh: 'lich_su')], // [PHIÊN 11]
      ),
      body: _ds == null
          // [PHIÊN 16] Đang tải: khung xương đúng bố cục thẻ thay cho vòng xoay
          ? const DanhSachXuong()
          : RefreshIndicator(
              onRefresh: _tai,
              child: _ds!.isEmpty
                  ? ListView(
                      children: [
                        _trong(
                          icon: _loi ? Icons.cloud_off_rounded : Icons.receipt_long_rounded,
                          mau: _loi ? AppColors.nguy : AppColors.xanh,
                          tieuDe: _loi ? 'Không tải được lịch sử' : 'Bạn chưa gửi báo cáo nào',
                          moTa: _loi
                              ? 'Kiểm tra kết nối mạng rồi kéo xuống để thử lại.'
                              : 'Gặp ổ gà, cây đổ hay đường nứt, hãy mở tab Báo cáo để gửi. '
                                    'Báo cáo của bạn sẽ hiện ở đây.',
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 4, bottom: 24),
                      itemCount: ds.length + 2 + (ds.isEmpty ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (i == 0) return _tongQuan();
                        if (i == 1) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _hangLoc(),
                          );
                        }
                        if (ds.isEmpty) {
                          return _trong(
                            icon: Icons.filter_alt_off_rounded,
                            mau: AppColors.chu2,
                            tieuDe: 'Không có báo cáo nào ở mục này',
                            moTa: 'Chọn "Tất cả" để xem toàn bộ báo cáo bạn đã gửi.',
                          );
                        }
                        final r = ds[i - 2];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          // Đổi bộ lọc thì các thẻ hiện lần lượt lại từ đầu
                          child: XuatHien.thuTu(
                            i - 2,
                            key: ValueKey('${_loc}_${r['_id'] ?? r['id'] ?? i}'),
                            child: _theBaoCao(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }

  // [PHIÊN 15] Thẻ báo cáo: ảnh bo góc bên trái, loại + mức, nhãn trạng thái, thời gian và địa chỉ
  Widget _theBaoCao(dynamic r) {
    final trangThai = _trangThai(r);
    final imageUrl = r['image_url'] != null ? AppConfig.imageUrl(r['image_url']) : null;
    final String diaChi = r['address_text'] ?? '';
    final int? soNguoi = r['report_count'];
    final tomTatAI = _tomTatAI(r);

    Widget dongPhu(IconData icon, String chu, {Color mau = AppColors.chu2}) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: mau),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              chu,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: mau),
            ),
          ),
        ],
      ),
    );

    return NhanNhun(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // [PHIÊN 14C] Bấm vào thẻ: mở bảng chi tiết, phiếu "Vẫn còn/Đã hết" xong thì tải lại danh sách
          onTap: () => hienChiTietBaoCao(
            context,
            Map<String, dynamic>.from(r),
            onThayDoi: () => _tai(imLang: true),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.boO),
                  child: SizedBox(
                    width: 78,
                    height: 78,
                    child: imageUrl == null
                        ? Container(color: AppColors.nen, child: const Icon(Icons.image_outlined))
                        : Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            // [PHIÊN 10] Ảnh gốc rất lớn, chỉ giải mã ở cỡ nhỏ cho vừa ô:
                            // nhẹ hơn nhiều, được giữ trong bộ nhớ đệm nên không còn lúc hiện lúc mất
                            cacheWidth: 300,
                            gaplessPlayback: true,
                            loadingBuilder: (c, child, tienDo) => tienDo == null
                                ? child
                                : Container(
                                    color: AppColors.nen,
                                    child: const Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    ),
                                  ),
                            errorBuilder: (c, e, st) => Container(
                              color: AppColors.nen,
                              child: const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                  ),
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
                              kCategoryNames[r['category_code']] ?? r['category_code'],
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                          if (r['severity'] != null) SeverityChip(severity: r['severity']),
                        ],
                      ),
                      const SizedBox(height: 6),
                      NhanTrangThai(trangThai.key, trangThai.value),
                      const SizedBox(height: 4),
                      dongPhu(Icons.schedule_rounded, _thoiGian(r['created_at'])),
                      if (diaChi.isNotEmpty) dongPhu(Icons.place_outlined, diaChi),
                      if (r['status'] == 'rejected' && r['reject_reason'] != null)
                        dongPhu(
                          Icons.info_outline_rounded,
                          'Lý do: ${r['reject_reason']}',
                          mau: AppColors.nguy,
                        ),
                      if (r['status'] != 'rejected' && soNguoi != null && soNguoi >= 2)
                        dongPhu(Icons.people_alt_outlined, '$soNguoi người cùng báo sự cố này'),
                      if (tomTatAI != null)
                        dongPhu(Icons.auto_awesome_rounded, tomTatAI, mau: AppColors.ngoc),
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