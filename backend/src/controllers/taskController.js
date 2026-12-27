const fs = require('fs');
const mongoose = require('mongoose');
const Incident = require('../models/Incident');
const Report = require('../models/Report');
const { docKetQuaTuMay } = require('../services/aiService'); // [PHIÊN 22] AI chạy trên điện thoại
const { luuCacAnh } = require('../services/khoAnh'); // [PHIÊN 23] ảnh lưu cả trong MongoDB
const { khoangCach, baoCanNghiemThu } = require('../services/notificationService');
const { khungAI, bamAnh } = require('./reportController');
const { chiTietSuCo, nguoiGon } = require('./incidentController');
const { LOAI, LOAI_AI } = require('../config/categories');
const {
  BAN_KINH_NGHIEM_THU, SO_VIEC_TOI_DA, HAN_XU_LY_GIO, hanXuLy, daQuaHan, lucDuyet
} = require('../config/incidentFlow');

// [PHIÊN 21] VIỆC CỦA NHÂN VIÊN HIỆN TRƯỜNG
//   GET  /api/tasks?tab=open|mine|done   danh sách việc (mức nguy hiểm + hạn xử lý)
//   GET  /api/tasks/:id                  chi tiết (ảnh người dân, vị trí, nhật ký)
//   POST /api/tasks/:id/claim            nhận việc (chỉ 1 người nhận được)
//   POST /api/tasks/:id/complete         gửi ảnh sau khi sửa (chụp tại chỗ, GPS trong 50 m)

const DIEM_MUC = { low: 1, medium: 2, high: 3, danger: 4 };
const mucCua = (i) => i.severity || i.ai_severity;
const NGUONG_CON_SU_CO = 0.5; // AI vẫn thấy đúng loại sự cố với độ tin cậy này -> gắn cờ cho người nghiệm thu
const SO_NGAY_DA_XONG = 30;

// Xếp việc: nặng trước -> cùng mức thì quá hạn trước -> hạn gần trước
// [DF_08] Sự cố Nguy hiểm luôn đứng trước sự cố mức thấp hơn, kể cả khi sự cố kia đã quá hạn
const sapXepViec = (now) => (a, b) =>
  (DIEM_MUC[mucCua(b)] || 0) - (DIEM_MUC[mucCua(a)] || 0) ||
  Number(daQuaHan(b, now)) - Number(daQuaHan(a, now)) ||
  (hanXuLy(a) ?? Infinity) - (hanXuLy(b) ?? Infinity);

// 1 dòng việc cho app
const dongViec = (i, r, now) => {
  const han = hanXuLy(i);
  return {
    id: i._id,
    category_code: i.category_code,
    status: i.status,
    severity: i.severity,
    ai_severity: i.ai_severity,
    report_count: i.report_count,
    image_url: r?.images?.[0] || null,
    address_text: r?.address_text || '',
    description: r?.description || '',
    latitude: i.location.coordinates[1],
    longitude: i.location.coordinates[0],
    created_at: i.created_at,
    approved_at: lucDuyet(i) ? new Date(lucDuyet(i)) : null,
    deadline_at: han ? new Date(han) : null,
    hours_left: han ? Math.round(((han - now) / 3600000) * 10) / 10 : null,
    overdue: daQuaHan(i, now),
    assignee: nguoiGon(i.assignee),
    assigned_at: i.assigned_at || null,
    return_count: i.return_count || 0,
    // Lần nghiệm thu gần nhất không đạt: lý do để nhân viên sửa lại
    returned_reason: i.status === 'in_progress' && i.verification?.result === 'fail' ? i.verification.reason : null,
    completion: i.completion ? {
      image_url: i.completion.images?.[0] || null,
      submitted_at: i.completion.submitted_at,
      distance_m: i.completion.distance_m ?? null,
      ai_status: i.completion.ai_status || null
    } : null,
    resolved_at: i.resolved_at || null
  };
};

