const mongoose = require('mongoose');

// [PHIÊN 14B] PHIÊN GỬI PHẢN ÁNH: người dùng đã đi tới bước nào khi gửi 1 phản ánh
// 1 phiên bắt đầu khi người dùng chọn ảnh hoặc chọn loại sự cố trên màn "Gửi báo cáo".
// 5 bước, mỗi bước 20%:
//   photo (ảnh) -> ai (AI nhận diện ảnh) -> category (loại & mức độ) -> location (vị trí) -> submitted (gửi thành công)
// Phiên không gửi mà quá 30 phút không thao tác thì coi là "bỏ dở" (tính lúc thống kê, không lưu)
const STEPS = ['photo', 'ai', 'category', 'location', 'submitted'];

const reportSessionSchema = new mongoose.Schema({
  user_id: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  // Mã ngẫu nhiên do app tạo cho mỗi lần điền phản ánh
  key: { type: String, required: true, unique: true },

  // Thời điểm hoàn thành từng bước (null = chưa xong)
  steps: {
    photo: { type: Date, default: null },
    ai: { type: Date, default: null },
    category: { type: Date, default: null },
    location: { type: Date, default: null },
    submitted: { type: Date, default: null }
  },
  progress: { type: Number, default: 0 }, // % cao nhất đã đạt (0 - 100)

  // Kết quả AI nhận diện ngay lúc chọn ảnh
  ai_status: { type: String, enum: ['detected', 'no_detection', 'error', null], default: null },
  ai_label: { type: String, default: null },
  ai_confidence: { type: Number, default: null },

  category_code: { type: String, default: null }, // loại người dùng chọn (lúc cập nhật gần nhất)
  kept_ai_suggestion: { type: Boolean, default: null }, // lúc gửi có giữ loại AI gợi ý không
  report_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Report', default: null },

  started_at: { type: Date, default: Date.now, index: true },
  last_active_at: { type: Date, default: Date.now }
});

// % hoàn thành = số bước đã xong x 20
reportSessionSchema.methods.tinhTienDo = function () {
  const xong = STEPS.filter(b => this.steps && this.steps[b]).length;
  return Math.round((xong / STEPS.length) * 100);
};

const ReportSession = mongoose.model('ReportSession', reportSessionSchema);
ReportSession.STEPS = STEPS;

module.exports = ReportSession;
