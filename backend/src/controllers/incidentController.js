const mongoose = require('mongoose');
const Incident = require('../models/Incident');
const Report = require('../models/Report');
const User = require('../models/User'); // [PHIÊN 13] đếm người dùng cho trang tổng quan
const {
  baoDaDuyet,
  baoBiTuChoi,
  baoDaXuLy,
  canhBaoSuCoGanDay
} = require('../services/notificationService');
const { ghiViPham, tomTatViPham } = require('../services/strikeService'); // [PHIÊN 14B]
const { lamMoiTapMau } = require('../services/severityService'); // [PHIÊN 14B]

// 4 mức độ, và thứ tự để sắp xếp (nặng nhất = số lớn nhất)
const MUC = ['low', 'medium', 'high', 'danger'];
const DIEM_MUC = { low: 1, medium: 2, high: 3, danger: 4 };
const { LOAI: LOAI_HOP_LE, LOAI_AI } = require('../config/categories'); // [PHIÊN 14D] 4 loại
const REPORT_CHO_DUYET = ['pending_ai', 'pending_review'];

// Mức dùng để sắp xếp: admin đã chốt thì lấy mức chốt, chưa thì lấy mức AI gợi ý
const mucDeSap = (suCo) => DIEM_MUC[suCo.severity || suCo.ai_severity] || 0;

// Quy tắc ưu tiên: mức nặng trước -> nhiều người báo trước -> sự cố cũ hơn trước
const sapXepUuTien = (a, b) =>
  mucDeSap(b) - mucDeSap(a) ||
  b.report_count - a.report_count ||
  new Date(a.created_at) - new Date(b.created_at);

