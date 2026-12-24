import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_constants.dart';
import '../config.dart';
import '../services/api_service.dart';
import 'severity_chip.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import 'thong_bao_app.dart'; // [PHIÊN 16]

// [PHIÊN 14C] CHI TIẾT 1 BÁO CÁO trong Lịch sử báo cáo
// Bấm vào thẻ báo cáo thì bảng này trượt từ dưới lên (giống bảng sự cố trên bản đồ) nhưng đầy đủ hơn:
//   - Ảnh có khung AI khoanh từng vật thể (vd 3 ổ gà), bấm vào ảnh để phóng to
//   - Hành trình báo cáo: Gửi → AI kiểm tra → Duyệt → Xử lý, mỗi mốc có giờ và mất bao lâu
//   - Kết quả AI: loại nhận ra, số vật thể, diện tích, mức độ KNN và căn cứ
//   - Thông tin đã gửi, vị trí trên bản đồ nhỏ, phiếu "Vẫn còn / Đã hết"

Future<void> hienChiTietBaoCao(
  BuildContext context,
  Map<String, dynamic> r, {
  VoidCallback? onThayDoi,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (ctx, cuon) => _ChiTietBaoCao(r: r, cuon: cuon, onThayDoi: onThayDoi),
    ),
  );
}

// ===================== HÀM DÙNG CHUNG =====================

Map<String, dynamic> _m(dynamic x) => x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<dynamic> _l(dynamic x) => x is List ? x : const [];
double? _so(dynamic x) => (x as num?)?.toDouble();

String _hai(int n) => n.toString().padLeft(2, '0');

DateTime? _docGio(dynamic iso) => iso == null ? null : DateTime.tryParse(iso.toString())?.toLocal();

const List<String> _tenThu = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ nhật',
];

// "15:13 · Thứ Hai, 02/11/2026"
String _gioDayDu(DateTime t) =>
    '${_hai(t.hour)}:${_hai(t.minute)} · ${_tenThu[t.weekday - 1]}, '
    '${_hai(t.day)}/${_hai(t.month)}/${t.year}';

// "15:13 02/11/2026"
String _gioNgan(DateTime t) =>
    '${_hai(t.hour)}:${_hai(t.minute)} ${_hai(t.day)}/${_hai(t.month)}/${t.year}';

// Độ dài khoảng thời gian dễ đọc: "40 giây", "12 phút", "3 giờ 5 phút", "2 ngày 4 giờ"
String _khoang(Duration d) {
  if (d.isNegative) d = Duration.zero;
  if (d.inSeconds < 60) return '${math.max(d.inSeconds, 1)} giây';
  if (d.inMinutes < 60) return '${d.inMinutes} phút';
  if (d.inHours < 24) {
    final phut = d.inMinutes % 60;
    return '${d.inHours} giờ${phut > 0 ? ' $phut phút' : ''}';
  }
  final gio = d.inHours % 24;
  return '${d.inDays} ngày${gio > 0 ? ' $gio giờ' : ''}';
}

String _truoc(DateTime t) {
  final d = DateTime.now().difference(t);
  return d.inSeconds < 60 ? 'vừa xong' : '${_khoang(d)} trước';
}

// Đơn vị đếm theo loại: "3 ổ gà", "1 vùng sụt lún"
const Map<String, String> _donVi = {
  'pothole': 'ổ gà',
  'land_subsidence': 'vùng sụt lún',
  'fallen_tree': 'cây đổ',
  'road_crack': 'vết nứt',
};

// Vì sao báo cáo phải chờ kiểm duyệt viên duyệt (report.auto_decision)
const Map<String, String> _lyDoChoDuyet = {
  'no_detection': 'AI chưa nhận ra sự cố trong ảnh',
  'category_mismatch': 'loại bạn chọn khác loại AI nhận ra',
  'low_confidence': 'AI chưa đủ chắc chắn (độ tin cậy dưới 50%)',
  'severity_uncertain': 'AI chưa chắc về mức độ nguy hiểm', // [PHIÊN 27]
  'unsupported': 'AI chưa được huấn luyện nhận diện loại này',
  'ai_error': 'AI đang bận, chưa xem được ảnh',
};

// Trạng thái hiện tại của báo cáo nhìn từ người gửi: (chữ, màu)
(String, Color) trangThaiBaoCao(Map<String, dynamic> r) {
  if (r['status'] == 'rejected') return ('Bị từ chối', AppColors.nguy);
  if (r['status'] == 'pending_ai') return ('AI đang kiểm tra', AppColors.cam);
  if (r['status'] == 'pending_review') return ('Đang chờ duyệt', AppColors.cam);
  switch (r['incident_status']) {
    case 'resolved':
      return ('Đã xử lý', AppColors.tot);
    // [PHIÊN 21] Nhân viên hiện trường đang sửa / đã sửa xong chờ kiểm tra
    case 'in_progress':
      return ('Đang xử lý', const Color(0xFFB86E00));
    case 'pending_verification':
      return ('Đang nghiệm thu', AppColors.ngoc);
    case 'expired':
      return ('Đã hết hạn', AppColors.chu3);
    default:
      return r['status'] == 'resolved'
          ? ('Đã xử lý', AppColors.tot)
          : ('Đã duyệt, chờ xử lý', AppColors.xanh);
  }
}

