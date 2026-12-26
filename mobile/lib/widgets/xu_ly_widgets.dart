import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../config.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'thong_bao_app.dart';

// [PHIÊN 21] KHỐI GIAO DIỆN DÙNG CHUNG CHO LUỒNG XỬ LÝ + NGHIỆM THU
// Dùng ở màn Nhân viên hiện trường, Duyệt / Nghiệm thu (Kiểm duyệt viên), Điều phối (Kiểm duyệt viên):
//   - HanXuLyChip      : "Còn 5 giờ" / "Quá hạn 3 giờ" theo hạn xử lý của mức độ
//   - TheTruocSau      : so ảnh người dân chụp (trước) với ảnh nhân viên chụp sau khi sửa
//   - AiKiemLaiNhan    : kết quả AI chạy lại trên ảnh sau sửa
//   - hienChonLyDoTuChoi: chọn lý do từ chối chuẩn, thấy rõ lý do nào tính vi phạm
//   - hienNhapLyDo     : hộp nhập lý do (không đạt, thu hồi, mở khóa...)
//   - hienChonNhanVien : Kiểm duyệt viên chọn nhân viên để giao việc (kèm khối lượng việc)

DateTime? docGio(dynamic iso) => iso == null ? null : DateTime.tryParse(iso.toString())?.toLocal();

String hai(int n) => n.toString().padLeft(2, '0');

String gioNgan(DateTime? t) {
  if (t == null) return '';
  return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}';
}

// 95 phút -> "1 giờ 35 phút"; 50 giờ -> "2 ngày 2 giờ"
String khoangThoiGian(Duration d) {
  final phut = d.inMinutes.abs();
  if (phut < 60) return '${phut < 1 ? 1 : phut} phút';
  if (phut < 24 * 60) {
    final p = phut % 60;
    return '${phut ~/ 60} giờ${p >= 5 && phut < 6 * 60 ? ' $p phút' : ''}';
  }
  final ngay = phut ~/ (24 * 60);
  final gio = (phut % (24 * 60)) ~/ 60;
  return '$ngay ngày${gio > 0 ? ' $gio giờ' : ''}';
}

// ===================== HẠN XỬ LÝ =====================
// Viên hiện còn bao lâu / đã quá hạn bao lâu. Gấp (dưới 6 giờ) màu cam, quá hạn màu đỏ
class HanXuLyChip extends StatelessWidget {
  final dynamic deadlineAt;
  final bool overdue;
  final bool lon; // to hơn (đầu màn chi tiết)
  const HanXuLyChip({super.key, required this.deadlineAt, this.overdue = false, this.lon = false});

  @override
  Widget build(BuildContext context) {
    final han = docGio(deadlineAt);
    if (han == null) return const SizedBox.shrink();
    final con = han.difference(DateTime.now());
    final qua = overdue || con.isNegative;
    final gap = !qua && con.inHours < 6;
    final mau = qua ? AppColors.nguy : (gap ? AppColors.cam : AppColors.xanh);
    final chu = qua ? 'Quá hạn ${khoangThoiGian(con)}' : 'Còn ${khoangThoiGian(con)}';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: lon ? 12 : 9, vertical: lon ? 6 : 3.5),
      decoration: BoxDecoration(
        color: qua ? AppColors.nguy : mau.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            qua ? Icons.alarm_rounded : Icons.schedule_rounded,
            size: lon ? 17 : 14,
            color: qua ? Colors.white : mau,
          ),
          const SizedBox(width: 4),
          Text(
            chu,
            style: TextStyle(
              fontSize: lon ? 13.5 : 12,
              fontWeight: FontWeight.w800,
              color: qua ? Colors.white : mau,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== AI KIỂM LẠI ẢNH SAU SỬA =====================
class AiKiemLaiNhan extends StatelessWidget {
  final String? aiStatus; // checking | clear | still_detected | error | unsupported
  final dynamic confidence;
  const AiKiemLaiNhan({super.key, required this.aiStatus, this.confidence});

  @override
  Widget build(BuildContext context) {
    final tinCay = (confidence as num?) == null ? '' : ' ${((confidence as num) * 100).round()}%';
    final (String chu, Color mau, IconData icon) = switch (aiStatus) {
      'clear' => ('AI không còn thấy sự cố', AppColors.tot, Icons.verified_rounded),
      'still_detected' => ('AI vẫn thấy sự cố$tinCay', AppColors.nguy, Icons.report_rounded),
      'checking' => ('AI đang kiểm tra ảnh...', AppColors.ngoc, Icons.auto_awesome_rounded),
      'unsupported' => ('AI chưa học loại này', AppColors.chu2, Icons.auto_awesome_outlined),
      _ => ('AI chưa kiểm tra được', AppColors.chu2, Icons.auto_awesome_outlined),
    };
    return NhanTrangThai(chu, mau, icon: icon);
  }
}

// ===================== XEM ẢNH TOÀN MÀN HÌNH =====================
void moXemAnh(BuildContext context, String duongDan, {String tieuDe = 'Ảnh hiện trường'}) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(tieuDe),
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Image.network(
              AppConfig.imageUrl(duongDan),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('Không tải được ảnh', style: TextStyle(color: Colors.white)),
            ),
          ),
        ),
      ),
    ),
  );
}

