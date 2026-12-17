const Report = require('../models/Report');
const Incident = require('../models/Incident');
const User = require('../models/User');
const ReportSession = require('../models/ReportSession');
const Violation = require('../models/Violation'); // [PHIÊN 21]
const { LOAI } = require('../config/categories'); // [PHIÊN 16]

// [PHIÊN 14E] LẤY DỮ LIỆU CHO DASHBOARD VÀ TRỢ LÝ ĐIỀU HÀNH (dùng chung, chỉ các trường cần)
// Quy mô khóa luận (vài nghìn bản ghi) tính trong bộ nhớ là đủ nhanh;
// khi dữ liệu lớn có thể chuyển sang MongoDB aggregate + lưu đệm kết quả vài phút
exports.layDuLieu = async () => {
  const [reports, incidents, users, sessions, violations] = await Promise.all([
    // [PHIÊN 16] Chỉ tính các loại đang dùng (bỏ Ngập nước, Khác)
    Report.find({ category_code: { $in: LOAI } })
      .select('user_id category_code status incident_id ai_predicted_category ' +
        'ai_confidence_score ai_reason ai_severity address_text created_at ' +
        'auto_approved auto_decision reviewed_by reviewed_at reject_code violation_counted')
      .sort({ created_at: -1 }) // mới nhất trước: lấy địa chỉ mới nhất cho mỗi sự cố
      .lean(),
    Incident.find({ category_code: { $in: LOAI } })
      .select('category_code status severity ai_severity report_count votes ' +
        'reviewed_at resolved_at resolved_by created_at updated_at auto_approved ' +
        'location still_count gone_count last_reported_at ' +
        // [PHIÊN 21] luồng xử lý + nghiệm thu
        'approved_at auto_approved_at reviewed_by assignee assigned_at completion.by completion.submitted_at ' +
        'completion.ai_status completion.distance_m verification return_count ai_flag_count resolved_via history')
      .lean(),
    User.find().select('username full_name avatar_url is_locked created_at role report_locked report_locked_at ' +
      'reject_strikes moderator_warnings').lean(), // [PHIÊN 25]
    ReportSession.find().lean(),
    Violation.find().select('user_id reason_code moderator_id created_at revoked revoked_at revoked_kind').lean()
  ]);
  return { reports, incidents, users, sessions, violations };
};

// Đọc tham số kỳ thống kê từ query (giống nhau cho dashboard và trợ lý)
//   month=YYYY-MM · compare=YYYY-MM · from/to=YYYY-MM-DD · range=7d|30d
exports.docKy = (query, KHOANG) => {
  const thang = /^\d{4}-\d{2}$/;
  const ngay = /^\d{4}-\d{2}-\d{2}$/;
  return {
    month: thang.test(query.month || '') ? query.month : null,
    compare: thang.test(query.compare || '') ? query.compare : null,
    from: ngay.test(query.from || '') ? query.from : null,
    to: ngay.test(query.to || '') ? query.to : null,
    range: KHOANG[query.range] ? query.range : null
  };
};
