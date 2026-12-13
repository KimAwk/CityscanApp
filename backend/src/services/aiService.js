const { LOAI_AI, TEN_LOAI_THUONG, chuanHoaNhan, datLoaiAI } = require('../config/categories'); // [PHIÊN 14D]

// [PHIÊN 22] AI CHẠY TRÊN ĐIỆN THOẠI
// Model YOLO (file .tflite) chạy ngay trên app: mobile/lib/services/ai_tren_may.dart.
// App gửi kèm kết quả nhận diện (trường ai_result, chuỗi JSON) khi gửi báo cáo và khi gửi ảnh nghiệm thu.
// Backend KHÔNG gọi AI service (Python) nữa: chỉ kiểm tra, làm sạch kết quả app gửi lên rồi dùng như cũ
// (AI tự duyệt, KNN đánh giá mức độ, khung vật thể vẽ lại trên ảnh).
//
// Dạng ai_result app gửi (giống hệt kết quả ai-service/app.py trả về trước đây):
// {
//   detections: [{ label, label_goc, confidence, bbox: [x1, y1, x2, y2], area_ratio }],
//   image_size: { width, height },          // ảnh đã xoay đúng chiều, bbox tính theo pixel ảnh này
//   quality: { brightness, sharpness, issues: ['too_dark' | 'too_bright' | 'blurry' | 'too_small'] },
//   classes: ['land_subsidence', 'fallen_tree', 'pothole', 'road_crack'],   // các lớp của model
//   model: 'cityscan_model.tflite', imgsz: 1024, ms: 1830                    // thông tin để thống kê
// }

// Các loại AI nhận diện được (config/categories.js). Cập nhật theo danh sách lớp model trên app gửi lên
const AI_HO_TRO = LOAI_AI;

const SO_VAT_THE_TOI_DA = 100;
const CANH_TOI_DA = 20000; // pixel, chặn số liệu vô lý
const VAN_DE_ANH = ['too_dark', 'too_bright', 'blurry', 'too_small'];

const laSo = (v) => typeof v === 'number' && Number.isFinite(v);
const kep = (v, a, b) => Math.min(b, Math.max(a, v));
const tron = (v, n) => Math.round(v * 10 ** n) / 10 ** n;

// ĐỌC KẾT QUẢ AI DO APP GỬI LÊN. Không tin số liệu từ app: kiểm tra từng trường, tính lại diện tích
// và bảng tổng hợp ở server. Trả về { detections, count, summary, image_size, quality } hoặc null
// (app không gửi / gửi sai dạng) -> báo cáo được chuyển cho kiểm duyệt viên như khi AI lỗi.
function docKetQuaTuMay(raw) {
  if (raw === undefined || raw === null || raw === '') return null;
  let data = raw;
  if (typeof raw === 'string') {
    if (raw.length > 100000) return null;
    try { data = JSON.parse(raw); } catch (_) { return null; }
  }
  if (!data || typeof data !== 'object' || !Array.isArray(data.detections)) return null;

  const w = Number(data.image_size?.width);
  const h = Number(data.image_size?.height);
  if (!laSo(w) || !laSo(h) || w < 1 || h < 1 || w > CANH_TOI_DA || h > CANH_TOI_DA) return null;

  // Danh sách lớp của model trên điện thoại -> các loại AI duyệt được
  if (Array.isArray(data.classes) && data.classes.length) datLoaiAI(data.classes.map(String));

  const detections = [];
  for (const d of data.detections.slice(0, SO_VAT_THE_TOI_DA)) {
    if (!d || typeof d !== 'object') continue;
    const label = chuanHoaNhan(d.label);
    if (!label || !AI_HO_TRO.includes(label)) continue; // lớp hệ thống không dùng -> bỏ qua
    const conf = Number(d.confidence);
    if (!laSo(conf)) continue;
    if (!Array.isArray(d.bbox) || d.bbox.length !== 4 || !d.bbox.every(v => laSo(Number(v)))) continue;
    const [x1, y1, x2, y2] = d.bbox.map(Number);
    const b = [kep(x1, 0, w), kep(y1, 0, h), kep(x2, 0, w), kep(y2, 0, h)];
    if (b[2] <= b[0] || b[3] <= b[1]) continue;
    detections.push({
      label,
      label_goc: String(d.label_goc ?? d.label).slice(0, 40),
      confidence: tron(kep(conf, 0, 1), 3),
      bbox: b.map(v => tron(v, 1)),
      area_ratio: tron(((b[2] - b[0]) * (b[3] - b[1])) / (w * h), 4)
    });
  }
  // Tin cậy cao nhất lên đầu: detections[0] là loại AI dự đoán
  detections.sort((a, b) => b.confidence - a.confidence);

  // Tổng hợp theo loại: số vật thể, tổng diện tích (chặn trần 1 vì khung có thể chồng nhau), tin cậy cao nhất
  const summary = {};
  detections.forEach(d => {
    const s = summary[d.label] || (summary[d.label] = { count: 0, area_ratio: 0, max_confidence: 0 });
    s.count += 1;
    s.area_ratio = tron(Math.min(1, s.area_ratio + d.area_ratio), 4);
    s.max_confidence = Math.max(s.max_confidence, d.confidence);
  });

  const q = data.quality && typeof data.quality === 'object' ? data.quality : {};
  const quality = {
    brightness: laSo(Number(q.brightness)) ? tron(Number(q.brightness), 1) : null,
    sharpness: laSo(Number(q.sharpness)) ? tron(Number(q.sharpness), 1) : null,
    issues: Array.isArray(q.issues) ? VAN_DE_ANH.filter(v => q.issues.includes(v)) : []
  };

  return {
    detections,
    count: detections.length,
    summary,
    image_size: { width: Math.round(w), height: Math.round(h) },
    quality,
    // Thông tin chạy trên máy (chỉ để ghi log / thống kê)
    device: {
      model: String(data.model || '').slice(0, 60),
      imgsz: laSo(Number(data.imgsz)) ? Number(data.imgsz) : null,
      ms: laSo(Number(data.ms)) ? Math.round(Number(data.ms)) : null
    }
  };
}

// Tính điểm tin cậy: ảnh AI nhận có khớp loại người dùng khai không
function tinhDiemTinCay(aiResult, categoryCode) {
  // App không gửi được kết quả AI (máy không chạy được model, bản app cũ...)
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

module.exports = { docKetQuaTuMay, tinhDiemTinCay };
