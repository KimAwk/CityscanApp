const ReportSession = require('../models/ReportSession');

// [PHIÊN 14B] THEO DÕI TIẾN ĐỘ GỬI PHẢN ÁNH
const BUOC_APP_GUI = ['photo', 'ai', 'category', 'location']; // 'submitted' chỉ server đánh dấu
const LOAI_HOP_LE = ['pothole', 'flood', 'landslide', 'fallen_tree', 'other'];
const KQ_AI = ['detected', 'no_detection', 'error'];
const MA_HOP_LE = /^[A-Za-z0-9_-]{8,64}$/;

// Tìm phiên của đúng người dùng, chưa có thì tạo mới.
// 2 request cùng lúc có thể cùng tạo -> trùng key -> đọc lại phiên vừa được tạo
const layHoacTao = async (key, userId) => {
  let phien = await ReportSession.findOne({ key });
  if (phien) return phien;
  try {
    return await ReportSession.create({ key, user_id: userId });
  } catch (loi) {
    if (loi.code === 11000) return ReportSession.findOne({ key });
    throw loi;
  }
};

// CẬP NHẬT PHIÊN: PUT /api/report-sessions/:key
// Body: { steps: ['photo','ai',...], ai_status, ai_label, ai_confidence, category_code }
// Chỉ THÊM bước đã xong, không xóa: % hoàn thành là mức cao nhất người dùng đạt được
exports.capNhatPhien = async (req, res) => {
  try {
    const key = String(req.params.key || '');
    if (!MA_HOP_LE.test(key)) {
      return res.status(400).json({ message: 'Mã phiên không hợp lệ' });
    }

    const phien = await layHoacTao(key, req.user._id);
    if (String(phien.user_id) !== String(req.user._id)) {
      return res.status(403).json({ message: 'Phiên không thuộc tài khoản này' });
    }
    if (phien.steps.submitted) {
      return res.json({ progress: phien.progress }); // đã gửi xong thì không đổi nữa
    }

    const luc = new Date();
    const buoc = Array.isArray(req.body?.steps) ? req.body.steps : [];
    buoc.filter(b => BUOC_APP_GUI.includes(b)).forEach(b => {
      if (!phien.steps[b]) phien.steps[b] = luc;
    });

    const { ai_status, ai_label, ai_confidence, category_code } = req.body || {};
    if (KQ_AI.includes(ai_status)) {
      phien.ai_status = ai_status;
      phien.ai_label = ai_status === 'detected' && LOAI_HOP_LE.includes(ai_label) ? ai_label : null;
      const tin = Number(ai_confidence);
      phien.ai_confidence = ai_status === 'detected' && tin >= 0 && tin <= 1 ? tin : null;
    }
    if (LOAI_HOP_LE.includes(category_code)) phien.category_code = category_code;

    phien.progress = Math.max(phien.progress || 0, phien.tinhTienDo());
    phien.last_active_at = luc;
    await phien.save();

    res.json({ progress: phien.progress });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Gọi từ reportController khi gửi phản ánh thành công: phiên lên 100%
// Gửi được báo cáo nghĩa là đã có ảnh, loại, vị trí -> đánh dấu luôn các bước còn thiếu
exports.danhDauDaGui = async ({ key, userId, reportId, categoryCode }) => {
  if (!key || !MA_HOP_LE.test(String(key))) return;
  const phien = await layHoacTao(String(key), userId);
  if (String(phien.user_id) !== String(userId) || phien.steps.submitted) return;

  const luc = new Date();
  ['photo', 'category', 'location', 'submitted'].forEach(b => {
    if (!phien.steps[b]) phien.steps[b] = luc;
  });
  phien.category_code = categoryCode;
  phien.report_id = reportId;
  phien.kept_ai_suggestion = phien.ai_label ? phien.ai_label === categoryCode : null;
  phien.progress = 100;
  phien.last_active_at = luc;
  await phien.save();
};
