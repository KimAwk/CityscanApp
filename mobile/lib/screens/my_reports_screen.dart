import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../widgets/report_detail_sheet.dart'; // [PHIÊN 14C]
import '../theme/app_theme.dart'; // [PHIÊN 15]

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
      'landslide': 'vùng sụt lở',
      'fallen_tree': 'cây đổ',
      'crack': 'vết nứt',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo của tôi'),
        actions: const [HelpButton(manHinh: 'lich_su')], // [PHIÊN 11]
      ),
      body: _ds == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _tai,
              child: _ds!.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(32),
                      children: [
                        const SizedBox(height: 60),
                        Center(
                          child: OBieuTuong(
                            _loi ? Icons.cloud_off_rounded : Icons.receipt_long_rounded,
                            _loi ? AppColors.nguy : AppColors.chu2,
                            size: 64,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _loi ? 'Không tải được lịch sử' : 'Bạn chưa gửi báo cáo nào',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _loi
                              ? 'Kiểm tra kết nối mạng rồi kéo xuống để thử lại.'
                              : 'Gặp ổ gà, cây đổ hay đường nứt, hãy mở tab Báo cáo để gửi. '
                                    'Báo cáo của bạn sẽ hiện ở đây.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.chu2),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
                      itemCount: _ds!.length,
                      itemBuilder: (_, i) => _theBaoCao(_ds![i]),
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

    return Card(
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
    );
  }
}