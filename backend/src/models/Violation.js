const mongoose = require('mongoose');

// [PHIÊN 21] VI PHẠM: mỗi dòng = 1 báo cáo bị Kiểm duyệt viên từ chối vì lỗi cố ý (xem config/violations.js)
// Không bao giờ xóa: mở khóa / thu hồi chỉ đánh dấu revoked để vẫn giữ lịch sử
const violationSchema = new mongoose.Schema({
  user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  report_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Report', default: null },
  incident_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Incident', default: null },
  // fake_image | spam | false_location | wrong_type_warned | legacy (vi phạm cũ trước Phiên 21)
  reason_code: { type: String, required: true },
  note: { type: String, default: '' },
  category_code: { type: String, default: null },
  // Kiểm duyệt viên nào ghi (kiểm tra chéo: ai hay từ chối, bị Ban quản lý thu hồi bao nhiêu lần)
  moderator_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  created_at: { type: Date, default: Date.now },
  // Thu hồi (Ban quản lý thấy từ chối sai, hoặc mở khóa cho người dân)
  revoked: { type: Boolean, default: false },
  revoked_by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  revoked_at: { type: Date, default: null },
  revoked_reason: { type: String, default: '' },
  revoked_kind: { type: String, enum: ['single', 'unlock', null], default: null }
});

violationSchema.index({ user_id: 1, revoked: 1 });
violationSchema.index({ created_at: -1 });

module.exports = mongoose.model('Violation', violationSchema);
