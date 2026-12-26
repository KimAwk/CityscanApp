const { dungChung } = require('../services/boNhoTam');
const fs = require('fs');
const crypto = require('crypto');
const Report = require('../models/Report');
const Incident = require('../models/Incident');
const { docKetQuaTuMay, tinhDiemTinCay } = require('../services/aiService'); // [PHIÊN 22] AI chạy trên điện thoại
const { luuCacAnh } = require('../services/khoAnh'); // [PHIÊN 23] ảnh lưu cả trong MongoDB
const anhCho = require('../services/anhCho'); // [PHIÊN 28] ảnh app tải lên trước khi bấm Gửi
const { ganHoacTaoMoi, goNguoiBao, tinhLaiMucAI, tuDuyetSuCo } = require('../services/incidentService');
const { coCauHoi, cauTraLoiHopLe, danhGiaMucDo } = require('../services/severityService');
const { baoBiTuChoi } = require('../services/notificationService');
const { danhDauDaGui } = require('./reportSessionController'); // [PHIÊN 14B]
const { SO_LAN_KHOA, ghiViPham, tomTatViPham } = require('../services/strikeService'); // [PHIÊN 14B]
const { maViPham } = require('../config/violations'); // [PHIÊN 21]

// [PHIÊN 14B] Các loại model AI nhận diện được, và tên tiếng Việt để báo cho người dùng
// [PHIÊN 14D] Lấy từ danh mục dùng chung (đã bỏ Ngập nước và Khác, thêm Nứt đường)
const { LOAI, LOAI_AI, laLoaiHopLe } = require('../config/categories');

// [PHIÊN 14B] ĐIỀU KIỆN AI TỰ DUYỆT: loại AI tin nhất (detections[0]) TRÙNG loại người gửi chọn
// và độ tin cậy >= ngưỡng. Còn lại để quản trị viên duyệt, kèm lý do
const NGUONG_TU_DUYET = 0.5;
const xetTuDuyet = (category_code, aiResult) => {
  if (!LOAI_AI.includes(category_code)) return { auto: false, reason: 'unsupported' };
  if (!aiResult || !Array.isArray(aiResult.detections)) return { auto: false, reason: 'ai_error' };
  const dau = aiResult.detections[0];
  if (!dau) return { auto: false, reason: 'no_detection' };
  // Người dùng đổi sang loại khác loại AI nhận ra -> không tự duyệt
  if (String(dau.label).toLowerCase() !== category_code) return { auto: false, reason: 'category_mismatch' };
  if (dau.confidence < NGUONG_TU_DUYET) return { auto: false, reason: 'low_confidence' };
  return { auto: true, reason: 'ai_matched' };
};
exports.NGUONG_TU_DUYET = NGUONG_TU_DUYET;
const NGUONG_TIN_CAY_MUC_DO = 0.6; // [PHIÊN 27] độ tin cậy KNN tối thiểu để AI tự chốt mức

// [PHIÊN 14C] Khung vật thể AI thấy -> tọa độ 0..1 (không phụ thuộc cỡ ảnh) để app vẽ lại trên ảnh
const SO_KHUNG_TOI_DA = 30;
const khungAI = (aiResult) => {
  const w = aiResult?.image_size?.width;
  const h = aiResult?.image_size?.height;
  if (!w || !h || !Array.isArray(aiResult.detections)) return undefined;
  const tron = (v) => Math.round(Math.min(1, Math.max(0, v)) * 10000) / 10000;
  return aiResult.detections
    .filter(d => Array.isArray(d.bbox) && d.bbox.length === 4)
    .slice(0, SO_KHUNG_TOI_DA)
    .map(d => ({
      label: String(d.label).toLowerCase(),
      confidence: d.confidence,
      box: [tron(d.bbox[0] / w), tron(d.bbox[1] / h), tron(d.bbox[2] / w), tron(d.bbox[3] / h)]
    }));
};

