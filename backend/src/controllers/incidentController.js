const mongoose = require('mongoose');
const Incident = require('../models/Incident');
const Report = require('../models/Report');
const User = require('../models/User'); // [PHIÊN 13] đếm người dùng cho trang tổng quan
const {
  baoDaDuyet,
  baoBiTuChoi,
  baoDaXuLy,
  canhBaoSuCoGanDay,
  baoNghiemThuDat,
  baoTraLaiViec,
  baoThuHoiViec,
  baoGiaoViec,
  baoDuyetNhungViPham, // [PHIÊN 25]
  baoSuaLoai // [DF_05]
} = require('../services/notificationService');
const { ghiViPham, tomTatViPham } = require('../services/strikeService'); // [PHIÊN 14B]
const { lamMoiTapMau } = require('../services/severityService'); // [PHIÊN 14B]
// [PHIÊN 21] Luồng xử lý + nghiệm thu, lý do từ chối chuẩn
const {
  TRANG_THAI_MO, TRANG_THAI_BAN_DO, DANG_XU_LY, SO_VIEC_TOI_DA, hanXuLy, daQuaHan, lucDuyet
} = require('../config/incidentFlow');
const { MA_LY_DO, maViPham, cauLyDo } = require('../config/violations');
const { laHienTruong } = require('../config/roles');

// 4 mức độ, và thứ tự để sắp xếp (nặng nhất = số lớn nhất)
const MUC = ['low', 'medium', 'high', 'danger'];
const DIEM_MUC = { low: 1, medium: 2, high: 3, danger: 4 };
const { LOAI: LOAI_HOP_LE, LOAI_AI } = require('../config/categories'); // [PHIÊN 14D] 4 loại
const REPORT_CHO_DUYET = ['pending_ai', 'pending_review'];

// Mức dùng để sắp xếp: admin đã chốt thì lấy mức chốt, chưa thì lấy mức AI gợi ý
const mucDeSap = (suCo) => DIEM_MUC[suCo.severity || suCo.ai_severity] || 0;

// Quy tắc ưu tiên: mức nặng trước -> nhiều người báo trước -> sự cố cũ hơn trước
const sapXepUuTien = (a, b) =>
  mucDeSap(b) - mucDeSap(a) ||
  b.report_count - a.report_count ||
  new Date(a.created_at) - new Date(b.created_at);

