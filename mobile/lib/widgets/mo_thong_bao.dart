import 'package:flutter/material.dart';

import '../app_constants.dart';
import '../screens/admin_screen.dart';
import '../screens/field_task_detail_screen.dart';
import '../screens/incident_detail_screen.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/danger_watcher.dart';
import 'report_detail_sheet.dart';
import 'su_co_quanh_ban.dart' show suCoCanXemTrenBanDo;
import 'thong_bao_app.dart';

// [DF_19] [DF_22] [DF_23] BẤM 1 THÔNG BÁO THÌ MỞ ĐÚNG NỘI DUNG LIÊN QUAN, theo vai trò:
//   Kiểm duyệt viên, Ban quản lý: màn chi tiết sự cố; yêu cầu kiểm tra lại thì mở tab "Kiểm tra lại"
//   Nhân viên hiện trường       : màn chi tiết việc
//   Người dân                   : báo cáo của mình; sự cố của người khác thì mở trên bản đồ

/// Thông báo này bấm vào có gì để mở không (để hiện mũi tên)
bool moDuocThongBao(dynamic n) => n['incident_id'] != null || n['type'] == 'appeal_new';

/// Chuyển sang tab Bản đồ của màn khung và mở thông tin sự cố [s]
void _moTrenBanDo(BuildContext context, dynamic s) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  DangerWatcher.khiMoTrenBanDo?.call(s);
  suCoCanXemTrenBanDo.value = s;
}

Future<void> moThongBao(BuildContext context, dynamic n) async {
  if (!moDuocThongBao(n)) return;
  final id = n['incident_id']?.toString();
  final role = chuanHoaRole((await AuthStorage.getUser())?['role']?.toString());
  if (!context.mounted) return;

  Future<void> mo(Widget man) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => man));

  if (role == 'moderator' || role == 'manager') {
    await mo(
      id == null
          ? AdminScreen(tabBanDau: 3, laBanQuanLy: role == 'manager')
          : IncidentDetailScreen(incidentId: id),
    );
    return;
  }
  if (id == null) return;
  if (role == 'field_officer') {
    await mo(FieldTaskDetailScreen(taskId: id, onXemBanDo: (s) => _moTrenBanDo(context, s)));
    return;
  }

  // Người dân: ưu tiên báo cáo của chính mình (kể cả báo cáo bị từ chối, không có trên bản đồ)
  final cuaToi = (await ApiService.getMyReports() ?? const [])
      .where((r) => r['incident_id']?.toString() == id)
      .toList();
  if (!context.mounted) return;
  if (cuaToi.isNotEmpty) {
    await hienChiTietBaoCao(context, Map<String, dynamic>.from(cuaToi.first as Map));
    return;
  }
  final trenBanDo = (await ApiService.getMapReports())
      .where((s) => s['id']?.toString() == id)
      .toList();
  if (!context.mounted) return;
  if (trenBanDo.isNotEmpty) {
    _moTrenBanDo(context, trenBanDo.first);
  } else {
    hienThongBaoNhanh(
      context,
      'Sự cố này không còn hiện trên bản đồ, hoặc mạng đang chậm. Hãy thử lại sau.',
      loai: LoaiThongBao.thongTin,
    );
  }
}