// ===================== KẾT QUẢ AI CỦA 1 BÁO CÁO =====================
// Gom các con số AI đo được (báo cáo mới có khung vật thể; báo cáo cũ chỉ có đặc trưng hoặc lời giải thích)
class _KetQuaAI {
  final List<Map<String, dynamic>> khung; // mọi vật thể AI thấy
  final int? soVatThe; // số vật thể ĐÚNG loại người gửi chọn
  final double? dienTich; // tỉ lệ diện tích 0..1 của các vật thể đúng loại
  final double? tinCay; // độ tin cậy cao nhất 0..1 của vật thể đúng loại
  final String? loaiKhac; // AI thấy loại khác loại người gửi chọn
  final bool coKetQua;

  _KetQuaAI(this.khung, this.soVatThe, this.dienTich, this.tinCay, this.loaiKhac, this.coKetQua);

  factory _KetQuaAI.tu(Map<String, dynamic> r) {
    final ai = _m(r['ai']);
    final loai = r['category_code'];
    final khung = _l(ai['detections']).map(_m).toList();
    final dt = _m(ai['features']);
    final coKetQua = ai['score'] != null || r['auto_decision'] != null;

    int? so;
    double? dienTich;
    double? tinCay;
    if (ai['detections'] != null) {
      final dung = khung.where((k) => k['label'] == loai).toList();
      so = dung.length;
      tinCay = dung.isEmpty ? null : dung.map((k) => _so(k['confidence']) ?? 0).reduce(math.max);
      // Diện tích lấy từ đặc trưng KNN (đã cộng dồn, chặn trần 100%) nếu có
      dienTich =
          _so(dt['area_ratio']) ??
          (dung.isEmpty
              ? null
              : math.min(
                  1.0,
                  dung.fold<double>(0, (s, k) {
                    final b = _l(k['box']).map((v) => _so(v) ?? 0).toList();
                    return b.length == 4 ? s + (b[2] - b[0]) * (b[3] - b[1]) : s;
                  }),
                ));
    } else if (dt.isNotEmpty && dt['ai_ok'] == true) {
      so = (dt['count'] as num?)?.toInt();
      dienTich = _so(dt['area_ratio']);
      tinCay = _so(dt['confidence']);
    }

    final doan = ai['predicted_category']?.toString();
    final loaiKhac = (so == null || so == 0) && doan != null && doan.isNotEmpty && doan != loai
        ? doan
        : null;
    return _KetQuaAI(khung, so, dienTich, tinCay, loaiKhac, coKetQua);
  }

  // 1 câu tóm tắt kết quả AI
  String tomTat(Map<String, dynamic> r) {
    final loai = r['category_code'];
    if (r['status'] == 'pending_ai') return 'AI đang kiểm tra ảnh...';
    if (r['auto_decision'] == 'unsupported' || !kAiCategories.contains(loai)) {
      return '${kCategoryNames[loai] ?? 'Loại này'}: AI chưa được huấn luyện nhận diện, '
          'kiểm duyệt viên sẽ xem ảnh';
    }
    if (r['auto_decision'] == 'ai_error') return 'AI đang bận nên chưa xem được ảnh';
    if (!coKetQua) return 'Chưa có kết quả AI cho báo cáo này';
    if ((soVatThe ?? 0) > 0) {
      return 'AI nhận ra $soVatThe ${_donVi[loai] ?? 'vật thể'} trong ảnh'
          '${tinCay != null ? ' (tin cậy cao nhất ${(tinCay! * 100).round()}%)' : ''}';
    }
    if (loaiKhac != null) {
      return 'AI thấy ${kCategoryNames[loaiKhac] ?? loaiKhac}, khác loại bạn chọn';
    }
    if (soVatThe == null) return _m(r['ai'])['reason']?.toString() ?? 'Đã có kết quả AI';
    return 'AI chưa nhận ra sự cố trong ảnh';
  }
}

// ===================== BẢNG CHI TIẾT =====================

class _ChiTietBaoCao extends StatefulWidget {
  final Map<String, dynamic> r;
  final ScrollController cuon;
  final VoidCallback? onThayDoi;

  const _ChiTietBaoCao({required this.r, required this.cuon, this.onThayDoi});

  @override
  State<_ChiTietBaoCao> createState() => _ChiTietBaoCaoState();
}

class _ChiTietBaoCaoState extends State<_ChiTietBaoCao> {
  late final Map<String, dynamic> _r = Map<String, dynamic>.from(widget.r);
  late Map<String, dynamic> _sc = _m(_r['incident']);
  bool _dangGuiPhieu = false;

  Map<String, dynamic> get _ai => _m(_r['ai']);

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final kq = _KetQuaAI.tu(r);
    final tt = trangThaiBaoCao(r);
    final loaiChot = _sc['category_code'] ?? r['category_code'];
    final anh = _l(r['images']).map((e) => e.toString()).toList();
    if (anh.isEmpty && r['image_url'] != null) anh.add(r['image_url'].toString());