// DANH SÁCH SỰ CỐ CHO ADMIN
// ?tab=pending (mặc định): sự cố chờ duyệt + sự cố đã duyệt nhưng có báo cáo mới chưa duyệt
// ?tab=approved: sự cố đã duyệt, đang chờ xử lý
exports.getAdminIncidents = async (req, res) => {
  try {
    const tab = req.query.tab === 'approved' ? 'approved' : 'pending';

    // Đếm số report chưa duyệt của từng sự cố
    const demChoDuyet = await Report.aggregate([
      { $match: { status: { $in: REPORT_CHO_DUYET }, incident_id: { $ne: null } } },
      { $group: { _id: '$incident_id', so: { $sum: 1 } } }
    ]);
    const soChoDuyet = {};
    demChoDuyet.forEach(d => { soChoDuyet[String(d._id)] = d.so; });

    const dieuKien = tab === 'approved'
      ? { status: 'approved' }
      : {
          $or: [
            { status: 'pending_review' },
            { status: 'approved', _id: { $in: demChoDuyet.map(d => d._id) } }
          ]
        };

    // [PHIÊN 16] Chỉ các loại đang dùng (dữ liệu loại đã bỏ như Ngập nước không hiện nữa)
    const incidents = await Incident.find({ ...dieuKien, category_code: { $in: LOAI_HOP_LE } }).lean();
    incidents.sort(sapXepUuTien);

    // Lấy report mới nhất (chưa bị từ chối) của mỗi sự cố để có ảnh đại diện + địa chỉ
    const reports = await Report.find({
      incident_id: { $in: incidents.map(i => i._id) },
      status: { $ne: 'rejected' }
    })
      .sort({ created_at: -1 })
      .select('incident_id images address_text')
      .lean();
    const reportMoiNhat = {};
    reports.forEach(r => {
      const key = String(r.incident_id);
      if (!reportMoiNhat[key]) reportMoiNhat[key] = r;
    });

    res.json(incidents.map(i => {
      const r = reportMoiNhat[String(i._id)];
      return {
        id: i._id,
        category_code: i.category_code,
        status: i.status,
        severity: i.severity,
        ai_severity: i.ai_severity,
        report_count: i.report_count,
        pending_count: soChoDuyet[String(i._id)] || 0,
        image_url: r?.images?.[0] || null,
        address_text: r?.address_text || '',
        latitude: i.location.coordinates[1],
        longitude: i.location.coordinates[0],
        created_at: i.created_at,
        reviewed_at: i.reviewed_at, // [PHIÊN 13B] tính "đã chờ xử lý bao lâu"
        auto_approved: i.auto_approved === true // [PHIÊN 14B] AI tự duyệt
      };
    }));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// CHI TIẾT 1 SỰ CỐ: thông tin sự cố + tất cả report bên trong
// [PHIÊN 13C] Thêm địa chỉ, phiếu "Vẫn còn/Đã hết", ai duyệt + lúc nào, lúc xử lý (để vẽ dòng thời gian)
exports.getIncidentDetail = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã sự cố không hợp lệ' });
    }
    const suCo = await Incident.findById(req.params.id)
      .populate('reviewed_by', 'username full_name')
      .populate('resolved_by', 'username full_name') // [PHIÊN 13E]
      .lean();
    if (!suCo) return res.status(404).json({ message: 'Không tìm thấy sự cố' });

    const reports = await Report.find({ incident_id: suCo._id })
      .sort({ created_at: 1 })
      .populate('user_id', 'username full_name')
      .lean();

    const tenNguoi = (u) => (u ? (u.full_name || u.username) : null);
    const coDiaChi = reports.find(r => r.address_text);

    res.json({
      incident: {
        id: suCo._id,
        category_code: suCo.category_code,
        status: suCo.status,
        severity: suCo.severity,
        ai_severity: suCo.ai_severity,
        report_count: suCo.report_count,
        reject_reason: suCo.reject_reason,
        latitude: suCo.location.coordinates[1],
        longitude: suCo.location.coordinates[0],
        address_text: coDiaChi ? coDiaChi.address_text : '',
        still_count: suCo.still_count || 0,
        gone_count: suCo.gone_count || 0,
        created_at: suCo.created_at,
        reviewed_at: suCo.reviewed_at,
        reviewed_by_name: tenNguoi(suCo.reviewed_by),
        resolved_at: suCo.resolved_at,
        resolved_by_name: tenNguoi(suCo.resolved_by), // [PHIÊN 13E] null = người dân tự đóng
        auto_approved: suCo.auto_approved === true, // [PHIÊN 14B]
        auto_approved_at: suCo.auto_approved_at || null,
        last_confirmed_at: suCo.last_confirmed_at
      },
      reports: reports.map(r => ({
        id: r._id,
        status: r.status,
        user: tenNguoi(r.user_id) || '(tài khoản đã xóa)',
        category_code: r.category_code, // loại người gửi khai báo
        description: r.description,
        address_text: r.address_text,
        images: r.images,
        user_answer: r.user_answer,
        ai_predicted_category: r.ai_predicted_category,
        ai_confidence_score: r.ai_confidence_score,
        ai_reason: r.ai_reason,
        ai_severity: r.ai_severity,
        ai_severity_reason: r.ai_severity_reason,
        ai_severity_confidence: r.ai_severity_confidence, // [PHIÊN 14B]
        auto_approved: r.auto_approved === true,
        auto_decision: r.auto_decision,
        reject_reason: r.reject_reason,
        created_at: r.created_at
      }))
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Tìm sự cố theo id trong URL, trả lỗi luôn nếu không có
const laySuCo = async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    res.status(400).json({ message: 'Mã sự cố không hợp lệ' });
    return null;
  }
  const suCo = await Incident.findById(req.params.id);
  if (!suCo) res.status(404).json({ message: 'Không tìm thấy sự cố' });
  return suCo;
};

// DUYỆT SỰ CỐ: chốt mức độ (bắt buộc) và loại (nếu admin sửa)
// Body: { "severity": "high", "category_code": "pothole" }
exports.approveIncident = async (req, res) => {
  try {
    const { severity, category_code } = req.body || {};
    if (!MUC.includes(severity)) {
      return res.status(400).json({ message: 'Vui lòng chọn mức độ' });
    }
    if (category_code && !LOAI_HOP_LE.includes(category_code)) {
      return res.status(400).json({ message: 'Loại sự cố không hợp lệ' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (!['pending_review', 'approved'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng, không duyệt được nữa' });
    }

    const mucCu = suCo.severity; // [PHIÊN 7] nhớ mức cũ để biết có vừa thành Nguy hiểm không
    if (category_code) suCo.category_code = category_code;
    suCo.severity = severity;
    suCo.status = 'approved';
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    suCo.auto_approved = false; // [PHIÊN 14B] quản trị viên đã xác nhận (kể cả sự cố AI duyệt trước đó)
    await suCo.save();
    lamMoiTapMau(); // [PHIÊN 14B] mức vừa chốt thành mẫu học cho KNN

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp được duyệt, để báo cho họ
    const reportSapDuyet = await Report.find({
      incident_id: suCo._id,
      status: { $in: REPORT_CHO_DUYET }
    }).select('user_id').lean();

    // Duyệt sự cố = duyệt luôn các báo cáo đang chờ bên trong
    const kq = await Report.updateMany(
      { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
      { status: 'confirmed', reviewed_by: req.user._id, reviewed_at: new Date() }
    );

    // [PHIÊN 7] Thông báo cho người gửi + cảnh báo người ở gần nếu vừa thành mức Nguy hiểm
    await baoDaDuyet(reportSapDuyet.map(r => r.user_id), suCo);
    // [PHIÊN 9] Hàm tự quyết định báo gần nhà (Cao/Nguy hiểm) và/hoặc đang đi (Nguy hiểm)
    await canhBaoSuCoGanDay(suCo, mucCu);

    res.json({ message: `Đã duyệt sự cố và ${kq.modifiedCount} báo cáo`, incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// TỪ CHỐI CẢ SỰ CỐ (bắt buộc lý do). Body: { "reason": "Ảnh không đúng sự cố" }
exports.rejectIncident = async (req, res) => {
  try {
    const reason = (req.body?.reason || '').trim();
    if (reason.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do từ chối (ít nhất 5 ký tự)' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (!['pending_review', 'approved'].includes(suCo.status)) {
      return res.status(400).json({ message: 'Sự cố này đã đóng' });
    }

    suCo.status = 'rejected';
    suCo.reject_reason = reason;
    suCo.reviewed_by = req.user._id;
    suCo.reviewed_at = new Date();
    await suCo.save();

    // [PHIÊN 7] Ghi lại ai có báo cáo sắp bị từ chối, để báo cho họ
    const reportSapTuChoi = await Report.find({
      incident_id: suCo._id,
      status: { $ne: 'rejected' }
    }).select('user_id auto_approved').lean();

    // Từ chối sự cố = từ chối luôn mọi báo cáo bên trong, cùng lý do
    await Report.updateMany(
      { incident_id: suCo._id, status: { $ne: 'rejected' } },
      { status: 'rejected', reject_reason: reason, reviewed_by: req.user._id, reviewed_at: new Date() }
    );

    // [PHIÊN 14B] Mỗi người có báo cáo bị từ chối: +1 lần vi phạm, đủ 3 lần thì tự khóa
    // Báo cáo AI đã tự duyệt thì không tính vi phạm (người dân làm đúng theo AI)
    const nguoiBiTuChoi = reportSapTuChoi.map(r => r.user_id);
    const viPham = await ghiViPham(reportSapTuChoi.filter(r => !r.auto_approved).map(r => r.user_id));

    // [PHIÊN 7] Báo cho người gửi kèm lý do (+ số lần vi phạm)
    await baoBiTuChoi(nguoiBiTuChoi, suCo.category_code, reason, suCo._id, viPham);
    res.json({ message: 'Đã từ chối sự cố' + tomTatViPham(viPham), incident: suCo });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 13E] ĐÓNG SỰ CỐ "ĐÃ XỬ LÝ" và ĐỒNG BỘ mọi báo cáo bên trong.
// Dùng chung cho 2 cách đóng: admin bấm "Đã xử lý", và người dân bấm "Đã hết" đủ ngưỡng.
// 5 người cùng báo 1 chỗ = 1 sự cố -> chỉ cần đóng 1 lần là cả 5 báo cáo cùng thành "Đã xử lý"
const dongSuCoDaXuLy = async (suCo, nguoiDong) => {
  suCo.status = 'resolved';
  suCo.resolved_at = new Date();
  suCo.resolved_by = nguoiDong || null;
  await suCo.save();

  // Báo cáo còn đang chờ duyệt: sự cố đã có thật và đã xử lý xong -> coi như được duyệt luôn.
  // App hiện "Đã xử lý" cho mọi báo cáo đã duyệt của sự cố đã đóng
  const kq = await Report.updateMany(
    { incident_id: suCo._id, status: { $in: REPORT_CHO_DUYET } },
    { status: 'confirmed', reviewed_by: nguoiDong || null, reviewed_at: new Date() }
  );

  await baoDaXuLy(suCo); // báo cho TẤT CẢ người đã báo sự cố này
  return kq.modifiedCount;
};

// ĐÁNH DẤU ĐÃ XỬ LÝ (chỉ sự cố đã duyệt)
exports.resolveIncident = async (req, res) => {
  try {
    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (suCo.status !== 'approved') {
      return res.status(400).json({ message: 'Chỉ sự cố đã duyệt mới đánh dấu đã xử lý được' });
    }

    const soDongBo = await dongSuCoDaXuLy(suCo, req.user._id);

    res.json({
      message: 'Đã đánh dấu sự cố đã xử lý' +
        (soDongBo ? ` (đồng bộ thêm ${soDongBo} báo cáo đang chờ)` : ''),
      incident: suCo
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 8] NGƯỜI DÂN XÁC NHẬN "VẪN CÒN" / "ĐÃ HẾT". Body: { "value": "still" | "gone" }
const NGUONG_DA_HET = 3; // từ 3 người báo "Đã hết" (và nhiều hơn "Vẫn còn") thì tự đóng sự cố

exports.voteIncident = async (req, res) => {
  try {
    const value = req.body?.value;
    if (!['still', 'gone'].includes(value)) {
      return res.status(400).json({ message: 'Lựa chọn không hợp lệ' });
    }

    const suCo = await laySuCo(req, res);
    if (!suCo) return;
    if (suCo.status !== 'approved') {
      return res.status(400).json({ message: 'Chỉ xác nhận được sự cố đang hiện trên bản đồ' });
    }

    // Mỗi người 1 phiếu: đã bấm rồi thì đổi phiếu cũ, chưa thì thêm mới
    const uid = String(req.user._id);
    const phieuCu = suCo.votes.find(v => String(v.user_id) === uid);
    if (phieuCu) {
      phieuCu.value = value;
      phieuCu.at = new Date();
    } else {
      suCo.votes.push({ user_id: req.user._id, value, at: new Date() });
    }
    suCo.still_count = suCo.votes.filter(v => v.value === 'still').length;
    suCo.gone_count = suCo.votes.filter(v => v.value === 'gone').length;
    if (value === 'still') suCo.last_confirmed_at = new Date();

    // Đủ nhiều người báo đã hết thì tự đóng.
    // Riêng mức Nguy hiểm phải để admin đóng, tránh vài tài khoản giả làm ẩn sự cố nguy hiểm
    const tuDong = suCo.gone_count >= NGUONG_DA_HET &&
      suCo.gone_count > suCo.still_count &&
      suCo.severity !== 'danger';
    if (tuDong) {
      // [PHIÊN 13E] Tự đóng + đồng bộ mọi báo cáo + báo cho tất cả người đã báo
      await dongSuCoDaXuLy(suCo, null);
    } else {
      await suCo.save();
    }

    res.json({
      message: tuDong
        ? 'Cảm ơn bạn! Nhiều người xác nhận đã hết nên sự cố đã được đóng'
        : 'Cảm ơn bạn đã xác nhận',
      still_count: suCo.still_count,
      gone_count: suCo.gone_count,
      status: suCo.status
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 13] SỐ LIỆU TỔNG QUAN cho màn hình admin
// [PHIÊN 13A+] Thêm: phân bố mức độ, tỉ lệ báo cáo bị từ chối, thời điểm lấy số liệu
exports.getAdminStats = async (req, res) => {
  try {
    const SO_NGAY = 7;
    const MOT_NGAY = 24 * 60 * 60 * 1000;
    const dauHomNay = new Date();
    dauHomNay.setHours(0, 0, 0, 0);
    const tuNgay = new Date(dauHomNay.getTime() - (SO_NGAY - 1) * MOT_NGAY);

    const [suCo, baoCaoCoAI, baoCao7Ngay, soNguoiDung, tongBaoCao, soDuyet, soTuChoi] =
      await Promise.all([
        Incident.find({ category_code: { $in: LOAI_HOP_LE } }) // [PHIÊN 16]
          .select('status category_code severity ai_severity created_at reviewed_at auto_approved').lean(),
        // [PHIÊN 14B] Bỏ báo cáo AI tự duyệt: chỉ so với quyết định của quản trị viên
        Report.find({ status: 'confirmed', auto_approved: { $ne: true }, ai_confidence_score: { $ne: null } })
          .select('incident_id ai_predicted_category').lean(),
        Report.find({ created_at: { $gte: tuNgay } }).select('created_at').lean(),
        User.countDocuments(),
        Report.countDocuments(),
        Report.countDocuments({ status: 'confirmed' }),
        Report.countDocuments({ status: 'rejected' })
      ]);

    // 1. Đếm sự cố theo trạng thái
    const dem = { pending_review: 0, approved: 0, resolved: 0, rejected: 0, expired: 0 };
    suCo.forEach(s => { dem[s.status] = (dem[s.status] || 0) + 1; });
    const dangMo = suCo.filter(s => ['pending_review', 'approved'].includes(s.status));

    // 2. Sự cố đang mở theo loại
    const theoLoai = Object.fromEntries(LOAI_HOP_LE.map(l => [l, 0]));
    dangMo.forEach(s => { if (theoLoai[s.category_code] !== undefined) theoLoai[s.category_code]++; });

    // 3. [13A+] Sự cố đang mở theo mức độ: mức admin chốt, chưa chốt thì lấy mức AI gợi ý
    const theoMuc = { danger: 0, high: 0, medium: 0, low: 0, none: 0 };
    dangMo.forEach(s => { theoMuc[s.severity || s.ai_severity || 'none']++; });

    // 4. Số báo cáo mỗi ngày trong 7 ngày gần nhất
    const theoNgay = Array.from({ length: SO_NGAY }, (_, i) => {
      const d = new Date(tuNgay.getTime() + i * MOT_NGAY);
      return { label: `${d.getDate()}/${d.getMonth() + 1}`, count: 0 };
    });
    baoCao7Ngay.forEach(r => {
      const i = Math.floor((new Date(r.created_at) - tuNgay) / MOT_NGAY);
      if (i >= 0 && i < SO_NGAY) theoNgay[i].count++;
    });

    // 5. AI nhận đúng loại: so loại AI đoán với loại admin chốt (chỉ các loại AI đã học, bỏ nứt đường)
    const loaiTheoSuCo = new Map(suCo.map(s => [String(s._id), s.category_code]));
    let soXet = 0;
    let soDung = 0;
    baoCaoCoAI.forEach(r => {
      const that = loaiTheoSuCo.get(String(r.incident_id));
      if (!that || !LOAI_AI.includes(that)) return;
      soXet++;
      if (r.ai_predicted_category === that) soDung++;
    });

    // 6. Mức AI gợi ý có khớp mức admin chốt không
    const daChotMuc = suCo.filter(s => s.severity && s.ai_severity && !s.auto_approved);
    const soKhop = daChotMuc.filter(s => s.severity === s.ai_severity).length;

    // 7. Thời gian duyệt: lấy TRUNG VỊ (không bị 1-2 sự cố để lâu kéo lệch như trung bình)
    const thoiGian = suCo
      .filter(s => s.reviewed_at && s.created_at)
      .map(s => (new Date(s.reviewed_at) - new Date(s.created_at)) / 3600000)
      .sort((a, b) => a - b);
    const giua = Math.floor(thoiGian.length / 2);
    const trungVi = thoiGian.length === 0 ? null
      : thoiGian.length % 2 ? thoiGian[giua] : (thoiGian[giua - 1] + thoiGian[giua]) / 2;

    // 8. [13A+] Chất lượng báo cáo: bao nhiêu % báo cáo đã xét bị từ chối
    const daXet = soDuyet + soTuChoi;

    res.json({
      generated_at: new Date(),
      incidents: { ...dem, danger_open: dangMo.filter(s => s.severity === 'danger').length },
      users: soNguoiDung,
      reports: tongBaoCao,
      reports_last_7_days: theoNgay,
      open_by_category: theoLoai,
      open_by_severity: theoMuc,
      quality: {
        confirmed: soDuyet,
        rejected: soTuChoi,
        reject_rate: daXet ? soTuChoi / daXet : null
      },
      ai: {
        category_accuracy: soXet ? soDung / soXet : null,
        category_samples: soXet,
        severity_agreement: daChotMuc.length ? soKhop / daChotMuc.length : null,
        severity_samples: daChotMuc.length
      },
      median_review_hours: trungVi
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};