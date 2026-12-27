const mongoose = require('mongoose');
const Appeal = require('../models/Appeal');
const User = require('../models/User');
const Violation = require('../models/Violation');
const { SO_LAN_KHOA, thuHoiViPham, moKhoaSauKiemTraLai, dauThangVN, tenViPham } = require('../services/strikeService');
const { taoThongBao } = require('../services/notificationService');
const { laBanQuanLy } = require('../config/roles');
const { TEN_LOAI_THUONG: TEN_LOAI } = require('../config/categories');

// [PHIÊN 25] YÊU CẦU KIỂM TRA LẠI KHI BỊ KHÓA QUYỀN GỬI BÁO CÁO (xem models/Appeal.js)
const SO_LAN_TOI_DA = 2;

// Các yêu cầu thuộc lần khóa hiện tại của người dùng
const yeuCauLanKhoaNay = (user) =>
  Appeal.find({ user_id: user._id, lock_at: user.report_locked_at || null }).sort({ created_at: 1 }).lean();

const gonYeuCau = (a) => a && ({
  id: a._id,
  attempt: a.attempt,
  level: a.level,
  status: a.status,
  message: a.message,
  decision_note: a.decision_note,
  revoked_count: (a.revoked_ids || []).length,
  created_at: a.created_at,
  handled_at: a.handled_at
});