exports.getTasks = async (req, res) => {
  try {
    const tab = ['mine', 'done'].includes(req.query.tab) ? req.query.tab : 'open';
    const toi = req.user._id;
    const now = Date.now();
    const dieuKien = {
      open: { status: 'approved', assignee: null },
      mine: { status: { $in: ['in_progress', 'pending_verification'] }, assignee: toi },
      done: {
        status: 'resolved',
        resolved_via: 'verification',
        'completion.by': toi,
        resolved_at: { $gte: new Date(now - SO_NGAY_DA_XONG * 24 * 3600000) }
      }
    };

    const [ds, soMo, soCuaToi, soXong] = await Promise.all([
      Incident.find({ ...dieuKien[tab], category_code: { $in: LOAI } })
        .populate('assignee', 'username full_name avatar_url')
        .lean(),
      Incident.countDocuments({ ...dieuKien.open, category_code: { $in: LOAI } }),
      Incident.countDocuments({ ...dieuKien.mine, category_code: { $in: LOAI } }),
      Incident.countDocuments({ ...dieuKien.done, category_code: { $in: LOAI } })
    ]);

    if (tab === 'done') {
      ds.sort((a, b) => new Date(b.resolved_at) - new Date(a.resolved_at));
    } else if (tab === 'mine') {
      // Bị trả lại (cần làm lại) lên đầu, rồi tới việc đang làm, chờ nghiệm thu xuống cuối
      ds.sort((a, b) =>
        Number(b.status === 'in_progress') - Number(a.status === 'in_progress') ||
        Number(b.verification?.result === 'fail') - Number(a.verification?.result === 'fail') ||
        sapXepViec(now)(a, b));
    } else {
      ds.sort(sapXepViec(now));
    }

    // Ảnh + địa chỉ: báo cáo hợp lệ mới nhất của mỗi sự cố
    const reports = await Report.find({ incident_id: { $in: ds.map(i => i._id) }, status: { $ne: 'rejected' } })
      .sort({ created_at: -1 })
      .select('incident_id images address_text description')
      .lean();
    const moiNhat = {};
    reports.forEach(r => { if (!moiNhat[String(r.incident_id)]) moiNhat[String(r.incident_id)] = r; });

    const quaHanCuaToi = tab === 'mine' ? ds.filter(i => daQuaHan(i, now)).length : null;
    res.json({
      tab,
      counts: { open: soMo, mine: soCuaToi, done: soXong },
      mine_overdue: quaHanCuaToi,
      limit_in_progress: SO_VIEC_TOI_DA,
      radius_m: BAN_KINH_NGHIEM_THU,
      sla_hours: HAN_XU_LY_GIO,
      items: ds.map(i => dongViec(i, moiNhat[String(i._id)], now))
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

exports.getTask = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã việc không hợp lệ' });
    }
    const kq = await chiTietSuCo(req.params.id);
    if (!kq) return res.status(404).json({ message: 'Không tìm thấy việc' });
    const coTheNhan = kq.incident.status === 'approved' && !kq.incident.assignee;
    const cuaToi = String(kq.incident.assignee?.id || '') === String(req.user._id);
    res.json({ ...kq, can_claim: coTheNhan, is_mine: cuaToi, radius_m: BAN_KINH_NGHIEM_THU });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// NHẬN VIỆC: findOneAndUpdate CÓ ĐIỀU KIỆN (status approved + chưa ai nhận) -> 2 người bấm cùng lúc
// thì chỉ 1 người được, người còn lại nhận lỗi 409
exports.claimTask = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã việc không hợp lệ' });
    }
    const dangLam = await Incident.countDocuments({ assignee: req.user._id, status: 'in_progress' });
    if (dangLam >= SO_VIEC_TOI_DA) {
      return res.status(400).json({
        code: 'TOO_MANY_TASKS',
        message: `Bạn đang làm ${dangLam} việc. Hoàn thành bớt rồi nhận thêm (tối đa ${SO_VIEC_TOI_DA})`
      });
    }
    const luc = new Date();
    const suCo = await Incident.findOneAndUpdate(
      { _id: req.params.id, status: 'approved', assignee: null },
      {
        $set: { status: 'in_progress', assignee: req.user._id, assigned_at: luc },
        $push: { history: { action: 'claimed', by: req.user._id, at: luc } }
      },
      { returnDocument: 'after' }
    );
    if (!suCo) {
      const coTonTai = await Incident.findById(req.params.id).populate('assignee', 'full_name username').lean();
      if (!coTonTai) return res.status(404).json({ message: 'Không tìm thấy việc' });
      return res.status(409).json({
        code: 'ALREADY_CLAIMED',
        message: coTonTai.assignee
          ? `${coTonTai.assignee.full_name || coTonTai.assignee.username} đã nhận việc này trước bạn`
          : 'Việc này không còn ở trạng thái chờ nhận'
      });
    }
    res.json({ message: 'Đã nhận việc. Hãy tới hiện trường xử lý', task: { id: suCo._id, status: suCo.status } });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

const xoaAnh = (files) => (files || []).forEach(f => fs.unlink(f.path, () => {}));

// GỬI ẢNH SAU KHI SỬA (form-data: images[1..3], latitude, longitude, accuracy, note,
//   ai_result = kết quả AI chạy trên điện thoại cho ảnh đầu tiên, chuỗi JSON [PHIÊN 22])
// - Ảnh chụp bằng camera trong app (app không cho chọn từ thư viện)
// - Vị trí lúc chụp phải cách vị trí sự cố <= 50 m
// - Ảnh trùng ảnh báo cáo / ảnh nghiệm thu khác -> từ chối
// - Gửi xong: chờ nghiệm thu, AI chạy lại trên ảnh để gắn cờ nếu vẫn thấy sự cố
exports.completeTask = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      xoaAnh(req.files);
      return res.status(400).json({ message: 'Mã việc không hợp lệ' });
    }
    if (!req.files || req.files.length === 0) {
      return res.status(400).json({ message: 'Cần ít nhất 1 ảnh chụp sau khi sửa' });
    }
    const lat = parseFloat(req.body.latitude);
    const lng = parseFloat(req.body.longitude);
    const doChinhXac = parseFloat(req.body.accuracy);
    if (Number.isNaN(lat) || Number.isNaN(lng)) {
      xoaAnh(req.files);
      return res.status(400).json({ message: 'Không có vị trí GPS. Hãy bật định vị rồi chụp lại' });
    }

    const suCo = await Incident.findById(req.params.id);
    if (!suCo) {
      xoaAnh(req.files);
      return res.status(404).json({ message: 'Không tìm thấy việc' });
    }
    if (String(suCo.assignee) !== String(req.user._id) || suCo.status !== 'in_progress') {
      xoaAnh(req.files);
      return res.status(403).json({ message: 'Việc này không còn do bạn xử lý (đã gửi nghiệm thu hoặc bị thu hồi)' });
    }

    const met = Math.round(khoangCach([lng, lat], suCo.location.coordinates));
    if (met > BAN_KINH_NGHIEM_THU) {
      xoaAnh(req.files);
      return res.status(400).json({
        code: 'TOO_FAR',
        distance_m: met,
        radius_m: BAN_KINH_NGHIEM_THU,
        message: `Bạn đang cách vị trí sự cố khoảng ${met} m. Hãy tới đúng chỗ (trong ${BAN_KINH_NGHIEM_THU} m) rồi chụp`
      });
    }

    const hash = await bamAnh(req.files[0].path);
    const trung = await Report.exists({ image_hash: hash }) ||
      await Incident.exists({ _id: { $ne: suCo._id }, 'completion.image_hash': hash });
    if (trung) {
      xoaAnh(req.files);
      return res.status(409).json({ message: 'Ảnh này đã được dùng trước đó. Hãy chụp ảnh mới tại hiện trường' });
    }

    const anh = req.files.map(f => `/uploads/${f.filename}`);
    await luuCacAnh(req.files, anh); // [PHIÊN 23] chép ảnh vào MongoDB (máy chủ online)
    const luc = new Date();
    const ghiChu = String(req.body.note || '').trim().slice(0, 300);
    // Có điều kiện: tránh gửi đúng lúc Kiểm duyệt viên vừa thu hồi
    const daGui = await Incident.findOneAndUpdate(
      { _id: suCo._id, status: 'in_progress', assignee: req.user._id },
      {
        $set: {
          status: 'pending_verification',
          completion: {
            by: req.user._id,
            images: anh,
            image_hash: hash,
            note: ghiChu,
            latitude: lat,
            longitude: lng,
            accuracy_m: Number.isNaN(doChinhXac) ? null : Math.round(doChinhXac),
            distance_m: met,
            submitted_at: luc,
            ai_status: 'checking'
          }
        },
        $push: { history: { action: 'submitted', by: req.user._id, at: luc, note: ghiChu } }
      },
      { returnDocument: 'after' }
    );
    if (!daGui) {
      xoaAnh(req.files);
      return res.status(409).json({ message: 'Việc vừa bị thu hồi, không gửi được' });
    }

    res.json({
      message: 'Đã gửi nghiệm thu. Kiểm duyệt viên sẽ so ảnh trước / sau',
      task: { id: daGui._id, status: daGui.status },
      distance_m: met
    });

    // ===== Sau khi trả lời: xem kết quả AI kiểm lại ảnh sau sửa + báo Kiểm duyệt viên =====
    // [PHIÊN 22] AI đã chạy trên điện thoại của nhân viên, kết quả gửi kèm (ai_result)
    let capNhat;
    if (!LOAI_AI.includes(daGui.category_code)) {
      capNhat = { 'completion.ai_status': 'unsupported' }; // model chưa học loại này
    } else {
      const kq = docKetQuaTuMay(req.body.ai_result);
      if (!kq || !Array.isArray(kq.detections)) {
        capNhat = { 'completion.ai_status': 'error' };
      } else {
        const cungLoai = kq.detections.filter(d => d.label === daGui.category_code);
        const cao = cungLoai.reduce((m, d) => Math.max(m, d.confidence || 0), 0);
        capNhat = {
          'completion.ai_status': cao >= NGUONG_CON_SU_CO ? 'still_detected' : 'clear',
          'completion.ai_label': cungLoai.length ? daGui.category_code : null,
          'completion.ai_confidence': cungLoai.length ? cao : null,
          'completion.ai_detections': khungAI(kq),
          'completion.ai_image_size': kq.image_size || undefined
        };
      }
    }
    await Incident.updateOne(
      { _id: daGui._id, 'completion.submitted_at': luc },
      { $set: capNhat, ...(capNhat['completion.ai_status'] === 'still_detected' ? { $inc: { ai_flag_count: 1 } } : {}) }
    );
    await baoCanNghiemThu(daGui, req.user.full_name || req.user.username);
    console.log(`🛠️ Nghiệm thu ${daGui._id}: cách ${met} m, AI ${capNhat['completion.ai_status']}`);
  } catch (error) {
    console.error('Lỗi completeTask:', error.message);
    if (!res.headersSent) {
      xoaAnh(req.files);
      res.status(500).json({ message: 'Lỗi server', error: error.message });
    }
  }
};

// Tổng kết công việc của nhân viên (màn Tài khoản / đầu màn Việc của tôi)
exports.getMyStats = async (req, res) => {
  try {
    const toi = req.user._id;
    const xong = await Incident.find({ 'completion.by': toi, status: 'resolved', resolved_via: 'verification' })
      .select('assigned_at resolved_at return_count history').lean();
    const gio = xong
      .filter(i => i.assigned_at && i.resolved_at)
      .map(i => (new Date(i.resolved_at) - new Date(i.assigned_at)) / 3600000);
    const dangLam = await Incident.countDocuments({ assignee: toi, status: 'in_progress' });
    const choNghiemThu = await Incident.countDocuments({ assignee: toi, status: 'pending_verification' });
    res.json({
      completed: xong.length,
      first_pass: xong.filter(i => !i.return_count).length,
      first_pass_rate: xong.length ? xong.filter(i => !i.return_count).length / xong.length : null,
      avg_hours: gio.length ? gio.reduce((a, b) => a + b, 0) / gio.length : null,
      in_progress: dangLam,
      pending_verification: choNghiemThu
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