// Ảnh mạng bo góc, bấm để phóng to
class AnhBo extends StatelessWidget {
  final String? duongDan;
  final double? width;
  final double height;
  final double bo;
  final String tieuDe;
  const AnhBo({
    super.key,
    required this.duongDan,
    this.width,
    required this.height,
    this.bo = AppTheme.boO,
    this.tieuDe = 'Ảnh hiện trường',
  });

  @override
  Widget build(BuildContext context) {
    final rong = Container(
      width: width,
      height: height,
      color: AppColors.vien,
      child: const Icon(Icons.image_not_supported_outlined, color: AppColors.chu3),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(bo),
      child: duongDan == null
          ? rong
          : GestureDetector(
              onTap: () => moXemAnh(context, duongDan!, tieuDe: tieuDe),
              child: Image.network(
                AppConfig.imageUrl(duongDan!),
                width: width,
                height: height,
                fit: BoxFit.cover,
                cacheHeight: (height * 3).round(),
                loadingBuilder: (c, child, p) =>
                    p == null ? child : KhoiXuong(cao: height, rong: width),
                errorBuilder: (_, _, _) => rong,
              ),
            ),
    );
  }
}

// ===================== SO ẢNH TRƯỚC / SAU =====================
// Trái: ảnh người dân chụp lúc báo. Phải: ảnh nhân viên chụp tại chỗ sau khi sửa.
// Dưới: AI kiểm lại, khoảng cách GPS tới vị trí sự cố, ghi chú của nhân viên
class TheTruocSau extends StatelessWidget {
  final String? anhTruoc;
  final List<dynamic> anhSau;
  final String? aiStatus;
  final dynamic aiConfidence;
  final dynamic distanceM;
  final String note;
  final dynamic submittedAt;
  final double cao;

  const TheTruocSau({
    super.key,
    required this.anhTruoc,
    required this.anhSau,
    this.aiStatus,
    this.aiConfidence,
    this.distanceM,
    this.note = '',
    this.submittedAt,
    this.cao = 170,
  });