    // [PHIÊN 16] Các phần trong bảng chi tiết hiện lần lượt từ trên xuống
    return ListView(
      controller: widget.cuon,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: <Widget>[
        // ----- Tiêu đề: loại + mức độ -----
        Row(
          children: [
            // [PHIÊN 15] Ô biểu tượng + tên loại đậm, cùng kiểu với bảng trên bản đồ
            OBieuTuong(kCategoryIcons[loaiChot] ?? Icons.report, AppColors.nhua, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                kCategoryNames[loaiChot] ?? '$loaiChot',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (r['status'] != 'rejected')
              SeverityChip(
                severity: r['severity'],
                aiSeverity: _ai['severity'] ?? _sc['ai_severity'],
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _nhan(tt.$1, tt.$2),
            if (r['auto_approved'] == true)
              _nhan('AI tự duyệt', AppColors.ngoc, icon: Icons.auto_awesome_rounded),
            if ((r['report_count'] ?? 0) > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.people, size: 18, color: AppColors.chu3),
                  const SizedBox(width: 4),
                  Text('${r['report_count']} lượt báo cáo'),
                ],
              ),
          ],
        ),

        // ----- Bị từ chối: lý do -----
        if (r['status'] == 'rejected') ...[
          const SizedBox(height: 12),
          _hop(
            AppColors.nguy,
            Icons.cancel_outlined,
            'Lý do từ chối: ${r['reject_reason'] ?? 'không ghi lý do'}'
            '${r['auto_approved'] == true ? '\nAI đã tự duyệt báo cáo này trước đó nên bạn không bị tính vi phạm.' : ''}'
            // [PHIÊN 21] Chỉ lỗi cố ý mới tính vi phạm
            '${r['auto_approved'] != true && r['reject_code'] != null ? (r['violation_counted'] == true ? '\nBáo cáo này bị tính 1 vi phạm.' : '\nLỗi này không tính vi phạm.') : ''}',
          ),
        ],

        // ----- Ảnh có khung AI -----
        if (anh.isNotEmpty) ...[
          const SizedBox(height: 12),
          AnhKhungAI(
            url: AppConfig.imageUrl(anh.first),
            khung: kq.khung,
            coAnh: _m(_ai['image_size']),
            loaiChon: r['category_code'],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                (kq.soVatThe ?? 0) > 0 ? Icons.center_focus_strong : Icons.image_search,
                size: 16,
                color: AppColors.chu2,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  kq.tomTat(r),
                  style: const TextStyle(fontSize: 13, color: AppColors.chu),
                ),
              ),
            ],
          ),
          if (kq.khung.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 2, left: 22),
              child: Text(
                'Bấm vào ảnh để phóng to. Khung xanh là đúng loại bạn chọn, khung cam là loại khác.',
                style: TextStyle(fontSize: 11, color: AppColors.chu3),
              ),
            ),
          if (anh.length > 1) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: anh.length - 1,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () =>
                      _moAnh(context, AppConfig.imageUrl(anh[i + 1]), const [], const {}, null),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      AppConfig.imageUrl(anh[i + 1]),
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      cacheWidth: 200,
                      errorBuilder: (c, e, st) => Container(
                        width: 64,
                        color: AppColors.vien,
                        child: const Icon(Icons.broken_image),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],

        // ----- Hành trình báo cáo -----
        _tieuDe('Hành trình báo cáo'),
        _HanhTrinh(cacMoc: _cacMoc(kq)),

        // ----- Kết quả AI -----
        _tieuDe('AI phân tích'),
        _theAI(kq),

        // ----- Thông tin đã gửi -----
        _tieuDe('Thông tin bạn đã gửi'),
        _theThongTin(),

        // ----- Vị trí -----
        if (r['latitude'] != null && r['longitude'] != null) ...[
          _tieuDe('Vị trí'),
          _banDoNho(_so(r['latitude'])!, _so(r['longitude'])!, loaiChot),
        ],

        // ----- Phiếu "Vẫn còn / Đã hết" -----
        if (r['incident_status'] == 'approved' && r['incident_id'] != null) ...[
          _tieuDe('Sự cố này còn không?'),
          _phieu(),
        ],
      ].asMap().entries.map((e) => XuatHien.thuTu(e.key, doTruot: 12, child: e.value)).toList(),
    );
  }

  // ---------- Các mốc của hành trình ----------
  List<_Moc> _cacMoc(_KetQuaAI kq) {
    final r = _r;
    final gui = _docGio(r['created_at']);
    final duyet = _docGio(r['reviewed_at']);
    final xuLy = _docGio(_sc['resolved_at']);
    final cacMoc = <_Moc>[];

    // 1. Gửi
    cacMoc.add(
      _Moc(
        _TT.xong,
        Icons.send,
        'Bạn gửi báo cáo',
        gui == null ? null : _gioDayDu(gui),
        gui == null ? null : _truoc(gui),
      ),
    );

    // 2. AI kiểm tra
    final aiXong = r['status'] != 'pending_ai';
    cacMoc.add(
      _Moc(
        aiXong ? (kq.coKetQua ? _TT.xong : _TT.boQua) : _TT.dangLam,
        Icons.auto_awesome,
        aiXong ? 'AI kiểm tra ảnh' : 'AI đang kiểm tra ảnh',
        null,
        kq.tomTat(r),
      ),
    );

    // 3. Duyệt
    final sauKhiGui = (gui != null && duyet != null)
        ? ' · sau ${_khoang(duyet.difference(gui))}'
        : '';
    if (r['status'] == 'rejected') {
      cacMoc.add(
        _Moc(
          _TT.loi,
          Icons.cancel,
          'Bị từ chối',
          duyet == null ? null : _gioNgan(duyet),
          'Lý do: ${r['reject_reason'] ?? 'không ghi'}$sauKhiGui',
        ),
      );
      return cacMoc;
    }
    if (r['status'] == 'pending_ai') {
      cacMoc.add(
        _Moc(
          _TT.chua,
          Icons.verified_outlined,
          'Duyệt báo cáo',
          null,
          'AI chấm xong sẽ tự duyệt nếu nhận đúng loại bạn chọn',
        ),
      );
    } else if (r['status'] == 'pending_review') {
      final lyDo = _lyDoChoDuyet[r['auto_decision']];
      cacMoc.add(
        _Moc(
          _TT.dangLam,
          Icons.hourglass_top,
          'Chờ kiểm duyệt viên duyệt',
          null,
          lyDo != null
              ? 'Chuyển kiểm duyệt viên vì $lyDo'
              : 'Kiểm duyệt viên sẽ xem ảnh và mô tả của bạn',
        ),
      );
    } else if (r['auto_approved'] == true) {
      cacMoc.add(
        _Moc(
          _TT.xong,
          Icons.smart_toy,
          'AI tự duyệt',
          duyet == null ? null : _gioNgan(duyet),
          'AI nhận ra đúng loại bạn chọn nên duyệt ngay$sauKhiGui',
        ),
      );
    } else {
      final muc = kSeverityNames[r['severity']];
      cacMoc.add(
        _Moc(
          _TT.xong,
          Icons.verified_user,
          'Kiểm duyệt viên duyệt',
          duyet == null ? null : _gioNgan(duyet),
          '${muc != null ? 'Chốt mức $muc' : 'Đã xác nhận sự cố'}$sauKhiGui',
        ),
      );
    }

    // 4. Xử lý
    // [PHIÊN 21] Thêm 2 bước của nhân viên hiện trường: đang sửa, đã sửa xong chờ nghiệm thu
    final nhanViec = _docGio(_sc['assigned_at']);
    final guiNghiemThu = _docGio(_sc['completion_submitted_at']);
    switch (r['incident_status']) {
      case 'resolved':
        final quaNghiemThu = _sc['resolved_via'] == 'verification';
        cacMoc.add(
          _Moc(
            _TT.xong,
            Icons.task_alt,
            'Đã xử lý',
            xuLy == null ? null : _gioNgan(xuLy),
            '${_sc['resolved_by_people'] == true
                    ? 'Nhiều người dân xác nhận sự cố đã hết'
                    : quaNghiemThu
                    ? 'Nhân viên hiện trường đã sửa, ảnh sau khi sửa được kiểm tra đạt'
                    : 'Kiểm duyệt viên xác nhận đã khắc phục'}'
                '${gui != null && xuLy != null ? ' · ${_khoang(xuLy.difference(gui))} kể từ lúc bạn gửi' : ''}',
          ),
        );
      case 'in_progress':
        cacMoc.add(
          _Moc(
            _TT.dangLam,
            Icons.engineering,
            'Nhân viên đang xử lý',
            nhanViec == null ? null : _gioNgan(nhanViec),
            'Đã có nhân viên hiện trường nhận việc và đang khắc phục'
                '${nhanViec != null ? ' · đã ${_khoang(DateTime.now().difference(nhanViec))}' : ''}',
          ),
        );
      case 'pending_verification':
        cacMoc.add(
          _Moc(
            _TT.dangLam,
            Icons.fact_check,
            'Đã sửa xong, đang nghiệm thu',
            guiNghiemThu == null ? null : _gioNgan(guiNghiemThu),
            'Nhân viên đã gửi ảnh sau khi sửa, đang chờ kiểm tra lại',
          ),
        );
      case 'expired':
        cacMoc.add(
          _Moc(
            _TT.boQua,
            Icons.timer_off,
            'Đã hết hạn',
            null,
            'Sự cố đã tự đóng sau một thời gian',
          ),
        );
      default:
        if (r['status'] == 'confirmed') {
          cacMoc.add(
            _Moc(
              _TT.dangLam,
              Icons.construction,
              'Đang chờ xử lý',
              null,
              'Sự cố đang hiện trên bản đồ để mọi người tránh'
                  '${duyet != null ? ' · đã ${_khoang(DateTime.now().difference(duyet))}' : ''}',
            ),
          );
        } else {
          cacMoc.add(_Moc(_TT.chua, Icons.construction, 'Xử lý sự cố', null, null));
        }
    }
    return cacMoc;
  }

  // ---------- Thẻ "AI phân tích" ----------
  Widget _theAI(_KetQuaAI kq) {
    final r = _r;
    final loai = r['category_code'];
    final mucKnn = _ai['severity'];
    final tinCayKnn = _so(_ai['severity_confidence']);
    final lyDoKnn = _ai['severity_reason']?.toString() ?? '';
    // Câu "Căn cứ: ..." trong lời giải thích của KNN dễ hiểu với người dân hơn phần kỹ thuật
    final i = lyDoKnn.indexOf('Căn cứ:');
    final canCu = i >= 0 ? lyDoKnn.substring(i + 'Căn cứ:'.length).trim() : lyDoKnn;

    final dong = <Widget>[
      _dong(Icons.category_outlined, 'Loại AI nhận ra', () {
        if (r['status'] == 'pending_ai') return 'Đang kiểm tra...';
        if ((kq.soVatThe ?? 0) > 0) {
          return '${kCategoryNames[loai] ?? loai}'
              '${kq.tinCay != null ? ' · tin cậy ${(kq.tinCay! * 100).round()}%' : ''}';
        }
        if (kq.loaiKhac != null) {
          return '${kCategoryNames[kq.loaiKhac] ?? kq.loaiKhac} (khác loại bạn chọn)';
        }
        return kq.coKetQua ? 'Không nhận ra' : '—';
      }()),
      if ((kq.soVatThe ?? 0) > 0)
        _dong(
          Icons.center_focus_strong,
          'Số vật thể',
          '${kq.soVatThe} ${_donVi[loai] ?? 'vật thể'}',
        ),
      if (kq.dienTich != null && (kq.soVatThe ?? 0) > 0)
        _dong(Icons.crop_free, 'Chiếm diện tích ảnh', '${(kq.dienTich! * 100).round()}%'),
      if (kq.khung.length > (kq.soVatThe ?? 0))
        _dong(Icons.visibility_outlined, 'AI thấy thêm', _demLoaiKhac(kq.khung, loai)),
      if (mucKnn != null)
        _dong(
          Icons.speed,
          'Mức độ AI đánh giá',
          '${kSeverityNames[mucKnn] ?? mucKnn}'
              '${tinCayKnn != null ? ' · tin cậy ${(tinCayKnn * 100).round()}%' : ''}',
          mau: kSeverityColors[mucKnn],
        ),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...dong,
            if (mucKnn != null) ...[
              const SizedBox(height: 6),
              _thangMuc(r['severity'] ?? mucKnn),
              const SizedBox(height: 6),
              Text(
                r['severity'] != null && r['auto_approved'] != true
                    ? 'Mức chính thức do kiểm duyệt viên chốt: ${kSeverityNames[r['severity']]}'
                    : r['severity'] != null
                    ? 'Mức do AI tự đánh giá'
                    : 'Mức AI gợi ý, chờ kiểm duyệt viên chốt',
                style: const TextStyle(fontSize: 12, color: AppColors.chu2),
              ),
              if (canCu.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Căn cứ: $canCu',
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ),
            ],
            if (r['status'] == 'pending_review' && _lyDoChoDuyet[r['auto_decision']] != null) ...[
              const SizedBox(height: 8),
              _hop(
                AppColors.cam,
                Icons.admin_panel_settings,
                'Báo cáo chờ kiểm duyệt viên duyệt vì ${_lyDoChoDuyet[r['auto_decision']]}',
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _demLoaiKhac(List<Map<String, dynamic>> khung, dynamic loai) {
    final dem = <String, int>{};
    for (final k in khung) {
      final l = k['label']?.toString() ?? '';
      if (l != loai) dem[l] = (dem[l] ?? 0) + 1;
    }
    return dem.entries.map((e) => '${e.value} ${_donVi[e.key] ?? e.key}').join(', ');
  }

  // Thang 4 mức, ô của mức hiện tại tô màu đậm
  Widget _thangMuc(String muc) {
    return Row(
      children: [
        for (final m in kSeverityLevels)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                color: m == muc ? kSeverityColors[m] : kSeverityColors[m]!.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                kSeverityNames[m]!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: m == muc ? FontWeight.bold : FontWeight.w500,
                  color: m == muc ? Colors.white : kSeverityColors[m],
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ---------- Thẻ "Thông tin bạn đã gửi" ----------
  Widget _theThongTin() {
    final r = _r;
    final gui = _docGio(r['created_at']);
    final String moTa = (r['description'] ?? '').toString().trim();
    final String diaChi = (r['address_text'] ?? '').toString();
    final loaiGui = r['category_code'];
    final loaiChot = _sc['category_code'];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (gui != null) _dong(Icons.schedule, 'Gửi lúc', '${_gioDayDu(gui)}\n${_truoc(gui)}'),
            _dong(Icons.category, 'Loại bạn chọn', kCategoryNames[loaiGui] ?? '$loaiGui'),
            if (loaiChot != null && loaiChot != loaiGui)
              _dong(
                Icons.swap_horiz,
                'Kiểm duyệt viên đổi thành',
                kCategoryNames[loaiChot] ?? '$loaiChot',
                mau: AppColors.cam,
              ),
            if (r['user_answer'] != null)
              _dong(
                Icons.help_outline,
                'Câu trả lời',
                kAnswerNames[r['user_answer']] ?? '${r['user_answer']}',
              ),
            _dong(Icons.notes, 'Mô tả', moTa.isEmpty ? 'Không có' : moTa),
            if (diaChi.isNotEmpty) _dong(Icons.location_on_outlined, 'Địa chỉ', diaChi),
            if ((r['report_count'] ?? 0) >= 2)
              _dong(
                Icons.groups_outlined,
                'Cùng báo sự cố này',
                '${r['report_count']} người (kể cả bạn)',
              ),
            _dong(
              Icons.tag,
              'Mã báo cáo',
              '#${r['id'].toString().substring(math.max(0, r['id'].toString().length - 6)).toUpperCase()}',
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Bản đồ nhỏ ----------
  Widget _banDoNho(double lat, double lng, dynamic loai) {
    final diem = LatLng(lat, lng);
    final mau = kSeverityColors[_r['severity'] ?? _ai['severity']] ?? AppColors.xanh;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.boO),
          child: SizedBox(
            height: 160,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: diem,
                initialZoom: 16,
                // Bản đồ tĩnh: không kéo được, để cuộn bảng không bị vướng
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'vn.edu.vlu.cityscan',
                  fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: diem,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: mau,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                        ),
                        child: Icon(
                          kCategoryIcons[loai] ?? Icons.report,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
            style: const TextStyle(color: AppColors.chu3, fontSize: 12),
          ),
        ),
      ],
    );
  }

  // ---------- Phiếu "Vẫn còn / Đã hết" ----------
  Widget _phieu() {
    final cuaToi = _sc['my_vote'];
    Widget nut(String giaTri, IconData icon, String chu, int so) {
      final chon = cuaToi == giaTri;
      final noiDung = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(chon ? Icons.check_circle : icon, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text('$chu ($so)', overflow: TextOverflow.ellipsis)),
        ],
      );
      return Expanded(
        child: chon
            ? FilledButton.tonal(
                onPressed: _dangGuiPhieu ? null : () => _guiPhieu(giaTri),
                child: noiDung,
              )
            : OutlinedButton(
                onPressed: _dangGuiPhieu ? null : () => _guiPhieu(giaTri),
                child: noiDung,
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            nut(
              'still',
              Icons.report_problem,
              'Vẫn còn',
              (_sc['still_count'] as num?)?.toInt() ?? 0,
            ),
            const SizedBox(width: 8),
            nut(
              'gone',
              Icons.check_circle_outline,
              'Đã hết',
              (_sc['gone_count'] as num?)?.toInt() ?? 0,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          cuaToi == null
              ? 'Đi ngang qua chỗ này? Hãy cập nhật để mọi người biết'
              : 'Bạn đã chọn "${cuaToi == 'still' ? 'Vẫn còn' : 'Đã hết'}". Bấm nút còn lại để đổi',
          style: const TextStyle(fontSize: 12, color: AppColors.chu3),
        ),
      ],
    );
  }

  Future<void> _guiPhieu(String giaTri) async {
    final id = _r['incident_id']?.toString();
    if (id == null || _sc['my_vote'] == giaTri) return;
    setState(() => _dangGuiPhieu = true);
    final kq = await ApiService.voteIncident(id, giaTri);
    if (!mounted) return;
    hienThongBaoNhanh(
      context,
      kq['message'] ?? '',
      loai: kq['success'] == true ? LoaiThongBao.thanhCong : LoaiThongBao.loi,
    );
    setState(() {
      _dangGuiPhieu = false;
      if (kq['success'] == true) {
        // Cập nhật số phiếu ngay trên bảng (phiếu cũ của mình chuyển sang lựa chọn mới)
        final sc = Map<String, dynamic>.from(_sc);
        final cu = sc['my_vote'];
        if (cu != null) {
          sc['${cu}_count'] = math.max(0, ((sc['${cu}_count'] as num?) ?? 0).toInt() - 1);
        }
        sc['${giaTri}_count'] = ((sc['${giaTri}_count'] as num?) ?? 0).toInt() + 1;
        sc['my_vote'] = giaTri;
        _sc = sc;
      }
    });
    // Tải lại danh sách (sự cố có thể vừa tự đóng)
    if (kq['success'] == true) widget.onThayDoi?.call();
  }

  // ---------- Thành phần nhỏ ----------
  Widget _tieuDe(String chu) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      chu,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: -0.2),
    ),
  );

  Widget _nhan(String chu, Color mau, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: mau.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: mau), const SizedBox(width: 4)],
        Text(
          chu,
          style: TextStyle(fontSize: 13, color: mau, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _hop(Color mau, IconData icon, String chu) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: mau.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(AppTheme.boO),
      border: Border.all(color: mau.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: mau),
        const SizedBox(width: 8),
        Expanded(child: Text(chu, style: const TextStyle(fontSize: 13, height: 1.35))),
      ],
    ),
  );

  // 1 dòng: icon · nhãn (xám, cột trái) · giá trị
  Widget _dong(IconData icon, String nhan, String giaTri, {Color? mau}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.chu3),
        const SizedBox(width: 8),
        SizedBox(
          width: 118,
          child: Text(nhan, style: const TextStyle(fontSize: 13, color: AppColors.chu2)),
        ),
        Expanded(
          child: Text(
            giaTri,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: mau ?? AppColors.chu,
            ),
          ),
        ),
      ],
    ),
  );
}