// DANH SÁCH SỰ CỐ CHO ADMIN
// ?tab=pending (mặc định): sự cố chờ duyệt + sự cố đã duyệt nhưng có báo cáo mới chưa duyệt
// ?tab=approved: sự cố đã duyệt, đang chờ xử lý
// [PHIÊN 21] ?tab=verify: sự cố nhân viên đã báo sửa xong, chờ nghiệm thu (cũ nhất trước)
//            tab approved gồm cả sự cố đang có nhân viên xử lý (kèm tên nhân viên, hạn xử lý)
exports.getAdminIncidents = async (req, res) => {
  try {
    const tab = ['approved', 'verify'].includes(req.query.tab) ? req.query.tab : 'pending';

    // Đếm số report chưa duyệt của từng sự cố
    const demChoDuyet = await Report.aggregate([
      { $match: { status: { $in: REPORT_CHO_DUYET }, incident_id: { $ne: null } } },
      { $group: { _id: '$incident_id', so: { $sum: 1 } } }
    ]);
    const soChoDuyet = {};
    demChoDuyet.forEach(d => { soChoDuyet[String(d._id)] = d.so; });

    const dieuKien = tab === 'approved'
      ? { status: { $in: ['approved', 'in_progress'] } }
      : tab === 'verify'
        ? { status: 'pending_verification' }
        : {
            $or: [
              { status: 'pending_review' },
              { status: { $in: TRANG_THAI_BAN_DO }, _id: { $in: demChoDuyet.map(d => d._id) } }
            ]
          };

    // [PHIÊN 16] Chỉ các loại đang dùng (dữ liệu loại đã bỏ như Ngập nước không hiện nữa)
    const incidents = await Incident.find({ ...dieuKien, category_code: { $in: LOAI_HOP_LE } })
      .populate('assignee', 'username full_name avatar_url')
      .lean();
    if (tab === 'verify') {
      // Nghiệm thu: ai gửi trước xem trước, sự cố nguy hiểm lên đầu
      incidents.sort((a, b) => mucDeSap(b) - mucDeSap(a) ||
        new Date(a.completion?.submitted_at || 0) - new Date(b.completion?.submitted_at || 0));
    } else {
      incidents.sort(sapXepUuTien);
    }

    // Lấy report mới nhất (chưa bị từ chối) của mỗi sự cố để có ảnh đại diện + địa chỉ
    const reports = await Report.find({
      incident_id: { $in: incidents.map(i => i._id) },
      status: { $ne: 'rejected' }
    })
      .sort({ created_at: -1 })
      .select('incident_id images address_text')
      .lean();
    const reportMoiNhat = {};
    reports.forEach(r => {
      const key = String(r.incident_id);
      if (!reportMoiNhat[key]) reportMoiNhat[key] = r;
    });

    const now = Date.now();
    res.json(incidents.map(i => {
      const r = reportMoiNhat[String(i._id)];
      const han = hanXuLy(i);
      return {
        id: i._id,
        category_code: i.category_code,
        status: i.status,
        severity: i.severity,
        ai_severity: i.ai_severity,
        report_count: i.report_count,
        pending_count: soChoDuyet[String(i._id)] || 0,
        image_url: r?.images?.[0] || null,
        address_text: r?.address_text || '',
        latitude: i.location.coordinates[1],
        longitude: i.location.coordinates[0],
        created_at: i.created_at,
        reviewed_at: i.reviewed_at, // [PHIÊN 13B] tính "đã chờ xử lý bao lâu"
        auto_approved: i.auto_approved === true, // [PHIÊN 14B] AI tự duyệt
        // [PHIÊN 21] xử lý + nghiệm thu
        approved_at: lucDuyet(i) ? new Date(lucDuyet(i)) : null,
        deadline_at: han ? new Date(han) : null,
        overdue: daQuaHan(i, now),
        assignee: nguoiGon(i.assignee),
        assigned_at: i.assigned_at || null,
        return_count: i.return_count || 0,
        completion: i.completion ? {
          image_url: i.completion.images?.[0] || null,
          submitted_at: i.completion.submitted_at,
          distance_m: i.completion.distance_m ?? null,
          ai_status: i.completion.ai_status || null,
          ai_confidence: i.completion.ai_confidence ?? null
        } : null
      };
    }));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] Thông tin gọn của 1 người (nhân viên, kiểm duyệt viên) trả cho app
const nguoiGon = (u) => (u && u._id ? {
  id: u._id,
  name: u.full_name || u.username,
  username: u.username,
  avatar_url: u.avatar_url || ''
} : null);
exports.nguoiGon = nguoiGon;

// CHI TIẾT 1 SỰ CỐ: thông tin sự cố + tất cả report bên trong
// [PHIÊN 13C] Thêm địa chỉ, phiếu "Vẫn còn/Đã hết", ai duyệt + lúc nào, lúc xử lý (để vẽ dòng thời gian)
// [PHIÊN 21] Thêm luồng xử lý: nhân viên giữ việc, hạn xử lý, ảnh sau sửa + AI kiểm lại, nghiệm thu,
//            nhật ký các bước; báo cáo của người đang bị khóa quyền gửi được đánh dấu.
//            Mọi nhân sự xem được (nhân viên hiện trường xem trước khi nhận việc)
const chiTietSuCo = async (id) => {
  const suCo = await Incident.findById(id)
    .populate('reviewed_by', 'username full_name')
    .populate('resolved_by', 'username full_name') // [PHIÊN 13E]
    .populate('assignee', 'username full_name avatar_url')
    .populate('verification.by', 'username full_name')
    .populate('history.by', 'username full_name')
    .populate('history.to', 'username full_name')
    .lean();
  if (!suCo) return null;

  const reports = await Report.find({ incident_id: suCo._id })
    .sort({ created_at: 1 })
    .populate('user_id', 'username full_name report_locked reject_strikes')
    .lean();

  const tenNguoi = (u) => (u ? (u.full_name || u.username) : null);
  const coDiaChi = reports.find(r => r.address_text);
  const han = hanXuLy(suCo);
  const c = suCo.completion;

  return {
    incident: {
      id: suCo._id,
      category_code: suCo.category_code,
      status: suCo.status,
      severity: suCo.severity,
      ai_severity: suCo.ai_severity,
      report_count: suCo.report_count,
      reject_reason: suCo.reject_reason,
      latitude: suCo.location.coordinates[1],
      longitude: suCo.location.coordinates[0],
      address_text: coDiaChi ? coDiaChi.address_text : '',
      still_count: suCo.still_count || 0,
      gone_count: suCo.gone_count || 0,
      created_at: suCo.created_at,
      reviewed_at: suCo.reviewed_at,
      reviewed_by_name: tenNguoi(suCo.reviewed_by),
      resolved_at: suCo.resolved_at,
      resolved_by_name: tenNguoi(suCo.resolved_by), // [PHIÊN 13E] null = người dân tự đóng
      auto_approved: suCo.auto_approved === true, // [PHIÊN 14B]
      auto_approved_at: suCo.auto_approved_at || null,
      last_confirmed_at: suCo.last_confirmed_at,
      // [PHIÊN 21]
      approved_at: lucDuyet(suCo) ? new Date(lucDuyet(suCo)) : null,
      deadline_at: han ? new Date(han) : null,
      overdue: daQuaHan(suCo),
      assignee: nguoiGon(suCo.assignee),
      assigned_at: suCo.assigned_at || null,
      return_count: suCo.return_count || 0,
      resolved_via: suCo.resolved_via || null,
      completion: c ? {
        images: c.images || [],
        note: c.note || '',
        latitude: c.latitude ?? null,
        longitude: c.longitude ?? null,
        accuracy_m: c.accuracy_m ?? null,
        distance_m: c.distance_m ?? null,
        submitted_at: c.submitted_at || null,
        ai_status: c.ai_status || null,
        ai_label: c.ai_label || null,
        ai_confidence: c.ai_confidence ?? null,
        ai_detections: c.ai_detections || null,
        ai_image_size: c.ai_image_size || null
      } : null,
      verification: suCo.verification ? {
        result: suCo.verification.result,
        reason: suCo.verification.reason || '',
        by_name: tenNguoi(suCo.verification.by),
        at: suCo.verification.at
      } : null,
      history: (suCo.history || []).map(h => ({
        action: h.action,
        by_name: tenNguoi(h.by),
        to_name: tenNguoi(h.to),
        at: h.at,
        note: h.note || ''
      }))
    },
    reports: reports.map(r => ({
      id: r._id,
      status: r.status,
      user: tenNguoi(r.user_id) || '(tài khoản đã xóa)',
      // [PHIÊN 21] người gửi đang bị khóa quyền gửi báo cáo (báo cáo cũ vẫn được duyệt bình thường)
      user_report_locked: r.user_id?.report_locked === true,
      user_strikes: r.user_id?.reject_strikes || 0,
      category_code: r.category_code, // loại người gửi khai báo
      description: r.description,
      address_text: r.address_text,
      images: r.images,
      user_answer: r.user_answer,
      ai_predicted_category: r.ai_predicted_category,
      ai_confidence_score: r.ai_confidence_score,
      ai_reason: r.ai_reason,
      ai_severity: r.ai_severity,
      ai_severity_reason: r.ai_severity_reason,
      ai_severity_confidence: r.ai_severity_confidence, // [PHIÊN 14B]
      auto_approved: r.auto_approved === true,
      auto_decision: r.auto_decision,
      reject_reason: r.reject_reason,
      reject_code: r.reject_code || null,
      violation_counted: r.violation_counted === true,
      created_at: r.created_at
    }))
  };
};
exports.chiTietSuCo = chiTietSuCo;

exports.getIncidentDetail = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã sự cố không hợp lệ' });
    }
    const kq = await chiTietSuCo(req.params.id);
    if (!kq) return res.status(404).json({ message: 'Không tìm thấy sự cố' });
    res.json(kq);
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Tìm sự cố theo id trong URL, trả lỗi luôn nếu không có
const laySuCo = async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    res.status(400).json({ message: 'Mã sự cố không hợp lệ' });
    return null;
  }
  const suCo = await Incident.findById(req.params.id);
  if (!suCo) res.status(404).json({ message: 'Không tìm thấy sự cố' });
  return suCo;
};

