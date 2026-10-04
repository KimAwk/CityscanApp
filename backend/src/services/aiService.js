const axios = require('axios');
const FormData = require('form-data');
const fs = require('fs');
const path = require('path');

// Địa chỉ AI service lấy từ .env (mặc định chạy chung máy với backend)
const AI_SERVICE_URL = process.env.AI_SERVICE_URL || 'http://localhost:5000';

// Các loại model hiện nhận diện được (model 4 lớp: pothole, flood, landslide, fallen_tree)
// Loại 'other' (Khác) không có trong model nên luôn cần người duyệt
const AI_HO_TRO = ['pothole', 'flood', 'landslide', 'fallen_tree'];

// Gửi ảnh sang AI service, nhận về kết quả nhận diện
// Trả về { detections, count, summary, image_size } hoặc null nếu AI lỗi
async function analyzeImage(imagePath) {
  try {
    // imagePath dạng /uploads/xxx.jpg → lấy file thật trong thư mục backend
    const fullPath = path.join(__dirname, '../../', imagePath);
    if (!fs.existsSync(fullPath)) {
      console.error('Lỗi gọi AI service: không tìm thấy ảnh', fullPath);
      return null;
    }

    const form = new FormData();
    form.append('image', fs.createReadStream(fullPath));

    const response = await axios.post(`${AI_SERVICE_URL}/predict`, form, {
      headers: form.getHeaders(),
      timeout: 30000, // chờ tối đa 30 giây
    });

    return response.data;
  } catch (error) {
    if (error.code === 'ECONNREFUSED') {
      console.error(`Lỗi gọi AI service: không kết nối được ${AI_SERVICE_URL} (AI service đã chạy chưa?)`);
    } else {
      console.error('Lỗi gọi AI service:', error.response?.data?.error || error.message);
    }
    return null; // AI lỗi thì trả null, không làm sập luồng
  }
}

// Tính điểm tin cậy: ảnh AI nhận có khớp loại người dùng khai không
function tinhDiemTinCay(aiResult, categoryCode) {
  // Nếu AI service lỗi/không phản hồi
  if (!aiResult || !Array.isArray(aiResult.detections)) {
    return { score: 0.5, reason: 'AI không phân tích được ảnh, cần người duyệt' };
  }

  // Loại AI không nhận diện được (vd: Khác)
  if (!AI_HO_TRO.includes(categoryCode)) {
    return { score: 0.5, reason: 'AI không nhận diện loại này, cần người duyệt' };
  }

  const detections = aiResult.detections;

  // Không phát hiện gì trong ảnh
  if (detections.length === 0) {
    return { score: 0.3, reason: 'AI không phát hiện vấn đề nào trong ảnh' };
  }

  // Tìm phát hiện khớp loại khai (không phân biệt hoa thường), lấy độ tin cậy cao nhất
  const matched = detections.filter(d => String(d.label).toLowerCase() === categoryCode);
  if (matched.length > 0) {
    const maxConf = Math.max(...matched.map(d => d.confidence));
    return {
      score: maxConf,
      reason: `AI xác nhận có ${categoryCode} trong ảnh (${matched.length} vị trí, tin cậy ${maxConf})`
    };
  }

  // Ảnh có vật thể nhưng không khớp loại khai
  const foundLabels = [...new Set(detections.map(d => d.label))].join(', ');
  return {
    score: 0.2,
    reason: `AI phát hiện "${foundLabels}" nhưng không khớp loại "${categoryCode}" người dùng khai`
  };
}

module.exports = { analyzeImage, tinhDiemTinCay };