  Widget _nhanGoc(String chu, Color nen, Color mauChu) => Positioned(
    left: 8,
    top: 8,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: nen, borderRadius: BorderRadius.circular(8)),
      child: Text(
        chu,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: mauChu),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final met = (distanceM as num?)?.round();
    final sau = anhSau.isEmpty ? null : anhSau.first.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: cao,
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    AnhBo(duongDan: anhTruoc, height: cao, tieuDe: 'Trước: ảnh người dân báo'),
                    _nhanGoc('TRƯỚC', AppColors.nhua.withValues(alpha: 0.82), Colors.white),
                  ],
                ),
              ),
              // Vạch kẻ đường ngăn giữa 2 ảnh
              const SizedBox(width: 10, child: VachKeDuong(doc: true, day: 3, dai: 10, cach: 7)),
              Expanded(
                child: Stack(
                  children: [
                    AnhBo(duongDan: sau, height: cao, tieuDe: 'Sau: ảnh nhân viên chụp'),
                    _nhanGoc('SAU', AppColors.vang, AppColors.nhua),
                    if (anhSau.length > 1)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.nhua.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+${anhSau.length - 1} ảnh',
                            style: const TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (anhSau.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: anhSau
                  .skip(1)
                  .map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: AnhBo(duongDan: a.toString(), width: 56, height: 56, bo: 10),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (aiStatus != null) AiKiemLaiNhan(aiStatus: aiStatus, confidence: aiConfidence),
            if (met != null)
              NhanTrangThai(
                'Chụp cách vị trí sự cố $met m',
                met <= kBanKinhNghiemThu ? AppColors.tot : AppColors.cam,
                icon: Icons.gps_fixed_rounded,
              ),
            if (docGio(submittedAt) != null)
              NhanTrangThai(
                'Gửi lúc ${gioNgan(docGio(submittedAt))}',
                AppColors.chu2,
                icon: Icons.schedule_send_rounded,
              ),
          ],
        ),
        if (note.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.nen,
              borderRadius: BorderRadius.circular(AppTheme.boO),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.sticky_note_2_outlined, size: 17, color: AppColors.chu2),
                const SizedBox(width: 6),
                Expanded(child: Text(note, style: const TextStyle(fontSize: 13))),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ===================== NGƯỜI GIỮ VIỆC =====================
class NguoiNhanViec extends StatelessWidget {
  final dynamic nguoi; // {id, name, username, avatar_url}
  final String? phu;
  const NguoiNhanViec({super.key, required this.nguoi, this.phu});

  @override
  Widget build(BuildContext context) {
    final ten = (nguoi?['name'] ?? '').toString();
    final anh = (nguoi?['avatar_url'] ?? '').toString();
    const mau = Color(0xFFEE8A1E);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: mau.withValues(alpha: 0.16),
          backgroundImage: anh.isEmpty ? null : NetworkImage(AppConfig.imageUrl(anh)),
          child: anh.isEmpty
              ? Text(
                  ten.isEmpty ? '?' : ten[0].toUpperCase(),
                  style: const TextStyle(color: mau, fontWeight: FontWeight.w800, fontSize: 12),
                )
              : null,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ten,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              if (phu != null)
                Text(phu!, style: const TextStyle(fontSize: 11.5, color: AppColors.chu3)),
            ],
          ),
        ),
      ],
    );
  }
}

// ===================== LÝ DO TỪ CHỐI CHUẨN =====================
// Khớp backend/src/config/violations.js. counted: 'always' | 'if_ai_warned' | 'never'
const List<(String, String, String, IconData)> kLyDoTuChoi = [
  (
    'fake_image',
    'Ảnh không phải hiện trường / ảnh giả',
    'always',
    Icons.image_not_supported_rounded,
  ),
  ('spam', 'Gửi rác, spam', 'always', Icons.block_rounded),
  ('false_location', 'Sai vị trí sự cố', 'always', Icons.wrong_location_rounded),
  ('wrong_type', 'Sai loại sự cố', 'always', Icons.category_rounded), // [PHIÊN 27] luôn tính vi phạm
  ('duplicate', 'Trùng sự cố đã có', 'never', Icons.copy_all_rounded),
  ('already_resolved', 'Sự cố đã được xử lý', 'never', Icons.task_alt_rounded),
  ('insufficient_info', 'Thiếu thông tin, ảnh không rõ', 'never', Icons.blur_on_rounded),
];

// Hiện bảng chọn lý do. aiDaCanhBao: null = nhiều báo cáo (không biết chung),
// true/false = báo cáo này người gửi đã / chưa được AI cảnh báo chọn khác loại
// Trả về (mã lý do, ghi chú) hoặc null nếu hủy
Future<(String, String)?> hienChonLyDoTuChoi(
  BuildContext context, {
  required String tieuDe,
  bool? aiDaCanhBao,
  int soBaoCao = 1,
  bool aiDaTuDuyet = false,
}) {
  return showModalBottomSheet<(String, String)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _BangLyDo(
      tieuDe: tieuDe,
      aiDaCanhBao: aiDaCanhBao,
      soBaoCao: soBaoCao,
      aiDaTuDuyet: aiDaTuDuyet,
    ),
  );
}

class _BangLyDo extends StatefulWidget {
  final String tieuDe;
  final bool? aiDaCanhBao;
  final int soBaoCao;
  final bool aiDaTuDuyet;
  const _BangLyDo({
    required this.tieuDe,
    required this.aiDaCanhBao,
    required this.soBaoCao,
    required this.aiDaTuDuyet,
  });

