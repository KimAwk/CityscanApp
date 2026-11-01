const mongoose = require('mongoose');

const userSchema = new mongoose.Schema({
  username: {
    type: String,
    required: true,
    unique: true,
    trim: true
  },
  password: {
    type: String,
    required: true
  },
  full_name: {
    type: String,
    required: true
  },
  role: {
    type: String,
    enum: ['user', 'admin', 'manager'], // [PHIÊN 14] thêm 'manager' = Ban quản lý
    default: 'user'
  },
  trust_history: {
    type: Number,
    default: 0.5
  },
    // [PHIÊN 7] Vị trí gần nhất, để gửi cảnh báo sự cố nguy hiểm ở gần
  last_location: {
    type: { type: String, enum: ['Point'] },
    // default: undefined để tài khoản chưa có vị trí KHÔNG bị tạo mảng rỗng (sẽ làm hỏng index)
    coordinates: { type: [Number], default: undefined }
  },
  last_location_at: { type: Date, default: null },
  fcm_tokens: [{ type: String }],
    // [PHIÊN 9] Địa chỉ nhà mặc định để nhận cảnh báo sự cố quanh nhà
  home_location: {
    type: { type: String, enum: ['Point'] },
    coordinates: { type: [Number], default: undefined }
  },
  home_address_text: { type: String, default: '' },
  home_alert_radius: { type: Number, enum: [1000, 2000, 5000], default: 1000 }, // mét
  avatar_url: { type: String, default: '' }, // [PHIÊN 12] VD: /uploads/avatars/abc_123.jpg
  // [PHIÊN 13D] Khóa tài khoản spam
  is_locked: { type: Boolean, default: false },
  locked_reason: { type: String, default: '' },
  locked_at: { type: Date, default: null },
  // [PHIÊN 14B] Số báo cáo bị từ chối (vi phạm). Đủ 3 thì tự khóa; mở khóa thì về 0
  reject_strikes: { type: Number, default: 0 },
  created_at: {
    type: Date,
    default: Date.now
  }
  
});
// [PHIÊN 7] Index không gian để tìm người dùng ở gần 1 sự cố
userSchema.index({ last_location: '2dsphere' });
userSchema.index({ home_location: '2dsphere' }); // [PHIÊN 9] tìm người có nhà gần sự cố

module.exports = mongoose.model('User', userSchema);