// Người dân xem tình trạng: còn gửi được không, đang chờ, kết quả lần trước
exports.getMine = async (req, res) => {
  try {
    const user = req.user;
    const ds = user.report_locked ? await yeuCauLanKhoaNay(user) : [];
    const dangCho = ds.find(a => a.status === 'pending');
    res.json({
      locked: user.report_locked === true,
      max: SO_LAN_TOI_DA,
      used: ds.length,
      can_appeal: user.report_locked === true && !dangCho && ds.length < SO_LAN_TOI_DA,
      pending: gonYeuCau(dangCho) || null,
      last: gonYeuCau([...ds].reverse().find(a => a.status !== 'pending')) || null,
      results: ds.filter(a => a.status !== 'pending').map(gonYeuCau) // [DF_10] kết quả mọi lần đã gửi
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Vi phạm làm người này bị khóa: vi phạm còn hiệu lực ghi trong tháng bị khóa
const viPhamGayKhoa = async (user) => {
  const tu = dauThangVN(user.report_locked_at || new Date());
  let ds = await Violation.find({ user_id: user._id, revoked: false, created_at: { $gte: tu } }).lean();
  if (!ds.length) ds = await Violation.find({ user_id: user._id, revoked: false }).lean();
  return ds;
};

// Ai được xem yêu cầu: Kiểm duyệt viên còn hoạt động, trừ người đã ghi vi phạm / Ban quản lý
const nguoiXem = async (level, loaiTru) => {
  const dk = level === 'manager'
    ? { role: 'manager' }
    : { role: 'moderator', _id: { $nin: loaiTru } };
  return User.find({ ...dk, is_locked: { $ne: true } }).select('_id').lean();
};

// Người dân gửi yêu cầu kiểm tra lại. Body: { message }
exports.create = async (req, res) => {
  try {
    const user = req.user;
    if (!user.report_locked) {
      return res.status(400).json({ message: 'Bạn đang không bị khóa quyền gửi báo cáo' });
    }
    const message = String(req.body?.message || '').trim().slice(0, 500);
    if (message.length < 10) {
      return res.status(400).json({ message: 'Hãy ghi rõ vì sao bạn thấy bị khóa chưa đúng (ít nhất 10 ký tự)' });
    }
    const ds = await yeuCauLanKhoaNay(user);
    if (ds.some(a => a.status === 'pending')) {
      return res.status(400).json({ message: 'Bạn đang có 1 yêu cầu chờ xem, hãy đợi kết quả' });
    }
    if (ds.length >= SO_LAN_TOI_DA) {
      return res.status(400).json({ message: `Bạn đã dùng hết ${SO_LAN_TOI_DA} lần yêu cầu kiểm tra lại cho lần khóa này` });
    }

    const viPham = await viPhamGayKhoa(user);
    const loaiTru = [...new Set(viPham.map(v => v.moderator_id).filter(Boolean).map(String))];
    const attempt = ds.length + 1;
    // Lần 1 cho Kiểm duyệt viên khác; lần 2, hoặc không còn ai khác, thì lên Ban quản lý
    let level = attempt === 1 ? 'moderator' : 'manager';
    let ds_xem = await nguoiXem(level, loaiTru);
    if (level === 'moderator' && !ds_xem.length) {
      level = 'manager';
      ds_xem = await nguoiXem(level, loaiTru);
    }

    const yc = await Appeal.create({
      user_id: user._id,
      message,
      attempt,
      level,
      lock_at: user.report_locked_at || null,
      violation_ids: viPham.map(v => v._id),
      excluded_moderators: loaiTru
    });

    await taoThongBao(ds_xem.map(u => u._id), {
      type: 'appeal_new',
      title: 'Có yêu cầu kiểm tra lại vi phạm',
      body: `${user.full_name || user.username} bị khóa quyền gửi báo cáo và yêu cầu xem lại ` +
        `(lần ${attempt}/${SO_LAN_TOI_DA}). Vào Duyệt > Kiểm tra lại để xem.`
    });

    res.status(201).json({
      message: level === 'manager'
        ? 'Đã gửi yêu cầu. Ban quản lý sẽ xem lại các vi phạm của bạn.'
        : 'Đã gửi yêu cầu. Một kiểm duyệt viên khác sẽ xem lại các vi phạm của bạn.',
      appeal: gonYeuCau(yc.toObject())
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Điều kiện xem 1 yêu cầu: Ban quản lý xem được mọi yêu cầu; Kiểm duyệt viên chỉ xem yêu cầu
// cấp Kiểm duyệt viên và không phải vi phạm do chính mình ghi
const duocXem = (user, a) =>
  laBanQuanLy(user.role) ||
  (a.level === 'moderator' && !(a.excluded_moderators || []).map(String).includes(String(user._id)));

const dieuKienXem = (user) => laBanQuanLy(user.role)
  ? { status: 'pending' }
  : { status: 'pending', level: 'moderator', excluded_moderators: { $ne: user._id } };

// Số yêu cầu đang chờ người này xem (số đỏ trên tab Duyệt)
exports.demChoXem = (user) => Appeal.countDocuments(dieuKienXem(user));

// Danh sách yêu cầu đang chờ, kèm từng vi phạm (ảnh, loại chọn, loại AI thấy, ai ghi, lý do)
exports.list = async (req, res) => {
  try {
    const ds = await Appeal.find(dieuKienXem(req.user)).sort({ created_at: 1 })
      .populate('user_id', 'username full_name avatar_url reject_strikes report_locked_at')
      .lean();
    const idViPham = ds.flatMap(a => a.violation_ids || []);
    const viPham = await Violation.find({ _id: { $in: idViPham } })
      .populate('moderator_id', 'username full_name')
      .populate('report_id', 'images category_code ai_predicted_category ai_confidence_score description address_text auto_decision')
      .lean();
    const theoId = new Map(viPham.map(v => [String(v._id), v]));

    res.json({
      appeals: ds.map(a => ({
        ...gonYeuCau(a),
        user: a.user_id ? {
          id: a.user_id._id,
          name: a.user_id.full_name || a.user_id.username,
          username: a.user_id.username,
          avatar_url: a.user_id.avatar_url || '',
          locked_at: a.user_id.report_locked_at
        } : null,
        violations: (a.violation_ids || []).map(id => theoId.get(String(id))).filter(Boolean).map(v => ({
          id: v._id,
          reason: tenViPham(v.reason_code),
          note: v.note,
          created_at: v.created_at,
          revoked: v.revoked,
          moderator: v.moderator_id ? (v.moderator_id.full_name || v.moderator_id.username) : '',
          report: v.report_id ? {
            images: v.report_id.images || [],
            category: TEN_LOAI[v.report_id.category_code] || v.report_id.category_code,
            ai_category: v.report_id.ai_predicted_category
              ? (TEN_LOAI[v.report_id.ai_predicted_category] || v.report_id.ai_predicted_category) : null,
            ai_confidence: v.report_id.ai_confidence_score ?? null,
            description: v.report_id.description || '',
            address: v.report_id.address_text || ''
          } : null
        }))
      }))
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Xét yêu cầu. Body: { revoke_ids: [id vi phạm ghi sai], note: 'kết luận' }
// Thu hồi ít nhất 1 vi phạm = chấp nhận và mở khóa; không thu hồi = giữ nguyên khóa
exports.decide = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(400).json({ message: 'Mã yêu cầu không hợp lệ' });
    }
    const yc = await Appeal.findById(req.params.id);
    if (!yc) return res.status(404).json({ message: 'Không tìm thấy yêu cầu' });
    if (yc.status !== 'pending') return res.status(400).json({ message: 'Yêu cầu này đã được xét' });
    if (!duocXem(req.user, yc)) {
      return res.status(403).json({ message: 'Bạn không xét yêu cầu này được (vi phạm do bạn ghi, hoặc đã chuyển Ban quản lý)' });
    }
    const note = String(req.body?.note || '').trim().slice(0, 500);
    if (note.length < 5) return res.status(400).json({ message: 'Ghi kết luận cho người dân (ít nhất 5 ký tự)' });

    const muonThuHoi = new Set((req.body?.revoke_ids || []).map(String));
    const daThuHoi = [];
    let ketQua = null;
    for (const id of yc.violation_ids.map(String)) {
      if (!muonThuHoi.has(id)) continue;
      const v = await Violation.findById(id);
      if (!v || v.revoked) continue;
      ketQua = await thuHoiViPham(v, req.user._id, `Kiểm tra lại: ${note}`);
      daThuHoi.push(v._id);
    }

    yc.status = daThuHoi.length ? 'accepted' : 'rejected';
    yc.handled_by = req.user._id;
    yc.handled_at = new Date();
    yc.decision_note = note;
    yc.revoked_ids = daThuHoi;
    await yc.save();
    // [DF_11] Yêu cầu được chấp nhận thì mở khóa, kể cả khi người dân có trên 3 vi phạm
    if (daThuHoi.length) await moKhoaSauKiemTraLai(yc.user_id, req.user._id, note);

    const nguoi = await User.findById(yc.user_id).select('report_locked reject_strikes').lean();
    const moKhoa = nguoi && !nguoi.report_locked;
    const conLan = SO_LAN_TOI_DA - yc.attempt;
    const ai = laBanQuanLy(req.user.role) ? 'Ban quản lý' : 'Kiểm duyệt viên';
    let body;
    if (moKhoa) {
      body = `${ai} đã xem lại và thu hồi ${daThuHoi.length} vi phạm của bạn. Bạn đã gửi báo cáo lại được. ` +
        `Kết luận: ${note}`;
    } else if (daThuHoi.length) {
      body = `${ai} đã thu hồi ${daThuHoi.length} vi phạm nhưng bạn vẫn còn ${nguoi?.reject_strikes ?? ''}/${SO_LAN_KHOA} ` +
        `vi phạm nên vẫn bị khóa. Kết luận: ${note}`;
    } else {
      body = `${ai} đã xem lại và giữ nguyên các vi phạm. Kết luận: ${note}. ` +
        (conLan > 0 ? `Bạn còn ${conLan} lần yêu cầu, lần sau Ban quản lý sẽ trực tiếp xem.`
          : 'Bạn đã dùng hết lượt yêu cầu kiểm tra lại cho lần khóa này.');
    }
    await taoThongBao([yc.user_id], {
      type: moKhoa ? 'report_unlocked' : 'appeal_result',
      title: moKhoa ? 'Đã mở khóa quyền gửi báo cáo' : 'Kết quả kiểm tra lại',
      body
    });

    res.json({
      message: moKhoa ? `Đã thu hồi ${daThuHoi.length} vi phạm và mở khóa cho người dân`
        : daThuHoi.length ? `Đã thu hồi ${daThuHoi.length} vi phạm (vẫn còn khóa)` : 'Đã giữ nguyên vi phạm',
      unlocked: moKhoa,
      strikes: ketQua?.strikes ?? nguoi?.reject_strikes ?? null
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
