const mongoose = require('mongoose');

const reportSchema = new mongoose.Schema({
  user_id: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  category_code: {
    type: String,
    required: true
  },
  description: {
    type: String,
    default: ''
  },
  // Vị trí dạng GeoJSON để MongoDB truy vấn theo khoảng cách
  location: {
    type: {
      type: String,
      enum: ['Point'],
      default: 'Point'
    },
    coordinates: {
      type: [Number], // [kinh độ, vĩ độ]
      required: true
    }
  },
  address_text: {
    type: String,
    default: ''
  },
  images: [
    {
      type: String // đường dẫn tới ảnh
    }
  ],
  // Các trường AI sẽ điền ở phiên sau
  ai_predicted_category: { type: String, default: null },
  ai_confidence_score: { type: Number, default: null },
  priority_score: { type: Number, default: null },
  ai_reason: { type: String, default: null },
  // Trạng thái vòng đời
  status: {
    type: String,
    enum: ['pending_ai', 'pending_review', 'confirmed', 'rejected', 'resolved'],
    default: 'pending_ai'
  },
  // [PHIÊN 3] Report này thuộc sự cố nào
  incident_id: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'Incident',
    default: null
  },
    // [PHIÊN 4] Câu trả lời của người gửi cho câu hỏi theo loại (VD: 'giua_lan', 'nua_banh')
  user_answer: { type: String, default: null },
  // [PHIÊN 4] Mức độ AI gợi ý cho report này
  ai_severity: {
    type: String,
    enum: ['low', 'medium', 'high', 'danger', null],
    default: null
  },
    // [PHIÊN 4] Giải thích vì sao ra mức đó (admin xem ở Phiên 5)
  ai_severity_reason: { type: String, default: null },
    // [PHIÊN 5] Lý do admin từ chối (người gửi xem ở màn "Báo cáo của tôi")
  reject_reason: { type: String, default: null },
  // [PHIÊN 21] Mã lý do chuẩn (config/violations.js) và báo cáo này có bị tính vi phạm không
  reject_code: { type: String, default: null },
  violation_counted: { type: Boolean, default: false },
    // [PHIÊN 8] "Dấu vân tay" của ảnh, để phát hiện ảnh gửi lại
  image_hash: { type: String, default: null, index: true },
  reviewed_by: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    default: null
  },
  final_priority: { type: Number, default: null },
  // [PHIÊN 14B] Mức độ do KNN đánh giá: độ tin cậy + đặc trưng đầu vào (để làm mẫu học khi admin chốt)
  ai_severity_confidence: { type: Number, default: null },
  ai_features: {
    type: {
      _id: false,
      answer: String,
      answer_level: Number,
      count: Number,
      area_ratio: Number,
      confidence: Number,
      ai_ok: Boolean
    },
    default: null
  },
  // [PHIÊN 14B] AI tự duyệt: true = AI xác nhận và duyệt luôn, không qua quản trị viên
  auto_approved: { type: Boolean, default: false },
  // Lý do quyết định: ai_matched (tự duyệt) | no_detection | category_mismatch | low_confidence
  //                   | unsupported (loại AI chưa học, vd nứt đường) | ai_error -> chờ quản trị viên
  auto_decision: { type: String, default: null },
  // [PHIÊN 14C] Lúc báo cáo được duyệt / từ chối (bởi AI hoặc quản trị viên): người gửi xem ở Lịch sử
  reviewed_at: { type: Date, default: null },
  // [PHIÊN 14C] Khung các vật thể AI nhận diện, tọa độ chuẩn hóa 0..1 theo ảnh đã xoay đúng chiều
  // [x1, y1, x2, y2]: app vẽ khung lên ảnh để người gửi thấy AI nhận ra những gì
  ai_detections: {
    type: [{ _id: false, label: String, confidence: Number, box: [Number] }],
    default: undefined
  },
  ai_image_size: { type: { _id: false, width: Number, height: Number }, default: null },
  created_at: {
    type: Date,
    default: Date.now
  }
});

// Tạo index địa lý để tìm report gần nhau (dùng cho phát hiện trùng + Priority Score)
reportSchema.index({ location: '2dsphere' });
// [PHIÊN 3] Tìm nhanh các report của 1 sự cố
reportSchema.index({ incident_id: 1 });
// [PHIÊN 28] Hai bước chống spam lúc gửi: ảnh đã gửi chưa, người này gửi bao nhiêu báo cáo gần đây
reportSchema.index({ image_hash: 1 });
reportSchema.index({ user_id: 1, created_at: -1 });

module.exports = mongoose.model('Report', reportSchema);