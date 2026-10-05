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
  reviewed_by: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    default: null
  },
  final_priority: { type: Number, default: null },
  created_at: {
    type: Date,
    default: Date.now
  }
});

// Tạo index địa lý để tìm report gần nhau (dùng cho phát hiện trùng + Priority Score)
reportSchema.index({ location: '2dsphere' });
// [PHIÊN 3] Tìm nhanh các report của 1 sự cố
reportSchema.index({ incident_id: 1 });

module.exports = mongoose.model('Report', reportSchema);