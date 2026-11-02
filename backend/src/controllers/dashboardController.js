const Report = require('../models/Report');
const Incident = require('../models/Incident');
const User = require('../models/User');
const ReportSession = require('../models/ReportSession'); // [PHIÊN 14B]
const { tinhDashboard, KHOANG } = require('../services/dashboardService');

// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH (chỉ Ban quản lý)
// [PHIÊN 14B] GET /api/dashboard?month=2026-11      -> theo tháng (mặc định: tháng này)
//             GET /api/dashboard?range=7d | 30d     -> xem nhanh 7 / 30 ngày qua
// [PHIÊN 14D] GET /api/dashboard?month=2026-11&compare=2026-08     -> so sánh 2 tháng
//             GET /api/dashboard?from=2026-09-15&to=2026-10-20     -> khoảng ngày tùy chọn
// Lấy dữ liệu cần thiết (chỉ các trường dùng tới) rồi giao cho dashboardService tính.
// Quy mô khóa luận (vài nghìn bản ghi) tính trong bộ nhớ là đủ nhanh;
// khi dữ liệu lớn có thể chuyển sang MongoDB aggregate + lưu đệm kết quả vài phút
exports.getDashboard = async (req, res) => {
  try {
    const month = /^\d{4}-\d{2}$/.test(req.query.month || '') ? req.query.month : null;
    const range = KHOANG[req.query.range] ? req.query.range : null;
    const compare = /^\d{4}-\d{2}$/.test(req.query.compare || '') ? req.query.compare : null;
    const ngay = /^\d{4}-\d{2}-\d{2}$/;
    const from = ngay.test(req.query.from || '') ? req.query.from : null;
    const to = ngay.test(req.query.to || '') ? req.query.to : null;

    const [reports, incidents, users, sessions] = await Promise.all([
      Report.find()
        .select('user_id category_code status incident_id ai_predicted_category ' +
          'ai_confidence_score ai_reason ai_severity address_text created_at ' +
          'auto_approved auto_decision')
        .sort({ created_at: -1 }) // mới nhất trước: lấy địa chỉ mới nhất cho mỗi sự cố
        .lean(),
      Incident.find()
        .select('category_code status severity ai_severity report_count votes ' +
          'reviewed_at resolved_at resolved_by created_at updated_at auto_approved')
        .lean(),
      User.find().select('username full_name avatar_url is_locked created_at').lean(),
      ReportSession.find().lean()
    ]);

    res.json(tinhDashboard({
      reports, incidents, users, sessions, now: Date.now(), range, month, compare, from, to
    }));
  } catch (error) {
    console.error('Lỗi getDashboard:', error.message);
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
