const mongoose = require('mongoose');

// INCIDENT = 1 sự cố thật ngoài đường = 1 pin trên bản đồ
// Nhiều report (của nhiều người) cùng chỗ, cùng loại sẽ gộp vào 1 incident
const incidentSchema = new mongoose.Schema({
  // Loại sự cố: pothole, landslide, fallen_tree, crack (xem config/categories.js)
  category_code: { type: String, required: true },

  // Vị trí dạng GeoJSON. Chú ý thứ tự: [kinh độ, vĩ độ]
  location: {
    type: { type: String, enum: ['Point'], default: 'Point' },
    coordinates: { type: [Number], required: true }
  },

  // Vòng đời sự cố
  status: {
    type: String,
    enum: ['pending_review', 'approved', 'rejected', 'resolved', 'expired'],
    default: 'pending_review'
  },

  // Số người khác nhau đã báo, và danh sách id của họ
  report_count: { type: Number, default: 1 },
    // [PHIÊN 4] Mức độ: AI gợi ý (cao nhất trong các report) và mức admin chốt (Phiên 5)
  ai_severity: {
    type: String,
    enum: ['low', 'medium', 'high', 'danger', null],
    default: null
  },
  severity: {
    type: String,
    enum: ['low', 'medium', 'high', 'danger', null],
    default: null
  },
  reporter_ids: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],

  last_reported_at: { type: Date, default: Date.now },
  
  // [PHIÊN 8] Người dân xác nhận sự cố còn hay hết (mỗi người 1 phiếu, đổi ý được)
  votes: [{
    _id: false,
    user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
    value: { type: String, enum: ['still', 'gone'] },
    at: { type: Date, default: Date.now }
  }],
  still_count: { type: Number, default: 0 },
  gone_count: { type: Number, default: 0 },
  last_confirmed_at: { type: Date, default: null }, // lần gần nhất có người bấm "Vẫn còn"
  reject_reason: { type: String, default: null },
    // [PHIÊN 5] Admin nào duyệt/từ chối, lúc nào
  reviewed_by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  reviewed_at: { type: Date, default: null },
  resolved_at: { type: Date, default: null },
  // [PHIÊN 13E] Ai đóng sự cố. null = tự đóng do nhiều người dân xác nhận "Đã hết"
  resolved_by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  // [PHIÊN 14B] true = AI tự duyệt (reviewed_by = null); quản trị viên duyệt lại thì về false
  auto_approved: { type: Boolean, default: false },
  auto_approved_at: { type: Date, default: null } // lúc AI tự duyệt (giữ lại kể cả khi admin xem lại sau)
}, {
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' }
});

// Index không gian, BẮT BUỘC để dùng $near tìm sự cố gần
incidentSchema.index({ location: '2dsphere' });


// [PHIÊN 14B] Hàm goNguoiBao đã chuyển sang services/incidentService.js
// (để ở file model thì bị module.exports bên dưới ghi đè, reportController gọi sẽ lỗi)

module.exports = mongoose.model('Incident', incidentSchema);