  @override
  State<_BangLyDo> createState() => _BangLyDoState();
}

class _BangLyDoState extends State<_BangLyDo> {
  String? _chon;
  final _ghiChu = TextEditingController();

  @override
  void dispose() {
    _ghiChu.dispose();
    super.dispose();
  }

  // Lý do này có tính vi phạm không: true / false / null (tùy từng báo cáo)
  bool? _tinh(String counted) {
    if (widget.aiDaTuDuyet) return false;
    if (counted == 'always') return true;
    if (counted == 'never') return false;
    return widget.aiDaCanhBao;
  }

  Widget _the(String ma, String ten, String counted, IconData icon) {
    final chon = _chon == ma;
    final tinh = _tinh(counted);
    final (String nhan, Color mau) = switch (tinh) {
      true => ('Tính vi phạm', AppColors.nguy),
      false => ('Không tính vi phạm', AppColors.tot),
      null => ('Chỉ tính nếu AI đã cảnh báo', AppColors.cam),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NhanNhun(
        child: AnimatedContainer(
          duration: Nhip.nhanh,
          decoration: BoxDecoration(
            color: chon ? AppColors.xanhNhat : Colors.white,
            borderRadius: BorderRadius.circular(AppTheme.boO),
            border: Border.all(
              color: chon ? AppColors.xanh : AppColors.vien,
              width: chon ? 1.8 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.boO),
            onTap: () => setState(() => _chon = ma),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
              child: Row(
                children: [
                  OBieuTuong(icon, chon ? AppColors.xanh : AppColors.chu2, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ten,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              tinh == false ? Icons.check_circle_outline : Icons.gpp_maybe_rounded,
                              size: 13,
                              color: mau,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              nhan,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: mau,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: Nhip.nhanh,
                    child: Icon(
                      chon ? Icons.radio_button_checked : Icons.radio_button_off,
                      key: ValueKey(chon),
                      color: chon ? AppColors.xanh : AppColors.chu3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dongChon = kLyDoTuChoi.where((e) => e.$1 == _chon).firstOrNull;
    final tinh = dongChon == null ? null : _tinh(dongChon.$3);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          children: [
            Text(
              widget.tieuDe,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.soBaoCao > 1
                  ? 'Áp dụng cho ${widget.soBaoCao} báo cáo trong sự cố. Chỉ lỗi cố ý mới tính vi phạm'
                  : 'Chỉ lỗi cố ý mới tính vi phạm. Đủ 3 vi phạm người gửi bị khóa quyền gửi báo cáo',
              style: const TextStyle(color: AppColors.chu2, fontSize: 13),
            ),
            if (widget.aiDaTuDuyet) ...[
              const SizedBox(height: 10),
              const KhungThongBao(
                loai: LoaiThongBao.ai,
                tieuDe: 'AI đã tự duyệt báo cáo này',
                noiDung: 'Người gửi làm đúng theo AI nên không bị tính vi phạm dù chọn lý do nào.',
              ),
            ],
            const SizedBox(height: 14),
            for (final l in kLyDoTuChoi) _the(l.$1, l.$2, l.$3, l.$4),
            const SizedBox(height: 4),
            TextField(
              controller: _ghiChu,
              maxLines: 2,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Ghi chú thêm cho người gửi (không bắt buộc)',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
            ),
            AnimatedSize(
              duration: Nhip.vua,
              child: tinh == true
                  ? const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: KhungThongBao(
                        loai: LoaiThongBao.loi,
                        icon: Icons.gpp_maybe_rounded,
                        tieuDe: 'Người gửi sẽ bị ghi 1 vi phạm',
                        noiDung:
                            'Lý do này là lỗi cố ý. Ban quản lý có thể thu hồi nếu từ chối nhầm.',
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _chon == null
                        ? null
                        : () => Navigator.pop(context, (_chon!, _ghiChu.text.trim())),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.nguy,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.block_rounded),
                    label: const Text('Từ chối'),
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

// ===================== NHẬP LÝ DO =====================
// Hộp nhập lý do (ít nhất 5 ký tự) có gợi ý bấm nhanh
Future<String?> hienNhapLyDo(
  BuildContext context, {
  required String tieuDe,
  required String moTa,
  required String nutChinh,
  List<String> goiY = const [],
  LoaiThongBao loai = LoaiThongBao.canhBao,
  IconData icon = Icons.edit_note_rounded,
  String hint = 'Lý do',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _NhapLyDo(
      tieuDe: tieuDe,
      moTa: moTa,
      nutChinh: nutChinh,
      goiY: goiY,
      loai: loai,
      icon: icon,
      hint: hint,
    ),
  );
}

class _NhapLyDo extends StatefulWidget {
  final String tieuDe;
  final String moTa;
  final String nutChinh;
  final List<String> goiY;
  final LoaiThongBao loai;
  final IconData icon;
  final String hint;
  const _NhapLyDo({
    required this.tieuDe,
    required this.moTa,
    required this.nutChinh,
    required this.goiY,
    required this.loai,
    required this.icon,
    required this.hint,
  });

  @override
  State<_NhapLyDo> createState() => _NhapLyDoState();
}

class _NhapLyDoState extends State<_NhapLyDo> {
  final _c = TextEditingController();
  String? _loi;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _xong() {
    final v = _c.text.trim();
    if (v.length < 5) {
      setState(() => _loi = 'Ít nhất 5 ký tự');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final mau = widget.loai.mau;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OBieuTuong(widget.icon, mau, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.tieuDe,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(widget.moTa, style: const TextStyle(color: AppColors.chu2, fontSize: 13.5)),
          if (widget.goiY.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.goiY
                  .map(
                    (g) => ActionChip(
                      label: Text(g, style: const TextStyle(fontSize: 12.5)),
                      onPressed: () => setState(() {
                        _c.text = g;
                        _loi = null;
                      }),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: widget.goiY.isEmpty,
            maxLines: 3,
            maxLength: 300,
            onChanged: (_) {
              if (_loi != null) setState(() => _loi = null);
            },
            decoration: InputDecoration(hintText: widget.hint, errorText: _loi),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _xong,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mau,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(widget.nutChinh),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ===================== CHỌN NHÂN VIÊN ĐỂ GIAO VIỆC =====================
// ds: [{id, name, avatar_url, in_progress, pending_verification, overdue, completed, first_pass_rate}]
Future<String?> hienChonNhanVien(
  BuildContext context, {
  required List<dynamic> ds,
  String? dangGiu, // id nhân viên đang giữ việc (không chọn lại được)
  int toiDa = 5,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 4),
            child: Text(
              'Giao cho nhân viên',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              'Xếp theo người đang ít việc nhất. Mỗi người giữ tối đa $toiDa việc đang làm',
              style: const TextStyle(color: AppColors.chu2, fontSize: 13),
            ),
          ),
          if (ds.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'Chưa có Nhân viên hiện trường. Cấp quyền ở màn Quản lý tài khoản',
                textAlign: TextAlign.center,
              ),
            ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
              itemCount: ds.length,
              itemBuilder: (_, i) {
                final n = ds[i];
                final dangLam = (n['in_progress'] as num?)?.toInt() ?? 0;
                final day = dangLam >= toiDa;
                final laNguoiCu = n['id']?.toString() == dangGiu;
                final tiLe = n['first_pass_rate'] as num?;
                return XuatHien.thuTu(
                  i,
                  doTruot: 10,
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      enabled: !day && !laNguoiCu,
                      onTap: () => Navigator.pop(ctx, n['id'].toString()),
                      leading: OBieuTuong(
                        Icons.engineering_rounded,
                        day ? AppColors.chu3 : const Color(0xFFEE8A1E),
                        size: 42,
                      ),
                      title: Text(
                        '${n['name']}${laNguoiCu ? ' (đang giữ)' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        'Đang làm $dangLam/$toiDa · chờ nghiệm thu ${n['pending_verification'] ?? 0}'
                        '${((n['overdue'] as num?) ?? 0) > 0 ? ' · ${n['overdue']} quá hạn' : ''}\n'
                        'Đã xong ${n['completed'] ?? 0}'
                        '${tiLe != null ? ' · đạt ngay lần đầu ${(tiLe * 100).round()}%' : ''}',
                      ),
                      isThreeLine: true,
                      trailing: day
                          ? const NhanTrangThai('Đủ việc', AppColors.chu3)
                          : const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
