import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart'; // [PHIÊN 15]
import '../theme/app_motion.dart'; // [PHIÊN 16]
import '../widgets/mo_thong_bao.dart'; // [DF_19]

// Danh sách thông báo của người dùng
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic>? _ds; // null = đang tải
  bool _loi = false;
  bool _dangMo = false; // [DF_19] đang mở 1 thông báo, chặn bấm 2 lần

  // Icon + màu theo loại thông báo
  static const Map<String, IconData> _icon = {
    'report_approved': Icons.check_circle_rounded,
    'report_rejected': Icons.cancel_rounded,
    'incident_resolved': Icons.construction_rounded,
    'danger_nearby': Icons.warning_amber_rounded,
    'danger_near_home': Icons.home_rounded, // [PHIÊN 9]
    // [PHIÊN 21] luồng xử lý + nghiệm thu + vi phạm
    'task_assigned': Icons.assignment_ind_rounded,
    'task_returned': Icons.replay_rounded,
    'task_revoked': Icons.undo_rounded,
    'task_verified': Icons.task_alt_rounded,
    'task_overdue': Icons.alarm_rounded,
    'verification_needed': Icons.fact_check_rounded,
    'report_locked': Icons.lock_person_rounded,
    'report_unlocked': Icons.lock_open_rounded,
    'violation_revoked': Icons.gpp_good_rounded,
    'appeal_new': Icons.rate_review_rounded, // [PHIÊN 25]
    'appeal_result': Icons.gavel_rounded,
    'moderator_warning': Icons.report_gmailerrorred_rounded,
    'moderator_flag': Icons.flag_rounded,
  };
  static const Map<String, Color> _mau = {
    'report_approved': AppColors.tot,
    'report_rejected': AppColors.nguy,
    'incident_resolved': AppColors.xanh,
    'danger_nearby': AppColors.cam,
    'danger_near_home': Color(0xFFD9541E), // [PHIÊN 9]
    'task_assigned': Color(0xFFEE8A1E),
    'task_returned': AppColors.nguy,
    'task_revoked': AppColors.chu2,
    'task_verified': AppColors.tot,
    'task_overdue': AppColors.nguy,
    'verification_needed': AppColors.ngoc,
    'report_locked': AppColors.nguy,
    'report_unlocked': AppColors.tot,
    'violation_revoked': AppColors.tot,
    'appeal_new': AppColors.cam, // [PHIÊN 25]
    'appeal_result': AppColors.chu2,
    'moderator_warning': AppColors.nguy,
    'moderator_flag': AppColors.cam,
  };

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    final ds = await ApiService.getNotifications();
    if (!mounted) return;
    setState(() {
      _ds = ds ?? [];
      _loi = ds == null;
    });
    // Đã mở xem thì đánh dấu đọc hết trên server.
    // Lần xem này vẫn giữ nền xanh cho thông báo mới để người dùng biết cái nào mới
    if (ds != null && ds.any((n) => n['read'] == false)) {
      ApiService.markAllNotificationsRead();
    }
  }

  String _thoiGian(dynamic iso) {
    if (iso == null) return '';
    final t = DateTime.tryParse(iso.toString())?.toLocal();
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  // [PHIÊN 15] Gom nhóm "Hôm nay / Hôm qua / Trước đó" cho dễ nhìn
  String _nhom(dynamic iso) {
    final t = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (t == null) return 'Trước đó';
    final nay = DateTime.now();
    final homNay = DateTime(nay.year, nay.month, nay.day);
    final ngay = DateTime(t.year, t.month, t.day);
    final cach = homNay.difference(ngay).inDays;
    if (cach <= 0) return 'Hôm nay';
    if (cach == 1) return 'Hôm qua';
    return 'Trước đó';
  }

  // [DF_19] [DF_22] [DF_23] Bấm thông báo: mở sự cố, việc hoặc báo cáo liên quan
  Future<void> _mo(dynamic n) async {
    if (_dangMo) return;
    _dangMo = true;
    try {
      await moThongBao(context, n);
    } finally {
      _dangMo = false;
    }
  }

  Widget _theThongBao(dynamic n) {
    final chuaDoc = n['read'] == false;
    final mau = _mau[n['type']] ?? AppColors.chu2;
    final moDuoc = moDuocThongBao(n);
    final the = Container(
      decoration: BoxDecoration(
        color: chuaDoc ? AppColors.xanhNhat : Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.boThe),
        border: Border.all(color: chuaDoc ? const Color(0xFFC9D8F7) : AppColors.vien),
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OBieuTuong(_icon[n['type']] ?? Icons.notifications_rounded, mau, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        n['title'] ?? '',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: chuaDoc ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (chuaDoc)
                      Container(
                        margin: const EdgeInsets.only(left: 8, top: 6),
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.xanh,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  n['body'] ?? '',
                  style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.chu2),
                ),
                const SizedBox(height: 6),
                Text(
                  _thoiGian(n['created_at']),
                  style: const TextStyle(fontSize: 12, color: AppColors.chu3),
                ),
              ],
            ),
          ),
          if (moDuoc)
            const Padding(
              padding: EdgeInsets.only(left: 4, top: 10),
              child: Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.chu3),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: moDuoc ? NhanNhun(child: GestureDetector(onTap: () => _mo(n), child: the)) : the,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Danh sách phẳng: tiêu đề nhóm xen giữa các thẻ
    final List<Object> dong = [];
    String? nhomTruoc;
    for (final n in _ds ?? const []) {
      final nhom = _nhom(n['created_at']);
      if (nhom != nhomTruoc) {
        dong.add(nhom);
        nhomTruoc = nhom;
      }
      dong.add(n);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Thông báo')),
      body: _ds == null
          ? const DanhSachXuong(anh: 40) // [PHIÊN 16] khung xương lúc đang tải
          : RefreshIndicator(
              onRefresh: _tai,
              child: _ds!.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(32),
                      children: [
                        const SizedBox(height: 60),
                        Center(
                          child: VongLan(
                            mau: _loi ? AppColors.nguy : AppColors.xanh,
                            size: 96,
                            child: OBieuTuong(
                              _loi ? Icons.cloud_off_rounded : Icons.notifications_none_rounded,
                              _loi ? AppColors.nguy : AppColors.xanh,
                              size: 64,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _loi ? 'Không tải được thông báo' : 'Chưa có thông báo nào',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _loi
                              ? 'Kiểm tra kết nối mạng rồi kéo xuống để thử lại.'
                              : 'Khi báo cáo được duyệt, sự cố được sửa xong hoặc có nguy hiểm '
                                    'gần bạn, CityScan sẽ báo ở đây.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.chu2),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                      itemCount: dong.length,
                      itemBuilder: (_, i) {
                        final d = dong[i];
                        if (d is String) {
                          return Padding(
                            padding: EdgeInsets.fromLTRB(4, i == 0 ? 4 : 14, 4, 8),
                            child: Text(
                              d,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.chu2,
                              ),
                            ),
                          );
                        }
                        return XuatHien.thuTu(
                          i,
                          key: ValueKey('tb_${(d as Map)['_id'] ?? i}'),
                          child: _theThongBao(d),
                        );
                      },
                    ),
            ),
    );
  }
}