// ===================== HÀNH TRÌNH (dòng thời gian dọc) =====================

enum _TT { xong, dangLam, loi, chua, boQua }

class _Moc {
  final _TT tt;
  final IconData icon;
  final String tieuDe;
  final String? gio;
  final String? chiTiet;
  const _Moc(this.tt, this.icon, this.tieuDe, this.gio, this.chiTiet);
}

class _HanhTrinh extends StatelessWidget {
  final List<_Moc> cacMoc;
  const _HanhTrinh({required this.cacMoc});

  static Color _mau(_TT tt) => switch (tt) {
    _TT.xong => AppColors.tot,
    _TT.dangLam => AppColors.cam,
    _TT.loi => AppColors.nguy,
    _TT.boQua => AppColors.chu2,
    _TT.chua => AppColors.chu3,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(cacMoc.length, (i) {
        final m = cacMoc[i];
        final cuoi = i == cacMoc.length - 1;
        final mau = _mau(m.tt);
        final mo = m.tt == _TT.chua;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 30,
                child: Column(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: mo
                            ? Colors.white
                            : mau.withValues(alpha: m.tt == _TT.dangLam ? 0.15 : 1),
                        shape: BoxShape.circle,
                        border: Border.all(color: mau, width: 2),
                      ),
                      child: Icon(
                        m.tt == _TT.xong
                            ? Icons.check
                            : m.tt == _TT.loi
                            ? Icons.close
                            : m.icon,
                        size: 15,
                        color: mo || m.tt == _TT.dangLam ? mau : Colors.white,
                      ),
                    ),
                    if (!cuoi)
                      Expanded(
                        child: Container(
                          width: 2,
                          color: m.tt == _TT.xong ? AppColors.tot : AppColors.vien,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: cuoi ? 0 : 14, top: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              m.tieuDe,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: mo ? AppColors.chu3 : AppColors.chu,
                              ),
                            ),
                          ),
                          if (m.tt == _TT.dangLam)
                            Text(
                              'Hiện tại',
                              style: TextStyle(
                                fontSize: 11,
                                color: mau,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                      if (m.gio != null)
                        Text(m.gio!, style: const TextStyle(fontSize: 12, color: AppColors.chu3)),
                      if (m.chiTiet != null && m.chiTiet!.isNotEmpty)
                        Text(
                          m.chiTiet!,
                          style: TextStyle(
                            fontSize: 12,
                            color: mo ? AppColors.chu3 : AppColors.chu,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ===================== ẢNH CÓ KHUNG AI =====================
// Vẽ khung các vật thể AI nhận diện lên ảnh. Tọa độ khung là 0..1 theo ảnh AI đã xoay đúng chiều;
// nếu tỉ lệ ảnh app tải về khác ảnh AI xem (ảnh bị xoay khác) thì không vẽ khung để tránh lệch
class AnhKhungAI extends StatefulWidget {
  final String url;
  final List<Map<String, dynamic>> khung;
  final Map<String, dynamic> coAnh; // {width, height} ảnh AI đã xem
  final dynamic loaiChon;
  final double caoToiDa;

  const AnhKhungAI({
    super.key,
    required this.url,
    required this.khung,
    required this.coAnh,
    required this.loaiChon,
    this.caoToiDa = 300,
  });

  @override
  State<AnhKhungAI> createState() => _AnhKhungAIState();
}

class _AnhKhungAIState extends State<AnhKhungAI> {
  late final ImageProvider _anh = ResizeImage.resizeIfNeeded(1200, null, NetworkImage(widget.url));
  ImageStream? _luong;
  late final ImageStreamListener _nghe = ImageStreamListener(
    (info, _) {
      if (mounted) setState(() => _tiLe = info.image.width / info.image.height);
    },
    onError: (e, st) {
      if (mounted) setState(() => _loi = true);
    },
  );
  double? _tiLe;
  bool _loi = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _luong?.removeListener(_nghe);
    _luong = _anh.resolve(createLocalImageConfiguration(context))..addListener(_nghe);
  }

  @override
  void dispose() {
    _luong?.removeListener(_nghe);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loi) {
      return Container(
        height: 120,
        decoration: BoxDecoration(
          color: AppColors.vien,
          borderRadius: BorderRadius.circular(AppTheme.boO),
        ),
        child: const Center(child: Text('Không tải được ảnh')),
      );
    }
    if (_tiLe == null) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: AppColors.vien,
          borderRadius: BorderRadius.circular(AppTheme.boO),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final veKhung = _khopTiLe(_tiLe!, widget.coAnh) ? widget.khung : const <Map<String, dynamic>>[];
    return GestureDetector(
      onTap: () => _moAnh(context, widget.url, veKhung, widget.coAnh, widget.loaiChon),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.caoToiDa),
          child: AspectRatio(
            aspectRatio: _tiLe!,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.boO),
              child: _AnhVaKhung(anh: _anh, khung: veKhung, loaiChon: widget.loaiChon),
            ),
          ),
        ),
      ),
    );
  }
}

