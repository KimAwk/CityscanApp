const mongoose = require('mongoose');

// INCIDENT = 1 sự cố thật ngoài đường = 1 pin trên bản đồ
// Nhiều report (của nhiều người) cùng chỗ, cùng loại sẽ gộp vào 1 incident
const incidentSchema = new mongoose.Schema({
  // Loại sự cố: pothole, land_subsidence, fallen_tree, road_crack (xem config/categories.js)
  category_code: { type: String, required: true },

  // Vị trí dạng GeoJSON. Chú ý thứ tự: [kinh độ, vĩ độ]
  location: {
    type: { type: String, enum: ['Point'], default: 'Point' },
    coordinates: { type: [Number], required: true }
  },

  // Vòng đời sự cố
  // [PHIÊN 21] thêm in_progress (nhân viên đã nhận) và pending_verification (chờ nghiệm thu)
  // Xem config/incidentFlow.js
  status: {
    type: String,
    enum: ['pending_review', 'approved', 'in_progress', 'pending_verification', 'rejected', 'resolved', 'expired'],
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
  auto_approved_at: { type: Date, default: null }, // lúc AI tự duyệt (giữ lại kể cả khi admin xem lại sau)

  // ===== [PHIÊN 21] XỬ LÝ + NGHIỆM THU =====
  // Lúc được duyệt LẦN ĐẦU (AI hoặc Kiểm duyệt viên): mốc tính hạn xử lý theo mức độ
  approved_at: { type: Date, default: null },
  // Nhân viên hiện trường đang giữ việc (chỉ 1 người, nhận bằng findOneAndUpdate có điều kiện)
  assignee: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  assigned_at: { type: Date, default: null },
  // Ảnh + vị trí lúc nhân viên báo đã sửa xong, và kết quả AI kiểm lại ảnh sau sửa
  completion: {
    type: {
      _id: false,
      by: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
      images: [String],
      image_hash: String, // chống dùng lại ảnh cũ (ảnh báo cáo, ảnh nghiệm thu khác)
      note: String,
      latitude: Number,
      longitude: Number,
      accuracy_m: Number,
      distance_m: Number, // cách vị trí sự cố bao nhiêu mét
      submitted_at: Date,
      // AI chạy lại trên ảnh sau sửa: checking | clear | still_detected | error
      ai_status: String,
      ai_label: String,
      ai_confidence: Number,
      ai_detections: { type: [{ _id: false, label: String, confidence: Number, box: [Number] }], default: undefined },
      ai_image_size: { type: { _id: false, width: Number, height: Number }, default: undefined }
    },
    default: null
  },
  // Kết quả nghiệm thu gần nhất (đạt / không đạt + lý do)
  verification: {
    type: {
      _id: false,
      result: { type: String, enum: ['pass', 'fail'] },
      reason: String,
      by: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
      at: Date
    },
    default: null
  },
  return_count: { type: Number, default: 0 }, // số lần nghiệm thu không đạt
  ai_flag_count: { type: Number, default: 0 }, // số lần AI vẫn thấy sự cố trong ảnh sau sửa
  resolved_via: { type: String, enum: ['verification', 'citizens', 'moderator', null], default: null },
  overdue_notified_at: { type: Date, default: null }, // đã báo Ban quản lý quá hạn chưa
  // Nhật ký các bước: ai làm gì, lúc nào (vẽ dòng thời gian, kiểm tra chéo)
  history: {
    type: [{
      _id: false,
      action: {
        type: String,
        enum: ['approved', 'claimed', 'assigned', 'submitted', 'verified_pass', 'verified_fail',
          'revoked', 'overdue', 'closed_citizens', 'closed_moderator']
      },
      by: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
      to: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null }, // giao cho ai
      at: { type: Date, default: Date.now },
      note: { type: String, default: '' }
    }],
    default: []
  }
}, {
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' }
});

// Index không gian, BẮT BUỘC để dùng $near tìm sự cố gần
incidentSchema.index({ location: '2dsphere' });
incidentSchema.index({ status: 1, assignee: 1 }); // [PHIÊN 21] danh sách việc của nhân viên


// [PHIÊN 14B] Hàm goNguoiBao đã chuyển sang services/incidentService.js
// (để ở file model thì bị module.exports bên dưới ghi đè, reportController gọi sẽ lỗi)

module.exports = mongoose.model('Incident', incidentSchema);