// DUYỆT SỰ CỐ: chốt mức độ (bắt buộc) và loại (nếu admin sửa)
// Body: { "severity": "high", "category_code": "pothole" }
exports.approveIncident = async (req, res) => {
  try {
    const { severity, category_code } = req.body || {};
    if (!MUC.includes(severity)) {
      return res.status(400).json({ message: 'Vui lòng chọn mức độ' });
    }
    if (category_code && !LOAI_HOP_LE.includes(category_code)) {
      return res.status(400).json({ message: 'Loại sự cố không hợp lệ' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    // [PHIÊN 21] Sự cố đang xử lý / chờ nghiệm thu vẫn duyệt được các báo cáo trùng mới gộp vào
    if (!TRANG_THAI_MO.includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng, không duyệt được nữa' });
    }
    if (category_code && category_code !== suCo.category_code && DANG_XU_LY.includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố đang được nhân viên xử lý, không đổi loại được nữa' });
    }

    const loaiCu = suCo.category_code; // [DF_05] để báo người gửi khi Kiểm duyệt viên sửa loại
    const mucCu = suCo.severity; // [PHIÊN 7] nhớ mức cũ để biết có vừa thành Nguy hiểm không
    if (category_code) suCo.category_code = category_code;
    suCo.severity = severity;
    if (suCo.status === 'pending_review') suCo.status = 'approved'; // [PHIÊN 21] đang xử lý thì giữ nguyên
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    suCo.auto_approved = false; // [PHIÊN 14B] quản trị viên đã xác nhận (kể cả sự cố AI duyệt trước đó)
    if (!suCo.approved_at) {
      suCo.approved_at = suCo.reviewed_at; // [PHIÊN 21] mốc tính hạn xử lý (chỉ lần duyệt đầu)
      suCo.history.push({ action: 'approved', by: req.user._id, at: suCo.approved_at });
    }
    await suCo.save();
    lamMoiTapMau(); // [PHIÊN 14B] mức vừa chốt thành mẫu học cho KNN

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp được duyệt, để báo cho họ
    const reportSapDuyet = await Report.find({
      incident_id: suCo._id,
      status: { $in: REPORT_CHO_DUYET }
    }).select('_id user_id auto_approved auto_decision category_code ai_predicted_category').lean();

    // Duyệt sự cố = duyệt luôn các báo cáo đang chờ bên trong
    const kq = await Report.updateMany(
      { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
      { status: 'confirmed', reviewed_by: req.user._id, reviewed_at: new Date() }
    );

    // [PHIÊN 25] CHỌN SAI LOẠI NHƯNG SỰ CỐ CÓ THẬT: Kiểm duyệt viên sửa đúng loại rồi duyệt
    // (giữ sự cố để xử lý) mà người gửi VẪN bị tính 1 vi phạm, giống khi từ chối vì "Sai loại".
    // [PHIÊN 27] Luôn tính khi loại người gửi chọn khác loại Kiểm duyệt viên chốt (không còn điều kiện
    // "AI đã cảnh báo"). Báo cáo AI đã tự duyệt thì không tính (người gửi làm đúng theo AI)
    const chonSai = reportSapDuyet.filter(r =>
      !r.auto_approved &&
      r.category_code !== suCo.category_code);
    let viPham = new Map();
    if (chonSai.length) {
      await Report.updateMany({ _id: { $in: chonSai.map(r => r._id) } }, { violation_counted: true });
      viPham = await ghiViPham(chonSai.map(r => ({
        user_id: r.user_id,
        report_id: r._id,
        incident_id: suCo._id,
        category_code: r.category_code,
        reason_code: 'wrong_type_warned',
        note: 'Kiểm duyệt viên sửa đúng loại khi duyệt (sự cố có thật)'
      })), req.user._id);
    }
    const biTinh = new Set(chonSai.map(r => String(r.user_id)));

    // [PHIÊN 7] Thông báo cho người gửi + cảnh báo người ở gần nếu vừa thành mức Nguy hiểm
    await baoDaDuyet(reportSapDuyet.map(r => r.user_id).filter(id => !biTinh.has(String(id))), suCo);
    for (const r of chonSai) {
      const v = viPham.get(String(r.user_id));
      if (v) await baoDuyetNhungViPham(r.user_id, r.category_code, suCo, v);
    }
    // [DF_05] Sửa loại mà người gửi KHÔNG bị tính vi phạm (vd báo cáo AI đã tự duyệt trước đó):
    // vẫn báo cho họ biết loại sự cố đã đổi từ gì thành gì
    if (suCo.category_code !== loaiCu) {
      const khacLoai = await Report.find({
        incident_id: suCo._id, status: 'confirmed', category_code: { $ne: suCo.category_code }
      }).select('user_id category_code').lean();
      const daBao = new Set(biTinh);
      for (const r of khacLoai) {
        if (daBao.has(String(r.user_id))) continue;
        daBao.add(String(r.user_id));
        await baoSuaLoai(r.user_id, r.category_code, suCo);
      }
    }
    // [PHIÊN 9] Hàm tự quyết định báo gần nhà và/hoặc đang đi (chỉ mức Nguy hiểm)
    await canhBaoSuCoGanDay(suCo, mucCu);

    res.json({
      message: `Đã duyệt sự cố và ${kq.modifiedCount} báo cáo` + (chonSai.length ? tomTatViPham(viPham) : ''),
      incident: suCo
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] Đọc lý do từ chối: { reason_code: 'spam', note: '...' } (mã chuẩn, config/violations.js)
// App cũ chỉ gửi { reason: '...' }: vẫn nhận, nhưng KHÔNG tính vi phạm (không biết có cố ý không)
const docLyDo = (body) => {
  const code = body?.reason_code;
  const note = String(body?.note || '').trim().slice(0, 300);
  if (code) {
    if (!MA_LY_DO.includes(code)) return { loi: 'Lý do từ chối không hợp lệ' };
    return { code, note, cau: cauLyDo(code, note) };
  }
  const reason = String(body?.reason || '').trim();
  if (reason.length < 5) return { loi: 'Vui lòng chọn lý do từ chối' };
  return { code: null, note: '', cau: reason };
};
exports.docLyDo = docLyDo;

// TỪ CHỐI CẢ SỰ CỐ (bắt buộc lý do). Body: { "reason_code": "fake_image", "note": "..." }
exports.rejectIncident = async (req, res) => {
  try {
    const lyDo = docLyDo(req.body);
    if (lyDo.loi) return res.status(400).json({ message: lyDo.loi });

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (DANG_XU_LY.includes(suCo.status)) {
      return res.status(400).json({
        message: 'Sự cố đang được nhân viên xử lý. Chỉ loại được từng báo cáo sai, không từ chối cả sự cố'
      });
    }
    if (!['pending_review', 'approved'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng' });
    }

    suCo.status = 'rejected';
    suCo.reject_reason = lyDo.cau;
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    await suCo.save();

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp bị từ chối, để báo cho họ
    const reportSapTuChoi = await Report.find({
      incident_id: suCo._id,
      status: { $ne: 'rejected' }
    }).select('_id user_id auto_approved auto_decision category_code').lean();

    // Từ chối sự cố = từ chối luôn mọi báo cáo bên trong, cùng lý do
    await Report.updateMany(
      { incident_id: suCo._id, status: { $ne: 'rejected' } },
      {
        status: 'rejected', reject_reason: lyDo.cau, reject_code: lyDo.code,
        reviewed_by: req.user._id, reviewed_at: new Date()
      }
    );

    // [PHIÊN 21] Vi phạm theo luật mới: chỉ lý do cố ý mới tính, báo cáo AI đã tự duyệt không tính
    const danhSach = reportSapTuChoi.map(r => ({
      user_id: r.user_id,
      report_id: r._id,
      incident_id: suCo._id,
      category_code: r.category_code,
      note: lyDo.note,
      reason_code: lyDo.code ? maViPham(lyDo.code, r) : null
    }));
    const coTinh = danhSach.filter(v => v.reason_code).map(v => v.report_id);
    if (coTinh.length) await Report.updateMany({ _id: { $in: coTinh } }, { violation_counted: true });
    const viPham = await ghiViPham(danhSach, req.user._id);

    // [PHIÊN 7] Báo cho người gửi kèm lý do (+ số lần vi phạm)
    await baoBiTuChoi(reportSapTuChoi.map(r => r.user_id), suCo.category_code, lyDo.cau, suCo._id, viPham);
    res.json({ message: 'Đã từ chối sự cố' + tomTatViPham(viPham), incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 13E] ĐÓNG SỰ CỐ "ĐÃ XỬ LÝ" và ĐỒNG BỘ mọi báo cáo bên trong.
// Dùng chung cho 2 cách đóng: admin bấm "Đã xử lý", và người dân bấm "Đã hết" đủ ngưỡng.
// 5 người cùng báo 1 chỗ = 1 sự cố -> chỉ cần đóng 1 lần là cả 5 báo cáo cùng thành "Đã xử lý"
// [PHIÊN 21] Thêm cách đóng thứ 3 (chính): nghiệm thu đạt. via = 'verification' | 'citizens' | 'moderator'
const dongSuCoDaXuLy = async (suCo, nguoiDong, via = nguoiDong ? 'moderator' : 'citizens', ghiChu = '') => {
  suCo.status = 'resolved';
  suCo.resolved_at = new Date();
  suCo.resolved_by = nguoiDong || null;
  suCo.resolved_via = via;
  if (via !== 'verification') {
    suCo.history.push({
      action: via === 'citizens' ? 'closed_citizens' : 'closed_moderator',
      by: nguoiDong || null,
      at: suCo.resolved_at,
      note: ghiChu
    });
  }
  await suCo.save();

  // Báo cáo còn đang chờ duyệt: sự cố đã có thật và đã xử lý xong -> coi như được duyệt luôn.
  // App hiện "Đã xử lý" cho mọi báo cáo đã duyệt của sự cố đã đóng
  const kq = await Report.updateMany(
    { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
    { status: 'confirmed', reviewed_by: nguoiDong || null, reviewed_at: new Date() }
  );

  await baoDaXuLy(suCo); // báo cho TẤT CẢ người đã báo sự cố này
  return kq.modifiedCount;
};
exports.dongSuCoDaXuLy = dongSuCoDaXuLy;

// ĐÁNH DẤU ĐÃ XỬ LÝ (chỉ sự cố đã duyệt)
// [PHIÊN 21] Chỉ dùng khi sự cố CHƯA có nhân viên nhận và không cần ra hiện trường
// (vd người dân đã tự dọn cây đổ). Có nhân viên nhận rồi thì phải qua nghiệm thu
exports.resolveIncident = async (req, res) => {
  try {
    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (DANG_XU_LY.includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố đã có nhân viên nhận, hãy đóng bằng nghiệm thu' });
    }
    if (suCo.status !== 'approved') {
      return res.status(400).json({ message: 'Chỉ sự cố đã duyệt mới đánh dấu đã xử lý được' });
    }

    const ghiChu = String(req.body?.note || '').trim().slice(0, 300);
    const soDongBo = await dongSuCoDaXuLy(suCo, req.user._id, 'moderator', ghiChu);

    res.json({
      message: 'Đã đánh dấu sự cố đã xử lý' +
        (soDongBo ? ` (đồng bộ thêm ${soDongBo} báo cáo đang chờ)` : ''),
      incident: suCo
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] NGHIỆM THU (Kiểm duyệt viên so ảnh trước / sau)
// Body: { "result": "pass" } hoặc { "result": "fail", "reason": "Ổ gà vẫn còn phần mép" }
//  - Đạt: đóng sự cố, báo mọi người dân đã báo + báo nhân viên
//  - Không đạt: trả lại ĐÚNG nhân viên đó (in_progress), kèm lý do, đếm số lần làm lại
exports.verifyIncident = async (req, res) => {
  try {
    const ketQua = req.body?.result;
    const lyDo = String(req.body?.reason || '').trim().slice(0, 300);
    if (!['pass', 'fail'].includes(ketQua)) {
      return res.status(400).json({ message: 'Kết quả nghiệm thu không hợp lệ' });
    }
    if (ketQua === 'fail' && lyDo.length < 5) {
      return res.status(400).json({ message: 'Vui lòng ghi lý do chưa đạt (ít nhất 5 ký tự) để nhân viên sửa lại' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (suCo.status !== 'pending_verification') {
      return res.status(400).json({ message: 'Sự cố này không ở bước chờ nghiệm thu' });
    }
    const nhanVien = suCo.assignee || suCo.completion?.by || null;
    const luc = new Date();
    suCo.verification = { result: ketQua, reason: lyDo, by: req.user._id, at: luc };

    if (ketQua === 'pass') {
      suCo.history.push({ action: 'verified_pass', by: req.user._id, at: luc, note: lyDo });
      const soDongBo = await dongSuCoDaXuLy(suCo, req.user._id, 'verification');
      if (nhanVien) await baoNghiemThuDat(nhanVien, suCo);
      return res.json({
        message: 'Nghiệm thu đạt: sự cố đã đóng, đã báo người dân' +
          (soDongBo ? ` (đồng bộ thêm ${soDongBo} báo cáo đang chờ)` : ''),
        incident: suCo
      });
    }

    suCo.status = 'in_progress';
    suCo.return_count = (suCo.return_count || 0) + 1;
    suCo.history.push({ action: 'verified_fail', by: req.user._id, at: luc, note: lyDo });
    await suCo.save();
    if (nhanVien) await baoTraLaiViec(nhanVien, suCo, lyDo);
    res.json({ message: 'Đã trả lại việc cho nhân viên kèm lý do', incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] BAN QUẢN LÝ THU HỒI VIỆC (quá hạn, nhân viên bận...). Body: { "reason": "..." }
// Sự cố về lại "Chờ nhận việc" để nhân viên khác nhận, hoặc giao thẳng bằng assignIncident
exports.revokeIncident = async (req, res) => {
  try {
    const lyDo = String(req.body?.reason || '').trim().slice(0, 300);
    if (lyDo.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do thu hồi (ít nhất 5 ký tự)' });
    }
    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (suCo.status !== 'in_progress' || !suCo.assignee) {
      return res.status(400).json({ message: 'Chỉ thu hồi được việc đang có nhân viên xử lý' });
    }
    const nhanVien = suCo.assignee;
    // Có điều kiện: tránh thu hồi đúng lúc nhân viên vừa gửi ảnh nghiệm thu
    const daThuHoi = await Incident.findOneAndUpdate(
      { _id: suCo._id, status: 'in_progress', assignee: nhanVien },
      {
        $set: { status: 'approved', assignee: null, assigned_at: null, overdue_notified_at: null },
        $push: { history: { action: 'revoked', by: req.user._id, to: nhanVien, at: new Date(), note: lyDo } }
      },
      { returnDocument: 'after' }
    );
    if (!daThuHoi) {
      return res.status(409).json({ message: 'Nhân viên vừa gửi ảnh nghiệm thu, không thu hồi được nữa' });
    }
    await baoThuHoiViec(nhanVien, daThuHoi, lyDo);
    res.json({ message: 'Đã thu hồi việc, sự cố về lại danh sách chờ nhận', incident: daThuHoi });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] BAN QUẢN LÝ GIAO VIỆC CHO 1 NHÂN VIÊN (giao mới hoặc giao lại). Body: { "user_id": "..." }
exports.assignIncident = async (req, res) => {
  try {
    const { user_id: nguoiNhanId } = req.body || {};
    if (!mongoose.isValidObjectId(nguoiNhanId)) {
      return res.status(400).json({ message: 'Vui lòng chọn nhân viên' });
    }
    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (!['approved', 'in_progress'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Chỉ giao được sự cố đã duyệt và chưa gửi nghiệm thu' });
    }
    const nguoiNhan = await User.findById(nguoiNhanId).select('role full_name username is_locked').lean();
    if (!nguoiNhan || !laHienTruong(nguoiNhan.role) || nguoiNhan.is_locked) {
      return res.status(400).json({ message: 'Chỉ giao được cho Nhân viên hiện trường đang hoạt động' });
    }
    if (String(suCo.assignee) === String(nguoiNhanId)) {
      return res.status(400).json({ message: 'Nhân viên này đang giữ việc rồi' });
    }
    const dangLam = await Incident.countDocuments({ assignee: nguoiNhanId, status: 'in_progress' });
    if (dangLam >= SO_VIEC_TOI_DA) {
      return res.status(400).json({ message: `Nhân viên này đang làm ${dangLam} việc (tối đa ${SO_VIEC_TOI_DA})` });
    }

    const nguoiCu = suCo.assignee;
    const luc = new Date();
    const daGiao = await Incident.findOneAndUpdate(
      { _id: suCo._id, status: suCo.status, assignee: nguoiCu || null },
      {
        $set: { status: 'in_progress', assignee: nguoiNhanId, assigned_at: luc, overdue_notified_at: null },
        $push: {
          history: {
            $each: [
              ...(nguoiCu ? [{ action: 'revoked', by: req.user._id, to: nguoiCu, at: luc, note: 'Giao lại cho người khác' }] : []),
              { action: 'assigned', by: req.user._id, to: nguoiNhanId, at: luc }
            ]
          }
        }
      },
      { returnDocument: 'after' }
    );
    if (!daGiao) return res.status(409).json({ message: 'Sự cố vừa thay đổi, hãy tải lại rồi thử lại' });

    const diaChi = (await Report.findOne({ incident_id: suCo._id, address_text: { $ne: '' } })
      .select('address_text').lean())?.address_text || '';
    if (nguoiCu) await baoThuHoiViec(nguoiCu, daGiao, 'Kiểm duyệt viên giao việc này cho nhân viên khác');
    await baoGiaoViec(nguoiNhanId, daGiao, diaChi);
    res.json({
      message: `Đã giao việc cho ${nguoiNhan.full_name || nguoiNhan.username}`,
      incident: daGiao
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 8] NGƯỜI DÂN XÁC NHẬN "VẪN CÒN" / "ĐÃ HẾT". Body: { "value": "still" | "gone" }
const NGUONG_DA_HET = 3; // từ 3 người báo "Đã hết" (và nhiều hơn "Vẫn còn") thì tự đóng sự cố

exports.voteIncident = async (req, res) => {
  try {
    const value = req.body?.value;
    if (!['still', 'gone'].includes(value)) {
      return res.status(400).json({ message: 'Lựa chọn không hợp lệ' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    // [PHIÊN 21] Sự cố đang xử lý / chờ nghiệm thu vẫn hiện trên bản đồ nên vẫn xác nhận được
    if (!TRANG_THAI_BAN_DO.includes(suCo.status)) {
      return res.status(400).json({ message: 'Chỉ xác nhận được sự cố đang hiện trên bản đồ' });
    }

    // Mỗi người 1 phiếu: đã bấm rồi thì đổi phiếu cũ, chưa thì thêm mới
    const uid = String(req.user._id);
    const phieuCu = suCo.votes.find(v => String(v.user_id) === uid);
    if (phieuCu) {
      phieuCu.value = value;
      phieuCu.at = new Date();
    } else {
      suCo.votes.push({ user_id: req.user._id, value, at: new Date() });
    }
    suCo.still_count = suCo.votes.filter(v => v.value === 'still').length;
    suCo.gone_count = suCo.votes.filter(v => v.value === 'gone').length;
    if (value === 'still') suCo.last_confirmed_at = new Date();

    // Đủ nhiều người báo đã hết thì tự đóng.
    // Riêng mức Nguy hiểm phải để admin đóng, tránh vài tài khoản giả làm ẩn sự cố nguy hiểm
    // [PHIÊN 21] Đã có nhân viên nhận việc thì không tự đóng: kết quả phải qua nghiệm thu
    const tuDong = suCo.status === 'approved' &&
      suCo.gone_count >= NGUONG_DA_HET &&
      suCo.gone_count > suCo.still_count &&
      suCo.severity !== 'danger';
    if (tuDong) {
      // [PHIÊN 13E] Tự đóng + đồng bộ mọi báo cáo + báo cho tất cả người đã báo
      await dongSuCoDaXuLy(suCo, null);
    } else {
      await suCo.save();
    }

    res.json({
      message: tuDong
        ? 'Cảm ơn bạn! Nhiều người xác nhận đã hết nên sự cố đã được đóng'
        : 'Cảm ơn bạn đã xác nhận',
      still_count: suCo.still_count,
      gone_count: suCo.gone_count,
      status: suCo.status
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 13] SỐ LIỆU TỔNG QUAN cho màn hình admin
// [PHIÊN 13A+] Thêm: phân bố mức độ, tỉ lệ báo cáo bị từ chối, thời điểm lấy số liệu
exports.getAdminStats = async (req, res) => {
  try {
    const SO_NGAY = 7;
    const MOT_NGAY = 24 * 60 * 60 * 1000;
    const dauHomNay = new Date();
    dauHomNay.setHours(0, 0, 0, 0);
    const tuNgay = new Date(dauHomNay.getTime() - (SO_NGAY - 1) * MOT_NGAY);

    const [suCo, baoCaoCoAI, baoCao7Ngay, soNguoiDung, tongBaoCao, soDuyet, soTuChoi, coBaoCaoCho] =
      await Promise.all([
        Incident.find({ category_code: { $in: LOAI_HOP_LE } }) // [PHIÊN 16]
          .select('status category_code severity ai_severity created_at reviewed_at reviewed_by auto_approved ' +
            'approved_at auto_approved_at').lean(),
        // [PHIÊN 14B] Bỏ báo cáo AI tự duyệt chưa có người kiểm: chỉ so với quyết định của kiểm duyệt viên
        Report.find({ status: 'confirmed', ai_confidence_score: { $ne: null } })
          .select('incident_id ai_predicted_category auto_approved').lean(),
        Report.find({ created_at: { $gte: tuNgay } }).select('created_at').lean(),
        User.countDocuments(),
        Report.countDocuments(),
        Report.countDocuments({ status: 'confirmed' }),
        Report.countDocuments({ status: 'rejected' }),
        Report.distinct('incident_id', { status: { $in: REPORT_CHO_DUYET }, incident_id: { $ne: null } })
      ]);

    const idCoBaoCaoCho = new Set(coBaoCaoCho.map(String));
    // 1. Đếm sự cố theo trạng thái
    const dem = {
      pending_review: 0, approved: 0, in_progress: 0, pending_verification: 0, resolved: 0, rejected: 0, expired: 0
    };
    suCo.forEach(s => { dem[s.status] = (dem[s.status] || 0) + 1; });
    const dangMo = suCo.filter(s => TRANG_THAI_MO.includes(s.status)); // [PHIÊN 21] gồm cả đang xử lý

    // 2. Sự cố đang mở theo loại
    const theoLoai = Object.fromEntries(LOAI_HOP_LE.map(l => [l, 0]));
    dangMo.forEach(s => { if (theoLoai[s.category_code] !== undefined) theoLoai[s.category_code]++; });

    // 3. [13A+] Sự cố đang mở theo mức độ: mức admin chốt, chưa chốt thì lấy mức AI gợi ý
    const theoMuc = { danger: 0, high: 0, medium: 0, low: 0, none: 0 };
    dangMo.forEach(s => { theoMuc[s.severity || s.ai_severity || 'none']++; });

    // 4. Số báo cáo mỗi ngày trong 7 ngày gần nhất
    const theoNgay = Array.from({ length: SO_NGAY }, (_, i) => {
      const d = new Date(tuNgay.getTime() + i * MOT_NGAY);
      return { label: `${d.getDate()}/${d.getMonth() + 1}`, count: 0 };
    });
    baoCao7Ngay.forEach(r => {
      const i = Math.floor((new Date(r.created_at) - tuNgay) / MOT_NGAY);
      if (i >= 0 && i < SO_NGAY) theoNgay[i].count++;
    });

    // 5. AI nhận đúng loại: so loại AI đoán với loại admin chốt (chỉ các loại AI đã học, bỏ nứt đường)
    // Báo cáo AI tự duyệt vẫn được tính nếu kiểm duyệt viên đã mở sự cố ra xác nhận lại
    const suCoTheoId = new Map(suCo.map(s => [String(s._id), s]));
    let soXet = 0;
    let soDung = 0;
    baoCaoCoAI.forEach(r => {
      const sc = suCoTheoId.get(String(r.incident_id));
      if (r.auto_approved && !(sc && !sc.auto_approved && sc.reviewed_by)) return;
      const that = sc?.category_code;
      if (!that || !LOAI_AI.includes(that)) return;
      soXet++;
      if (r.ai_predicted_category === that) soDung++;
    });

    // 6. Mức AI gợi ý có khớp mức admin chốt không
    const daChotMuc = suCo.filter(s => s.severity && s.ai_severity && !s.auto_approved);
    const soKhop = daChotMuc.filter(s => s.severity === s.ai_severity).length;

    // 7. Thời gian duyệt: lấy TRUNG VỊ (không bị 1-2 sự cố để lâu kéo lệch như trung bình)
    const thoiGian = suCo
      .filter(s => s.reviewed_at && s.created_at)
      .map(s => (new Date(s.reviewed_at) - new Date(s.created_at)) / 3600000)
      .sort((a, b) => a - b);
    const giua = Math.floor(thoiGian.length / 2);
    const trungVi = thoiGian.length === 0 ? null
      : thoiGian.length % 2 ? thoiGian[giua] : (thoiGian[giua - 1] + thoiGian[giua]) / 2;

    // 8. [13A+] Chất lượng báo cáo: bao nhiêu % báo cáo đã xét bị từ chối
    const daXet = soDuyet + soTuChoi;

    res.json({
      generated_at: new Date(),
      incidents: {
        ...dem,
        danger_open: dangMo.filter(s => s.severity === 'danger').length,
        // [DF_04] Đúng bằng số dòng ở danh sách "Chờ duyệt" (cùng điều kiện với getAdminIncidents)
        review_list: suCo.filter(s => s.status === 'pending_review' ||
          (TRANG_THAI_BAN_DO.includes(s.status) && idCoBaoCaoCho.has(String(s._id)))).length,
        overdue: suCo.filter(s => daQuaHan(s)).length // [PHIÊN 21] quá hạn xử lý theo mức độ
      },
      // [PHIÊN 25] yêu cầu kiểm tra lại đang chờ người này xem (số đỏ trên tab Duyệt)
      appeals_pending: await require('./appealController').demChoXem(req.user).catch(() => 0),
      users: soNguoiDung,
      reports: tongBaoCao,
      reports_last_7_days: theoNgay,
      open_by_category: theoLoai,
      open_by_severity: theoMuc,
      quality: {
        confirmed: soDuyet,
        rejected: soTuChoi,
        reject_rate: daXet ? soTuChoi / daXet : null
      },
      ai: {
        category_accuracy: soXet ? soDung / soXet : null,
        category_samples: soXet,
        severity_agreement: daChotMuc.length ? soKhop / daChotMuc.length : null,
        severity_samples: daChotMuc.length
      },
      median_review_hours: trungVi
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
