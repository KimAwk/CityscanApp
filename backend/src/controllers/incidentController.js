const mongoose = require('mongoose');
const Incident = require('../models/Incident');
const Report = require('../models/Report');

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

    if (category_code) suCo.category_code = category_code;
    suCo.severity = severity;
    suCo.status = 'approved';
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    await suCo.save();

    // Duyệt sự cố = duyệt luôn các báo cáo đang chờ bên trong
    const kq = await Report.updateMany(
      { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
      { status: 'confirmed', reviewed_by: req.user._id }
    );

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

    // Từ chối sự cố = từ chối luôn mọi báo cáo bên trong, cùng lý do
    await Report.updateMany(
      { incident_id: suCo._id, status: { $ne: 'rejected' } },
      { status: 'rejected', reject_reason: reason, reviewed_by: req.user._id }
    );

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

    res.json({ message: 'Đã đánh dấu sự cố đã xử lý', incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};