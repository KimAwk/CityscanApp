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
  // [PHIÊN 24] Email (đăng ký mới bắt buộc) + liên kết Firebase Authentication
  // Tài khoản cũ không có email: KHÔNG tạo trường (sparse index bỏ qua) -> không bắt xác minh
  email: { type: String, lowercase: true, trim: true, unique: true, sparse: true },
  email_verified: { type: Boolean, default: false },
  firebase_uid: { type: String, unique: true, sparse: true },
  // [PHIÊN 27] Số điện thoại (dạng 0xxxxxxxxx). Đăng ký không qua Google dùng số điện thoại thay email;
  // tài khoản cũ tự thêm ở Cá nhân. Không có thì KHÔNG tạo trường (sparse index bỏ qua)
  phone: { type: String, trim: true, unique: true, sparse: true },
  // [DF_18] Lúc người dùng yêu cầu link đặt lại mật khẩu. Còn giá trị này thì mật khẩu CityScan đang lưu
  // chỉ được chấp nhận khi Firebase cũng còn nhận nó (chưa đặt mật khẩu mới)
  password_reset_at: { type: Date, default: null },
  auth_provider: { type: String, enum: ['password', 'google'], default: 'password' },
  // [PHIÊN 25] Ban quản lý cảnh cáo Kiểm duyệt viên (từ chối / ghi vi phạm sai), lưu lại để theo dõi
  moderator_warnings: [{
    at: { type: Date, default: Date.now },
    by: { type: require('mongoose').Schema.Types.ObjectId, ref: 'User', default: null },
    reason: { type: String, default: '' }
  }],
  // [PHIÊN 21] 4 vai trò: citizen (Người dân), moderator (Kiểm duyệt viên),
  // field_officer (Nhân viên hiện trường), manager (Ban quản lý). Xem config/roles.js
  // 'user', 'admin' là tên cũ: giữ trong enum để đọc được dữ liệu cũ, khởi động sẽ tự đổi sang tên mới
  role: {
    type: String,
    enum: ['citizen', 'moderator', 'field_officer', 'manager', 'user', 'admin'],
    default: 'citizen'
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
  // [PHIÊN 27] Thông tin cá nhân tự sửa ở màn Cá nhân / Tài khoản
  birth_date: { type: Date, default: null },
  username_changed_at: { type: Date, default: null }, // lần đổi tên đăng nhập gần nhất (3 tháng / lần)
  // [PHIÊN 13D] Khóa tài khoản spam
  is_locked: { type: Boolean, default: false },
  locked_reason: { type: String, default: '' },
  locked_at: { type: Date, default: null },
  // [PHIÊN 14B] Số báo cáo bị từ chối (vi phạm). Đủ 3 thì tự khóa; mở khóa thì về 0
  // [PHIÊN 21] = số vi phạm CÒN HIỆU LỰC trong bảng violations (tính lại mỗi lần ghi / thu hồi)
  reject_strikes: { type: Number, default: 0 },
  // [PHIÊN 21] KHÓA QUYỀN GỬI BÁO CÁO (khác khóa tài khoản is_locked ở trên):
  // vẫn đăng nhập, xem bản đồ, nhận cảnh báo nguy hiểm; chỉ không gửi được báo cáo mới
  report_locked: { type: Boolean, default: false },
  report_locked_at: { type: Date, default: null },
  report_locked_reason: { type: String, default: '' },
  // Lịch sử khóa / mở khóa quyền gửi báo cáo (giữ lại cho Ban quản lý xem)
  lock_events: {
    type: [{
      _id: false,
      kind: { type: String, enum: ['locked', 'unlocked'] },
      at: { type: Date, default: Date.now },
      by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null }, // null = hệ thống tự khóa
      reason: { type: String, default: '' }
    }],
    default: []
  },
  created_at: {
    type: Date,
    default: Date.now
  }
  
});
// [PHIÊN 7] Index không gian để tìm người dùng ở gần 1 sự cố
userSchema.index({ last_location: '2dsphere' });
userSchema.index({ home_location: '2dsphere' }); // [PHIÊN 9] tìm người có nhà gần sự cố

module.exports = mongoose.model('User', userSchema);
