const mongoose = require('mongoose');

// [PHIÊN 25] YÊU CẦU KIỂM TRA LẠI của người dân bị khóa quyền gửi báo cáo
// - Mỗi lần bị khóa được gửi tối đa 2 yêu cầu (đếm theo lock_at = lúc bị khóa)
// - Lần 1: Kiểm duyệt viên xem, nhưng KHÔNG phải người đã ghi các vi phạm đó (không tự xét lại mình)
//   Lần 2 (hoặc không còn Kiểm duyệt viên nào khác): Ban quản lý xem
// - Người xem chọn vi phạm nào ghi sai để thu hồi. Còn dưới mức khóa thì tự mở khóa
const appealSchema = new mongoose.Schema({
  user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  message: { type: String, default: '' }, // người dân giải thích vì sao thấy bị khóa oan
  attempt: { type: Number, enum: [1, 2], required: true },
  level: { type: String, enum: ['moderator', 'manager'], required: true },
  lock_at: { type: Date, default: null }, // lần khóa mà yêu cầu này thuộc về
  violation_ids: [{ type: mongoose.Schema.Types.ObjectId, ref: 'Violation' }],
  // Kiểm duyệt viên đã ghi các vi phạm trên: không được xem yêu cầu này
  excluded_moderators: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
  status: { type: String, enum: ['pending', 'accepted', 'rejected'], default: 'pending' },
  handled_by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  handled_at: { type: Date, default: null },
  decision_note: { type: String, default: '' },
  revoked_ids: [{ type: mongoose.Schema.Types.ObjectId, ref: 'Violation' }],
  created_at: { type: Date, default: Date.now }
});

appealSchema.index({ status: 1, level: 1, created_at: 1 });
appealSchema.index({ user_id: 1, lock_at: 1 });

module.exports = mongoose.model('Appeal', appealSchema);