bool _khopTiLe(double tiLeAnh, Map<String, dynamic> coAnh) {
  final w = _so(coAnh['width']);
  final h = _so(coAnh['height']);
  if (w == null || h == null || w <= 0 || h <= 0) return false;
  return ((w / h) - tiLeAnh).abs() / tiLeAnh < 0.03;
}

class _AnhVaKhung extends StatelessWidget {
  final ImageProvider anh;
  final List<Map<String, dynamic>> khung;
  final dynamic loaiChon;
  const _AnhVaKhung({required this.anh, required this.khung, required this.loaiChon});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(image: anh, fit: BoxFit.fill, gaplessPlayback: true),
        if (khung.isNotEmpty) CustomPaint(painter: _VeKhung(khung, loaiChon)),
      ],
    );
  }
}

class _VeKhung extends CustomPainter {
  final List<Map<String, dynamic>> khung;
  final dynamic loaiChon;
  _VeKhung(this.khung, this.loaiChon);

  static const Color _dung = Color(0xFF00E676); // đúng loại người gửi chọn
  static const Color _khac = Color(0xFFFF9100); // loại khác

  @override
  void paint(Canvas canvas, Size size) {
    final net = (size.shortestSide / 160).clamp(1.5, 3.5);
    for (final k in khung) {
      final b = _l(k['box']).map((v) => _so(v) ?? 0).toList();
      if (b.length != 4) continue;
      final mau = k['label'] == loaiChon ? _dung : _khac;
      final hop = Rect.fromLTRB(
        b[0] * size.width,
        b[1] * size.height,
        b[2] * size.width,
        b[3] * size.height,
      );
      canvas.drawRect(
        hop,
        Paint()
          ..color = mau
          ..style = PaintingStyle.stroke
          ..strokeWidth = net,
      );

      // Nhãn "Ổ gà 87%" ở góc trên khung
      final chu = TextPainter(
        text: TextSpan(
          text:
              '${kCategoryNames[k['label']] ?? k['label']} ${((_so(k['confidence']) ?? 0) * 100).round()}%',
          style: TextStyle(
            color: Colors.black,
            fontSize: (size.shortestSide / 26).clamp(9.0, 14.0),
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final y = hop.top - chu.height - 2 >= 0 ? hop.top - chu.height - 2 : hop.top;
      final x = math.min(hop.left, size.width - chu.width - 4).clamp(0.0, size.width).toDouble();
      canvas.drawRect(Rect.fromLTWH(x, y, chu.width + 4, chu.height + 2), Paint()..color = mau);
      chu.paint(canvas, Offset(x + 2, y + 1));
    }
  }

  @override
  bool shouldRepaint(covariant _VeKhung old) => old.khung != khung || old.loaiChon != loaiChon;
}

// Xem ảnh toàn màn hình: chụm 2 ngón để phóng to, bật/tắt khung AI
void _moAnh(
  BuildContext context,
  String url,
  List<Map<String, dynamic>> khung,
  Map<String, dynamic> coAnh,
  dynamic loaiChon,
) {
  Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _XemAnh(url: url, khung: khung, loaiChon: loaiChon),
    ),
  );
}

class _XemAnh extends StatefulWidget {
  final String url;
  final List<Map<String, dynamic>> khung;
  final dynamic loaiChon;
  const _XemAnh({required this.url, required this.khung, required this.loaiChon});

