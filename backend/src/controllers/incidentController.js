const mongoose = require('mongoose');
const Incident = require('../models/Incident');
const Report = require('../models/Report');
const {
  baoDaDuyet,
  baoBiTuChoi,
  baoDaXuLy,
  canhBaoSuCoGanDay
} = require('../services/notificationService');

// 4 mức độ, và thứ tự để sắp xếp (nặng nhất = số lớn nhất)
const MUC = ['low', 'medium', 'high', 'danger'];
const DIEM_MUC = { low: 1, medium: 2, high: 3, danger: 4 };
const LOAI_HOP_LE = ['pothole', 'flood', 'landslide', 'fallen_tree', 'other'];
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
exports.getAdminIncidents = async (req, res) => {
  try {
    const tab = req.query.tab === 'approved' ? 'approved' : 'pending';

    // Đếm số report chưa duyệt của từng sự cố
    const demChoDuyet = await Report.aggregate([
      { $match: { status: { $in: REPORT_CHO_DUYET }, incident_id: { $ne: null } } },
      { $group: { _id: '$incident_id', so: { $sum: 1 } } }
    ]);
    const soChoDuyet = {};
    demChoDuyet.forEach(d => { soChoDuyet[String(d._id)] = d.so; });

    const dieuKien = tab === 'approved'
      ? { status: 'approved' }
      : {
          $or: [
            { status: 'pending_review' },
            { status: 'approved', _id: { $in: demChoDuyet.map(d => d._id) } }
          ]
        };

    const incidents = await Incident.find(dieuKien).lean();
    incidents.sort(sapXepUuTien);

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

    res.json(incidents.map(i => {
      const r = reportMoiNhat[String(i._id)];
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
        created_at: i.created_at
      };
    }));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// CHI TIẾT 1 SỰ CỐ: thông tin sự cố + tất cả report bên trong
exports.getIncidentDetail = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã sự cố không hợp lệ' });
    }
    const suCo = await Incident.findById(req.params.id).lean();
    if (!suCo) return res.status(404).json({ message: 'Không tìm thấy sự cố' });

    const reports = await Report.find({ incident_id: suCo._id })
      .sort({ created_at: 1 })
      .populate('user_id', 'username full_name')
      .lean();

    res.json({
      incident: {
        id: suCo._id,
        category_code: suCo.category_code,
        status: suCo.status,
        severity: suCo.severity,
        ai_severity: suCo.ai_severity,
        report_count: suCo.report_count,
        still_count: suCo.still_count || 0, // [PHIÊN 8]
        gone_count: suCo.gone_count || 0,
        reject_reason: suCo.reject_reason,
        latitude: suCo.location.coordinates[1],
        longitude: suCo.location.coordinates[0],
        created_at: suCo.created_at
      },
      reports: reports.map(r => ({
        id: r._id,
        status: r.status,
        user: r.user_id ? (r.user_id.full_name || r.user_id.username) : '(tài khoản đã xóa)',
        description: r.description,
        address_text: r.address_text,
        images: r.images,
        user_answer: r.user_answer,
        ai_predicted_category: r.ai_predicted_category,
        ai_confidence_score: r.ai_confidence_score,
        ai_reason: r.ai_reason,
        ai_severity: r.ai_severity,
        ai_severity_reason: r.ai_severity_reason,
        reject_reason: r.reject_reason,
        created_at: r.created_at
      }))
    });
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
    if (!['pending_review', 'approved'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng, không duyệt được nữa' });
    }

    const mucCu = suCo.severity; // [PHIÊN 7] nhớ mức cũ để biết có vừa thành Nguy hiểm không
    if (category_code) suCo.category_code = category_code;
    suCo.severity = severity;
    suCo.status = 'approved';
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    await suCo.save();

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp được duyệt, để báo cho họ
    const reportSapDuyet = await Report.find({
      incident_id: suCo._id,
      status: { $in: REPORT_CHO_DUYET }
    }).select('user_id').lean();

    // Duyệt sự cố = duyệt luôn các báo cáo đang chờ bên trong
    const kq = await Report.updateMany(
      { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
      { status: 'confirmed', reviewed_by: req.user._id }
    );

    // [PHIÊN 7] Thông báo cho người gửi + cảnh báo người ở gần nếu vừa thành mức Nguy hiểm
    await baoDaDuyet(reportSapDuyet.map(r => r.user_id), suCo);
    // [PHIÊN 9] Hàm tự quyết định báo gần nhà (Cao/Nguy hiểm) và/hoặc đang đi (Nguy hiểm)
    await canhBaoSuCoGanDay(suCo, mucCu);

    res.json({ message: `Đã duyệt sự cố và ${kq.modifiedCount} báo cáo`, incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// TỪ CHỐI CẢ SỰ CỐ (bắt buộc lý do). Body: { "reason": "Ảnh không đúng sự cố" }
exports.rejectIncident = async (req, res) => {
  try {
    const reason = (req.body?.reason || '').trim();
    if (reason.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do từ chối (ít nhất 5 ký tự)' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (!['pending_review', 'approved'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng' });
    }

    suCo.status = 'rejected';
    suCo.reject_reason = reason;
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    await suCo.save();

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp bị từ chối, để báo cho họ
    const reportSapTuChoi = await Report.find({
      incident_id: suCo._id,
      status: { $ne: 'rejected' }
    }).select('user_id').lean();

    // Từ chối sự cố = từ chối luôn mọi báo cáo bên trong, cùng lý do
    await Report.updateMany(
      { incident_id: suCo._id, status: { $ne: 'rejected' } },
      { status: 'rejected', reject_reason: reason, reviewed_by: req.user._id }
    );

        // [PHIÊN 7] Báo cho người gửi kèm lý do
    await baoBiTuChoi(reportSapTuChoi.map(r => r.user_id), suCo.category_code, reason, suCo._id);
    res.json({ message: 'Đã từ chối sự cố', incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐÁNH DẤU ĐÃ XỬ LÝ (chỉ sự cố đã duyệt)
exports.resolveIncident = async (req, res) => {
  try {
    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (suCo.status !== 'approved') {
      return res.status(400).json({ message: 'Chỉ sự cố đã duyệt mới đánh dấu đã xử lý được' });
    }

    suCo.status = 'resolved';
    suCo.resolved_at = new Date();
    await suCo.save();

        // [PHIÊN 7] Báo cho tất cả người đã báo sự cố này
    await baoDaXuLy(suCo);
    res.json({ message: 'Đã đánh dấu sự cố đã xử lý', incident: suCo });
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
    if (suCo.status !== 'approved') {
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
    let tuDong = false;
    if (suCo.gone_count >= NGUONG_DA_HET &&
        suCo.gone_count > suCo.still_count &&
        suCo.severity !== 'danger') {
      suCo.status = 'resolved';
      suCo.resolved_at = new Date();
      tuDong = true;
    }
    await suCo.save();
    if (tuDong) await baoDaXuLy(suCo);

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