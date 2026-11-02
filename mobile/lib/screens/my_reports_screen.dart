import 'package:flutter/material.dart';
import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import '../widgets/severity_chip.dart';
import '../widgets/help_button.dart'; // [PHIÊN 11]
import '../widgets/report_detail_sheet.dart'; // [PHIÊN 14C]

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
    final phan = so > 0 ? 'AI thấy $so ${donVi[r['category_code']] ?? 'vật thể'}' : 'AI chưa nhận ra sự cố';
    return r['auto_approved'] == true ? '$phan · AI tự duyệt' : phan;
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
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: const [HelpButton(manHinh: 'lich_su')], // [PHIÊN 11]
      ),
      body: _ds == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _tai,
              child: _ds!.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(_loi
                              ? 'Không tải được, kéo xuống để thử lại'
                              : 'Bạn chưa gửi báo cáo nào'),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: _ds!.length,
                      itemBuilder: (_, i) => _theBaoCao(_ds![i]),
                    ),
            ),
    );
  }

  Widget _theBaoCao(dynamic r) {
    final trangThai = _trangThai(r);
    final imageUrl = r['image_url'] != null ? AppConfig.imageUrl(r['image_url']) : null;
    final String diaChi = r['address_text'] ?? '';
    final int? soNguoi = r['report_count'];
    final tomTatAI = _tomTatAI(r);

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
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: imageUrl == null
                      ? Container(color: Colors.grey.shade300, child: const Icon(Icons.image))
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          // [PHIÊN 10] Ảnh gốc rất lớn, chỉ giải mã ở cỡ nhỏ cho vừa ô 64x64:
                          // nhẹ hơn nhiều, được giữ trong bộ nhớ đệm nên không còn lúc hiện lúc mất
                          cacheWidth: 300,
                          gaplessPlayback: true,
                          loadingBuilder: (c, child, tienDo) => tienDo == null
                              ? child
                              : Container(
                                  color: Colors.grey.shade200,
                                  child: const Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                ),
                          errorBuilder: (c, e, st) => Container(
                            color: Colors.grey.shade300,
                            child: const Icon(Icons.broken_image),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(kCategoryIcons[r['category_code']] ?? Icons.report, size: 18),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            kCategoryNames[r['category_code']] ?? r['category_code'],
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (r['severity'] != null) SeverityChip(severity: r['severity']),
                      ],
                    ),
                    Text(_thoiGian(r['created_at']),
                        style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    if (diaChi.isNotEmpty)
                      Text(diaChi,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      trangThai.key,
                      style: TextStyle(color: trangThai.value, fontWeight: FontWeight.w600),
                    ),
                    if (r['status'] == 'rejected' && r['reject_reason'] != null)
                      Text('Lý do: ${r['reject_reason']}',
                          style: const TextStyle(color: Colors.red, fontSize: 12)),
                    if (r['status'] != 'rejected' && soNguoi != null && soNguoi >= 2)
                      Text('$soNguoi người cùng báo sự cố này',
                          style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    if (tomTatAI != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome, size: 13, color: Colors.teal),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(tomTatAI,
                                  style: const TextStyle(color: Colors.teal, fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // [PHIÊN 14C] Gợi ý bấm vào để xem chi tiết
              const Padding(
                padding: EdgeInsets.only(left: 4, top: 22),
                child: Icon(Icons.chevron_right, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}