  @override
  State<_XemAnh> createState() => _XemAnhState();
}

class _XemAnhState extends State<_XemAnh> {
  late final ImageProvider _anh = NetworkImage(widget.url);
  bool _hienKhung = true;
  double? _tiLe;
  ImageStream? _luong;
  late final ImageStreamListener _nghe = ImageStreamListener((info, _) {
    if (mounted) setState(() => _tiLe = info.image.width / info.image.height);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _luong?.removeListener(_nghe);
    _luong = _anh.resolve(createLocalImageConfiguration(context))..addListener(_nghe);
  }

  @override
  void dispose() {
    _luong?.removeListener(_nghe);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.khung.isEmpty ? 'Ảnh hiện trường' : 'AI nhận diện ${widget.khung.length} vật thể',
        ),
        actions: [
          if (widget.khung.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _hienKhung = !_hienKhung),
              icon: Icon(_hienKhung ? Icons.visibility_off : Icons.visibility, color: Colors.white),
              label: Text(
                _hienKhung ? 'Ẩn khung' : 'Hiện khung',
                style: const TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: Center(
        child: _tiLe == null
            ? const CircularProgressIndicator(color: Colors.white)
            : InteractiveViewer(
                maxScale: 5,
                child: AspectRatio(
                  aspectRatio: _tiLe!,
                  child: _AnhVaKhung(
                    anh: _anh,
                    khung: _hienKhung ? widget.khung : const [],
                    loaiChon: widget.loaiChon,
                  ),
                ),
              ),
      ),
    );
  }
}
