const axios = require('axios');
const FormData = require('form-data');
const fs = require('fs');
const path = require('path');

const AI_SERVICE_URL = 'http://localhost:5000/predict';

// Gửi ảnh sang AI service, nhận về kết quả nhận diện
async function analyzeImage(imagePath) {
  try {
    const form = new FormData();
    // imagePath dạng /uploads/xxx.jpg → lấy file thật trong thư mục backend
    const fullPath = path.join(__dirname, '../../', imagePath);
    form.append('image', fs.createReadStream(fullPath));

    const response = await axios.post(AI_SERVICE_URL, form, {
      headers: form.getHeaders(),
      timeout: 30000, // chờ tối đa 30 giây
    });

    return response.data; // { detections: [...], count: N }
  } catch (error) {
    console.error('Lỗi gọi AI service:', error.message);
    return null; // AI lỗi thì trả null, không làm sập luồng
  }
}

// Tính điểm tin cậy: ảnh AI nhận có khớp loại người dùng khai không
function tinhDiemTinCay(aiResult, categoryCode) {
  // Nếu AI service lỗi/không phản hồi
  if (!aiResult || !aiResult.detections) {
    return { score: 0.5, reason: 'AI không phân tích được ảnh, cần người duyệt' };
  }

  const detections = aiResult.detections;

  // Không phát hiện gì trong ảnh
  if (detections.length === 0) {
    return { score: 0.3, reason: 'AI không phát hiện vấn đề nào trong ảnh' };
  }

  // Map loại người dùng khai sang nhãn AI (model hiện chỉ có Pothole)
  const mapCategory = {
    'pothole': 'pothole',
    'flood': 'flood',
    'landslide': 'landslide',
    'fallen_tree': 'fallen_tree',
  };
  const expectedLabel = mapCategory[categoryCode];

  // Nếu loại này AI chưa biết nhận diện (ngập, sụt lở, cây đổ...)
  if (!expectedLabel) {
    return { score: 0.5, reason: 'AI chưa hỗ trợ nhận diện loại này, cần người duyệt' };
  }

  // Tìm phát hiện khớp loại khai, lấy độ tin cậy cao nhất
  const matched = detections.filter(d => d.label === expectedLabel);
  if (matched.length > 0) {
    const maxConf = Math.max(...matched.map(d => d.confidence));
    return {
      score: maxConf,
      reason: `AI xác nhận có ${expectedLabel} trong ảnh (${matched.length} vị trí, tin cậy ${maxConf})`
    };
  }

  // Ảnh có vật thể nhưng không khớp loại khai
  const foundLabels = detections.map(d => d.label).join(', ');
  return {
    score: 0.2,
    reason: `AI phát hiện "${foundLabels}" nhưng không khớp loại "${categoryCode}" người dùng khai`
  };
}

module.exports = { analyzeImage, tinhDiemTinCay };