exports.khungAI = khungAI; // [PHIÊN 21] dùng lại cho ảnh nghiệm thu

// [PHIÊN 8] Chống spam: tối đa 5 báo cáo trong 10 phút cho mỗi tài khoản
const GIOI_HAN_SO_BAO = 5;
const GIOI_HAN_PHUT = 10;

// [PHIÊN 8] "Dấu vân tay" của file ảnh (SHA-256): 2 file giống hệt nhau thì ra cùng 1 chuỗi
const bamAnh = (duongDan) => new Promise((xong, loi) => {
  const hash = crypto.createHash('sha256');
  fs.createReadStream(duongDan)
    .on('data', (manh) => hash.update(manh))
    .on('end', () => xong(hash.digest('hex')))
    .on('error', loi);
});
exports.bamAnh = bamAnh; // [PHIÊN 21] chống dùng lại ảnh báo cáo làm ảnh nghiệm thu
// Xóa ảnh vừa upload khi không lưu report (báo trùng, thiếu dữ liệu, lỗi)
const xoaAnhDaUpload = (files) => {
  (files || []).forEach(file => fs.unlink(file.path, () => {}));
};

// [PHIÊN 28] NHẬN ẢNH TRƯỚC: app tải ảnh lên ngay khi người dân vừa chọn ảnh, trả về mã ảnh.
// Lúc bấm Gửi chỉ còn gửi chữ kèm mã này nên không phải chờ tải ảnh
exports.nhanAnhTruoc = async (req, res) => {
  try {
    if (!req.file) return res.status(400).json({ message: 'Thiếu ảnh' });
    const image_id = anhCho.cat(req.user._id, req.file, await bamAnh(req.file.path));
    if (!image_id) {
      xoaAnhDaUpload([req.file]);
      return res.status(429).json({ message: 'Bạn tải ảnh quá nhiều lần. Vui lòng thử lại sau' });
    }
    res.status(201).json({ image_id });
  } catch (error) {
    if (req.file) xoaAnhDaUpload([req.file]);
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// TẠO PHẢN ÁNH MỚI
exports.createReport = async (req, res) => {
  try {
    // [PHIÊN 28] Ảnh đã tải lên trước. Hết hạn hoặc server vừa khởi động lại thì app tự gửi lại kèm ảnh
    let imageHash = null;
    if (!(req.files && req.files.length) && req.body.image_id) {
      const anh = anhCho.lay(req.body.image_id, req.user._id);
      if (!anh) return res.status(410).json({ code: 'IMAGE_EXPIRED', message: 'Ảnh tải trước đã hết hạn' });
      req.files = [anh.file];
      imageHash = anh.hash;
    }

    const { category_code, description, address_text } = req.body;
    // [PHIÊN 4] Câu trả lời cho câu hỏi theo loại (VD: 'giua_lan'). Rỗng thì coi như không trả lời
    const answer = req.body.answer || null;
    // Người gửi lấy từ token đăng nhập, KHÔNG lấy từ form (tránh giả mạo người khác)
    const user_id = req.user._id;
    const latitude = parseFloat(req.body.latitude);
    const longitude = parseFloat(req.body.longitude);

    if (!category_code || Number.isNaN(latitude) || Number.isNaN(longitude)) {
      xoaAnhDaUpload(req.files);
      return res.status(400).json({ message: 'Thiếu loại vấn đề hoặc tọa độ' });
    }
    // [PHIÊN 14D] Chỉ nhận 4 loại: ổ gà, sụt lún, cây đổ, nứt đường
    if (!laLoaiHopLe(category_code)) {
      xoaAnhDaUpload(req.files);
      return res.status(400).json({ message: 'Loại sự cố không hợp lệ. Vui lòng cập nhật ứng dụng' });
    }

    // [PHIÊN 4] Có gửi câu trả lời thì phải đúng mã của loại đó
    if (answer && (!coCauHoi(category_code) || !cauTraLoiHopLe(category_code, answer))) {
      xoaAnhDaUpload(req.files);
      return res.status(400).json({ message: 'Câu trả lời không hợp lệ với loại sự cố này' });
    }

    // [PHIÊN 28] Hai bước chống spam chạy cùng lúc để người gửi chờ ít hơn
    if (!imageHash && req.files && req.files[0]) imageHash = await bamAnh(req.files[0].path);
    const [soBaoGanDay, anhDaCo] = await Promise.all([
      Report.countDocuments({
        user_id,
        created_at: { $gte: new Date(Date.now() - GIOI_HAN_PHUT * 60 * 1000) }
      }),
      imageHash ? Report.exists({ image_hash: imageHash }) : null
    ]);
    // [PHIÊN 8] Chống spam 1: gửi quá nhiều trong thời gian ngắn
    if (soBaoGanDay >= GIOI_HAN_SO_BAO) {
      xoaAnhDaUpload(req.files);
      return res.status(429).json({
        message: `Bạn đã gửi ${GIOI_HAN_SO_BAO} báo cáo trong ${GIOI_HAN_PHUT} phút. Vui lòng thử lại sau`
      });
    }

    // [PHIÊN 8] Chống spam 2: ảnh giống hệt ảnh đã từng gửi
    if (anhDaCo) {
      xoaAnhDaUpload(req.files);
      return res.status(409).json({
        message: 'Ảnh này đã được gửi trước đó. Vui lòng chụp ảnh mới tại hiện trường'
      });
    }
    // [PHIÊN 3] Gộp vào sự cố cùng loại ở gần, hoặc tạo sự cố mới
    let ketQuaGop;
    try {
      ketQuaGop = await ganHoacTaoMoi({ category_code, longitude, latitude, user_id });
    } catch (loi) {
      if (loi.code === 'DA_BAO') {
        xoaAnhDaUpload(req.files);
        return res.status(409).json({ message: loi.message, incident_id: loi.incident_id });
      }
      throw loi;
    }
    const { incident, laMoi } = ketQuaGop;

    const imagePaths = req.files ? req.files.map(file => `/uploads/${file.filename}`) : [];

    // Tạo report với trạng thái pending_ai, gắn vào sự cố
    let report;
    try {
      report = await Report.create({
        user_id,
        category_code,
        description: description || '',
        location: {
          type: 'Point',
          coordinates: [longitude, latitude]
        },
        address_text: address_text || '',
        images: imagePaths,
        status: 'pending_ai',
        incident_id: incident._id,
        user_answer: answer,
        image_hash: imageHash // [PHIÊN 8]
      });
    } catch (loi) {
      // Lưu report thất bại thì trả lại lượt báo đã cộng ở trên
      await goNguoiBao(incident._id, user_id);
      throw loi;
    }

    // Trả về ngay cho người dùng (không bắt họ chờ AI)
    res.status(201).json({
      message: laMoi
        ? 'Gửi phản ánh thành công'
        : `Gửi phản ánh thành công. Đã có ${incident.report_count} người báo sự cố này`,
      report: {
        id: report._id,
        category_code: report.category_code,
        status: report.status,
        images: report.images
      },
      incident: {
        id: incident._id,
        report_count: incident.report_count,
        la_su_co_moi: laMoi
      }
    });

    // ===== Sau khi đã trả lời =====
    // [PHIÊN 23] Chép ảnh vào MongoDB. [PHIÊN 28] Ảnh đã nằm trên ổ đĩa nên người gửi không phải chờ
    await luuCacAnh(req.files, imagePaths);

    // [PHIÊN 14B] Phiên điền phản ánh lên 100% (lỗi ở đây không ảnh hưởng việc gửi)
    try {
      await danhDauDaGui({
        key: req.body.session_key,
        userId: user_id,
        reportId: report._id,
        categoryCode: category_code
      });
    } catch (loi) {
      console.error('Lỗi cập nhật phiên gửi phản ánh:', loi.message);
    }

    // ===== Chấm theo kết quả AI =====
    // [PHIÊN 22] AI đã chạy trên điện thoại, kết quả gửi kèm trong trường ai_result (chuỗi JSON).
    // Server chỉ kiểm tra / làm sạch (services/aiService.js). Thiếu hoặc sai dạng -> null -> chờ duyệt
    const aiResult = imagePaths.length > 0 ? docKetQuaTuMay(req.body.ai_result) : null;

    const capNhat = {};
    if (imagePaths.length > 0) {
      const { score, reason } = tinhDiemTinCay(aiResult, category_code);
      capNhat.ai_predicted_category = aiResult ? (aiResult.detections[0]?.label || null) : null;
      capNhat.ai_confidence_score = score;
      capNhat.ai_reason = reason;
      // [PHIÊN 14C] Lưu khung vật thể để người gửi xem AI nhận ra gì trong ảnh
      if (aiResult) {
        capNhat.ai_detections = khungAI(aiResult);
        capNhat.ai_image_size = aiResult.image_size || null;
      }
    }

    // [PHIÊN 14B] Mức độ nguy hiểm bằng KNN (câu trả lời + số vật thể + diện tích AI đo được)
    const danhGia = await danhGiaMucDo(category_code, answer, aiResult);
    capNhat.ai_severity = danhGia.severity;
    capNhat.ai_severity_reason = danhGia.reason;
    capNhat.ai_severity_confidence = danhGia.confidence;
    capNhat.ai_features = danhGia.features;

    // [PHIÊN 14B] AI có được tự duyệt không
    // [PHIÊN 27] Phải chắc cả 2 việc: nhận đúng loại (YOLO) VÀ đánh giá mức độ (KNN tin cậy từ 60%).
    // KNN phân vân giữa các mức (ca nằm giữa các vùng mẫu) thì để kiểm duyệt viên chốt mức
    let quyetDinh = xetTuDuyet(category_code, aiResult);
    if (quyetDinh.auto && danhGia.confidence != null && danhGia.confidence < NGUONG_TIN_CAY_MUC_DO) {
      quyetDinh = { auto: false, reason: 'severity_uncertain' };
    }
    capNhat.auto_decision = quyetDinh.reason;

    await Report.updateOne({ _id: report._id }, capNhat);

    // [PHIÊN 4] Cập nhật mức AI gợi ý của cả sự cố
    await tinhLaiMucAI(incident._id);

    // Chỉ đổi trạng thái nếu admin CHƯA duyệt/từ chối trong lúc AI đang chấm
    if (quyetDinh.auto) {
      const daDuyet = await Report.findOneAndUpdate(
        { _id: report._id, status: 'pending_ai' },
        { status: 'confirmed', auto_approved: true, reviewed_at: new Date() }
      );
      if (daDuyet) await tuDuyetSuCo(incident._id, user_id);
    } else {
      await Report.updateOne({ _id: report._id, status: 'pending_ai' }, { status: 'pending_review' });
    }

    console.log(`✅ AI (trên điện thoại${aiResult?.device?.ms ? `, ${aiResult.device.ms} ms` : ''}) ` +
      `đã chấm report ${report._id}: tin cậy ${capNhat.ai_confidence_score ?? '-'}, ` +
      `mức ${danhGia.severity}, ${quyetDinh.auto ? 'AI TỰ DUYỆT' : `chờ admin (${quyetDinh.reason})`}`);
  } catch (error) {
    console.error('Lỗi createReport:', error.message);
    if (!res.headersSent) {
      xoaAnhDaUpload(req.files);
      res.status(500).json({ message: 'Lỗi server', error: error.message });
    }
  }
};

// [PHIÊN 22] AI xem trước ảnh nay chạy ngay trên điện thoại (mobile/lib/services/ai_tren_may.dart),
// không còn gửi ảnh lên server để xem trước (đã bỏ POST /api/reports/ai-preview)

// [PHIÊN 3] LẤY SỰ CỐ ĐÃ DUYỆT CHO BẢN ĐỒ (1 sự cố = 1 pin)
const layBanDo = async () => {
        // [PHIÊN 5] Hiện sự cố đã duyệt + sự cố vừa xử lý xong trong 3 ngày gần đây
    const BA_NGAY = 24 * 60 * 60 * 1000 // [PHIÊN 13E] sự cố đã xử lý hiện thêm 24 giờ rồi ẩn (trước là 3 ngày)
    const incidents = await Incident.find({
      category_code: { $in: LOAI }, // [PHIÊN 16] loại đã bỏ (Ngập nước...) không lên bản đồ
      $or: [
        // [PHIÊN 21] Đang xử lý / chờ nghiệm thu vẫn hiện để người dân biết nguy hiểm còn đó
        { status: { $in: ['approved', 'in_progress', 'pending_verification'] } },
        { status: 'resolved', resolved_at: { $gte: new Date(Date.now() - BA_NGAY) } }
      ]
    }).lean();
    const ids = incidents.map(i => i._id);

    // Lấy report đã xác nhận MỚI NHẤT của mỗi sự cố, để hiện ảnh và mô tả trên pin
    const reports = await Report.find({ incident_id: { $in: ids }, status: 'confirmed' })
      .sort({ created_at: -1 })
      .lean();

    const reportMoiNhat = {};
    const soLuotDaDuyet = {}; // đếm số report đã được admin duyệt của mỗi sự cố
    for (const r of reports) {
      const key = String(r.incident_id);
      if (!reportMoiNhat[key]) reportMoiNhat[key] = r;
      soLuotDaDuyet[key] = (soLuotDaDuyet[key] || 0) + 1;
    }

    // Giữ đúng tên trường cũ để màn bản đồ trong app không phải sửa
    const result = incidents.map(i => {
      const r = reportMoiNhat[String(i._id)];
      return {
        id: i._id,
        category_code: i.category_code,
        latitude: i.location.coordinates[1],
        longitude: i.location.coordinates[0],
        report_count: soLuotDaDuyet[String(i._id)] || 0,
        status: i.status,
        severity: i.severity, // [PHIÊN 5] mức admin chốt, Phiên 6 dùng để tô màu pin
        ai_severity: i.ai_severity, // [PHIÊN 6] dùng khi sự cố cũ chưa có mức chốt
        address_text: r?.address_text || '',
        still_count: i.still_count || 0, // [PHIÊN 8]
        gone_count: i.gone_count || 0,
        priority_score: null,
        image_url: r?.images?.[0] || null,
        description: r?.description || ''
      };
    });

    return result;
};

exports.getMapReports = async (req, res) => {
  try {
    res.json(await dungChung('ban-do', layBanDo)); // nhiều người cùng xem thì chỉ tính 1 lần
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LẤY DANH SÁCH PHẢN ÁNH CHỜ DUYỆT (cho admin)
exports.getPendingReports = async (req, res) => {
  try {
    const reports = await Report.find({
      status: { $in: ['pending_ai', 'pending_review'] },
      category_code: { $in: LOAI } // [PHIÊN 16]
    }).sort({ created_at: -1 });

    res.json(reports);
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// XÁC NHẬN PHẢN ÁNH
exports.confirmReport = async (req, res) => {
  try {
    const { final_priority } = req.body;

    const report = await Report.findByIdAndUpdate(
      req.params.id,
      {
        status: 'confirmed',
        reviewed_at: new Date(), // [PHIÊN 14C]
        final_priority: final_priority || 1
      },
      { new: true }
    );

    if (!report) {
      return res.status(404).json({ message: 'Không tìm thấy phản ánh' });
    }

    // [PHIÊN 3] Report đầu tiên được duyệt thì sự cố được duyệt, hiện lên bản đồ
    if (report.incident_id) {
      const luc = new Date();
      await Incident.updateOne(
        { _id: report.incident_id, status: 'pending_review' },
        { status: 'approved', approved_at: luc, $push: { history: { action: 'approved', by: req.user._id, at: luc } } }
      );
    }

    res.json({ message: 'Đã xác nhận phản ánh', report });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 5] LOẠI 1 BÁO CÁO trong sự cố (bắt buộc lý do). Body: { "reason": "..." }
// [PHIÊN 21] Body: { "reason_code": "false_location", "note": "..." } (lý do chuẩn, config/violations.js)
exports.rejectReport = async (req, res) => {
  try {
    const lyDo = require('./incidentController').docLyDo(req.body);
    if (lyDo.loi) return res.status(400).json({ message: lyDo.loi });

    // [PHIÊN 14B] Chỉ từ chối báo cáo chưa bị từ chối (tránh tính vi phạm 2 lần)
    const report = await Report.findOneAndUpdate(
      { _id: req.params.id, status: { $ne: 'rejected' } },
      {
        status: 'rejected', reject_reason: lyDo.cau, reject_code: lyDo.code,
        reviewed_by: req.user._id, reviewed_at: new Date()
      },
      { returnDocument: 'after' }
    );

    if (!report) {
      const coTonTai = await Report.exists({ _id: req.params.id });
      return res.status(coTonTai ? 400 : 404).json({
        message: coTonTai ? 'Báo cáo này đã bị từ chối trước đó' : 'Không tìm thấy phản ánh'
      });
    }

    // Report bị từ chối thì không tính lượt báo của người đó nữa
    if (report.incident_id) {
      await goNguoiBao(report.incident_id, report.user_id);
      await tinhLaiMucAI(report.incident_id); // bỏ report này ra khi tính mức
    }

    // [PHIÊN 21] Vi phạm theo luật mới: chỉ lỗi cố ý mới tính (báo cáo AI đã tự duyệt không tính)
    const maVP = lyDo.code ? maViPham(lyDo.code, report) : null;
    if (maVP) await Report.updateOne({ _id: report._id }, { violation_counted: true });
    const viPham = await ghiViPham([{
      user_id: report.user_id,
      report_id: report._id,
      incident_id: report.incident_id,
      category_code: report.category_code,
      note: lyDo.note,
      reason_code: maVP
    }], req.user._id);
    const v = viPham.get(String(report.user_id));

    // [PHIÊN 7] Báo cho người gửi kèm lý do (+ số lần vi phạm)
    await baoBiTuChoi([report.user_id], report.category_code, lyDo.cau, report.incident_id, viPham);
    res.json({
      message: 'Đã loại báo cáo' +
        (report.auto_approved ? ' (AI đã tự duyệt báo cáo này nên không tính vi phạm)'
          : v?.just_locked ? `. Người gửi đủ ${SO_LAN_KHOA} vi phạm nên bị khóa quyền gửi báo cáo`
            : v?.counted ? ` (người gửi: ${v.strikes}/${SO_LAN_KHOA} vi phạm)`
              : tomTatViPham(viPham)),
      report
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 21] LÝ DO TỪ CHỐI CHUẨN + luật tính vi phạm (cho màn từ chối của Kiểm duyệt viên)
exports.getRejectReasons = (req, res) => {
  const { danhSachLyDo, SO_LAN_KHOA: GIOI_HAN } = require('../config/violations');
  res.json({ reasons: danhSachLyDo(), strike_limit: GIOI_HAN });
};

// [PHIÊN 6] BÁO CÁO CỦA TÔI: các report mình đã gửi + trạng thái sự cố chứa nó
// [PHIÊN 14C] Thêm đủ thông tin cho màn chi tiết trong Lịch sử: khung vật thể AI thấy, mức độ KNN,
// AI tự duyệt hay quản trị viên duyệt, mốc thời gian duyệt / xử lý, phiếu "Vẫn còn / Đã hết"
const msCua = (d) => (d ? new Date(d).getTime() : null);

exports.getMyReports = async (req, res) => {
  try {
    const uid = String(req.user._id);
    const reports = await Report.find({ user_id: req.user._id, category_code: { $in: LOAI } }) // [PHIÊN 16]
      .sort({ created_at: -1 })
      .limit(100)
      .populate('incident_id', 'status severity ai_severity category_code report_count reviewed_at ' +
        'resolved_at resolved_by auto_approved auto_approved_at still_count gone_count votes ' +
        'assigned_at completion resolved_via')
      .lean();

    res.json(reports.map(r => {
      const sc = r.incident_id || null;
      // Báo cáo cũ (trước khi lưu lúc duyệt riêng): lấy lúc duyệt của sự cố nếu hợp lý
      let reviewedAt = r.reviewed_at || null;
      if (!reviewedAt && ['confirmed', 'rejected', 'resolved'].includes(r.status) && sc?.reviewed_at &&
        msCua(sc.reviewed_at) >= msCua(r.created_at)) {
        reviewedAt = sc.reviewed_at;
      }
      const phieuCuaToi = (sc?.votes || []).find(v => String(v.user_id) === uid);
      return {
        id: r._id,
        category_code: r.category_code,
        status: r.status,
        reject_reason: r.reject_reason,
        reject_code: r.reject_code || null, // [PHIÊN 21]
        violation_counted: r.violation_counted === true,
        image_url: r.images?.[0] || null,
        images: r.images || [],
        address_text: r.address_text,
        description: r.description,
        created_at: r.created_at,
        latitude: r.location?.coordinates?.[1] ?? null,
        longitude: r.location?.coordinates?.[0] ?? null,
        user_answer: r.user_answer || null,
        reviewed_at: reviewedAt,
        auto_approved: r.auto_approved === true,
        auto_decision: r.auto_decision || null,
        ai: {
          predicted_category: r.ai_predicted_category || null,
          score: r.ai_confidence_score ?? null,
          reason: r.ai_reason || null,
          detections: r.ai_detections || null,
          image_size: r.ai_image_size || null,
          features: r.ai_features || null,
          severity: r.ai_severity || null,
          severity_confidence: r.ai_severity_confidence ?? null,
          severity_reason: r.ai_severity_reason || null
        },
        // Thông tin của sự cố chứa report này (null nếu report cũ chưa gắn sự cố)
        incident_id: sc?._id || null,
        incident_status: sc?.status || null,
        severity: sc?.severity || null,
        report_count: sc?.report_count || null,
        incident: sc ? {
          category_code: sc.category_code,
          ai_severity: sc.ai_severity || null,
          reviewed_at: sc.reviewed_at || null,
          resolved_at: sc.resolved_at || null,
          resolved_by_people: sc.status === 'resolved' && !sc.resolved_by, // người dân bấm "Đã hết" đủ ngưỡng
          auto_approved: sc.auto_approved === true,
          auto_approved_at: sc.auto_approved_at || null,
          still_count: sc.still_count || 0,
          gone_count: sc.gone_count || 0,
          my_vote: phieuCuaToi ? phieuCuaToi.value : null,
          // [PHIÊN 21] tiến độ xử lý (người dân chỉ thấy mốc thời gian, không thấy tên nhân viên)
          assigned_at: sc.assigned_at || null,
          completion_submitted_at: sc.completion?.submitted_at || null,
          completion_image_url: sc.status === 'resolved' && sc.resolved_via === 'verification'
            ? (sc.completion?.images?.[0] || null) : null,
          resolved_via: sc.resolved_via || null
        } : null
      };
    }));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
