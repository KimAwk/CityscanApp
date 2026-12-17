const mongoose = require('mongoose');

// THÔNG BÁO trong app: mỗi dòng là 1 thông báo gửi cho 1 người
const notificationSchema = new mongoose.Schema({
  user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  type: {
    type: String,
    enum: ['report_approved', 'report_rejected', 'incident_resolved', 'danger_nearby', 'danger_near_home',
      // [PHIÊN 21] luồng xử lý + nghiệm thu + vi phạm
      'task_assigned', 'task_returned', 'task_revoked', 'task_verified', 'task_overdue',
      'verification_needed', 'report_locked', 'report_unlocked', 'violation_revoked',
      // [PHIÊN 25] yêu cầu kiểm tra lại khi bị khóa
      'appeal_new', 'appeal_result',
      // [PHIÊN 25] kiểm soát Kiểm duyệt viên
      'moderator_warning', 'moderator_flag'],
    required: true
  },
  title: { type: String, required: true },
  body: { type: String, required: true },
  incident_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Incident', default: null },
  read: { type: Boolean, default: false },
  created_at: { type: Date, default: Date.now }
});

// Lấy thông báo của 1 người, mới nhất trước
notificationSchema.index({ user_id: 1, created_at: -1 });

module.exports = mongoose.model('Notification', notificationSchema);