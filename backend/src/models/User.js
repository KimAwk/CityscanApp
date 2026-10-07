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
    enum: ['user', 'admin'],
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
  created_at: {
    type: Date,
    default: Date.now
  }
  
});
// [PHIÊN 7] Index không gian để tìm người dùng ở gần 1 sự cố
userSchema.index({ last_location: '2dsphere' });

module.exports = mongoose.model('User', userSchema);