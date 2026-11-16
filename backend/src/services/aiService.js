const axios = require('axios');
const FormData = require('form-data');
const fs = require('fs');
const path = require('path');
const { LOAI_AI, TEN_LOAI_THUONG, chuanHoaNhan, datLoaiAI } = require('../config/categories'); // [PHIÊN 14D]

// Địa chỉ AI service lấy từ .env (mặc định chạy chung máy với backend)
const AI_SERVICE_URL = process.env.AI_SERVICE_URL || 'http://localhost:5000';

// [PHIÊN 14D] Các loại AI nhận diện được lấy từ config/categories.js.
// [PHIÊN 20] Mảng này được cập nhật theo lớp của model đang chạy (capNhatLoaiAI bên dưới)
const AI_HO_TRO = LOAI_AI;

// [PHIÊN 20] HỎI AI SERVICE MODEL ĐANG CÓ NHỮNG LỚP NÀO
// GET {AI_SERVICE_URL}/ trả về classes (vd ['pothole','road_crack','fallen_tree','Land-Subsidence'])
// -> chuẩn hóa thành mã loại -> ghi vào LOAI_AI. Hỏi lúc khởi động, rồi 5 phút / lần
// (thay file model và chạy lại AI service là backend tự biết, không phải sửa code)
let daBietLopModel = false;
async function capNhatLoaiAI() {
  try {
    const { data } = await axios.get(`${AI_SERVICE_URL}/`, { timeout: 3000 });
    const lop = Array.isArray(data?.classes) ? data.classes : [];
    const truoc = LOAI_AI.join(',');
    if (datLoaiAI(lop)) {
      if (!daBietLopModel || truoc !== LOAI_AI.join(',')) {
        console.log(`🤖 Model AI nhận diện được: ${LOAI_AI.map(l => TEN_LOAI_THUONG[l]).join(', ')}` +
          ` (lớp của model: ${lop.join(', ')})`);
      }
      daBietLopModel = true;
    }
  } catch (_) {
    // AI service chưa chạy: giữ danh sách cũ, lần sau hỏi lại
  }
}
if (process.env.NODE_ENV !== 'test') {
  capNhatLoaiAI();
  setInterval(capNhatLoaiAI, 5 * 60 * 1000).unref();
}

// [PHIÊN 14D] Chỉ giữ kết quả của các loại hệ thống còn dùng (model cũ vẫn có lớp 'flood' -> bỏ qua)
// [PHIÊN 20] Đổi nhãn model về mã loại (vd 'Land-Subsidence' -> 'land_subsidence') trước khi lọc,
// nên mọi chỗ phía sau (tự duyệt, KNN, khung vẽ trên ảnh) chỉ làm việc với mã loại chuẩn
const locKetQua = (data) => {
  if (!data || !Array.isArray(data.detections)) return data;
  const detections = data.detections
    .map(d => ({ ...d, label_goc: d.label, label: chuanHoaNhan(d.label) }))
    .filter(d => d.label && AI_HO_TRO.includes(d.label));
  // Gộp lại bảng tổng hợp theo mã loại (2 nhãn khác nhau có thể cùng về 1 mã)
  const summary = {};
  Object.entries(data.summary || {}).forEach(([k, v]) => {
    const ma = chuanHoaNhan(k);
    if (!ma || !AI_HO_TRO.includes(ma)) return;
    const s = summary[ma] || { count: 0, area_ratio: 0, max_confidence: 0 };
    s.count += v.count || 0;
    s.area_ratio = Math.min(1, s.area_ratio + (v.area_ratio || 0));
    s.max_confidence = Math.max(s.max_confidence, v.max_confidence || 0);
    summary[ma] = s;
  });
  return { ...data, detections, count: detections.length, summary };
};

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

    if (!daBietLopModel) capNhatLoaiAI(); // AI service vừa chạy lên: hỏi luôn danh sách lớp
    return locKetQua(response.data);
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

  // Loại model đang chạy chưa học (vd: model cũ chưa có nứt đường)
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
      reason: `AI xác nhận có ${TEN_LOAI_THUONG[categoryCode] || categoryCode} trong ảnh ` +
        `(${matched.length} vị trí, tin cậy ${maxConf})`
    };
  }

  // Ảnh có vật thể nhưng không khớp loại khai
  const foundLabels = [...new Set(detections.map(d => TEN_LOAI_THUONG[d.label] || d.label))].join(', ');
  return {
    score: 0.2,
    reason: `AI phát hiện "${foundLabels}" nhưng không khớp loại ` +
      `"${TEN_LOAI_THUONG[categoryCode] || categoryCode}" người dùng khai`
  };
}

module.exports = { analyzeImage, tinhDiemTinCay, capNhatLoaiAI, locKetQua };
