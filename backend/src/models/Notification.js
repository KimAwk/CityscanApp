const mongoose = require('mongoose');

// THÔNG BÁO trong app: mỗi dòng là 1 thông báo gửi cho 1 người
const notificationSchema = new mongoose.Schema({
  user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  type: {
    type: String,
    enum: ['report_approved', 'report_rejected', 'incident_resolved', 'danger_nearby', 'danger_near_home'],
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