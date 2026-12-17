const mongoose = require('mongoose');
const User = require('../models/User');
const Report = require('../models/Report');
const Violation = require('../models/Violation');
const { tenViPham } = require('../services/strikeService');
const { taoThongBao } = require('../services/notificationService');
const { cauLyDo, LY_DO_TU_CHOI } = require('../config/violations');
const { TEN_LOAI_THUONG: TEN_LOAI } = require('../config/categories');

// [PHIÊN 25] BAN QUẢN LÝ SOÁT KIỂM DUYỆT VIÊN
// - Nhật ký: các lần từ chối + ghi vi phạm của 1 kiểm duyệt viên trong kỳ, kèm AI có đồng ý không,
//   vi phạm còn hiệu lực hay đã bị thu hồi (ai thu hồi, vì sao). Ban quản lý thu hồi ngay tại đây được
// - Cảnh cáo: lưu vào tài khoản kiểm duyệt viên + gửi thông báo cho họ
const NGUONG_AI_DONG_Y = 0.6; // giống services/dashboardService.js

const tenNguoi = (u) => (u ? (u.full_name || u.username) : '');

// Kỳ xem: from / to là mốc ISO do Dashboard trả về (period.from, period.to). Thiếu thì lấy 30 ngày qua
const docKyISO = (q) => {
  const den = new Date(q.to || Date.now());
  const tu = new Date(q.from || den.getTime() - 30 * 24 * 60 * 60 * 1000);
  if (isNaN(tu) || isNaN(den)) return null;
  return { tu, den: new Date(den.getTime() + 1) };
};

// GET /api/dashboard/moderators/:id?from=ISO&to=ISO
exports.getLog = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ message: 'Mã không hợp lệ' });
    const ky = docKyISO(req.query);
    if (!ky) return res.status(400).json({ message: 'Kỳ xem không hợp lệ' });
    const kdv = await User.findById(req.params.id)
      .select('username full_name role avatar_url moderator_warnings')
      .populate('moderator_warnings.by', 'username full_name').lean();
    if (!kdv) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });

    const [tuChoi, viPham] = await Promise.all([
      Report.find({ reviewed_by: kdv._id, status: 'rejected', reviewed_at: { $gte: ky.tu, $lt: ky.den } })
        .select('images category_code ai_predicted_category ai_confidence_score reject_reason reject_code ' +
          'user_id reviewed_at address_text description')
        .populate('user_id', 'username full_name').lean(),
      Violation.find({ moderator_id: kdv._id, created_at: { $gte: ky.tu, $lt: ky.den } })
        .populate('user_id', 'username full_name')
        .populate('revoked_by', 'username full_name')
        .populate('report_id', 'images category_code ai_predicted_category ai_confidence_score ' +
          'reject_reason reject_code status address_text description reviewed_at')
        .lean()
    ]);

    const vpTheoBaoCao = new Map(viPham.filter(v => v.report_id).map(v => [String(v.report_id._id), v]));
    const goiViPham = (v) => v && ({
      id: v._id,
      reason: tenViPham(v.reason_code),
      note: v.note || '',
      revoked: v.revoked === true,
      revoked_kind: v.revoked_kind,
      revoked_by: tenNguoi(v.revoked_by),
      revoked_reason: v.revoked_reason || ''
    });
    const goiBaoCao = (r, v, nguoi) => {
      const aiDongY = Boolean(r.ai_predicted_category) && r.ai_predicted_category === r.category_code &&
        (r.ai_confidence_score || 0) >= NGUONG_AI_DONG_Y;
      return {
        report_id: r._id,
        at: r.reviewed_at || v?.created_at,
        kind: r.status === 'rejected' || !r.status ? 'rejected' : 'approved_with_violation',
        user: tenNguoi(nguoi),
        images: r.images || [],
        category: TEN_LOAI[r.category_code] || r.category_code,
        ai_category: r.ai_predicted_category ? (TEN_LOAI[r.ai_predicted_category] || r.ai_predicted_category) : null,
        ai_confidence: r.ai_confidence_score ?? null,
        // Từ chối vì ảnh giả / sai loại / spam mà AI nhận đúng loại người dân chọn
        ai_disagree: aiDongY && ['fake_image', 'wrong_type', 'spam'].includes(r.reject_code),
        reject_reason: r.reject_reason || (r.reject_code ? cauLyDo(r.reject_code, '') : ''),
        description: r.description || '',
        address: r.address_text || '',
        violation: goiViPham(v)
      };
    };

    const items = tuChoi.map(r => goiBaoCao(r, vpTheoBaoCao.get(String(r._id)), r.user_id));
    const daCo = new Set(tuChoi.map(r => String(r._id)));
    // Vi phạm ghi khi DUYỆT (sửa đúng loại), hoặc báo cáo không còn trong danh sách từ chối
    viPham.filter(v => !v.report_id || !daCo.has(String(v.report_id._id))).forEach(v => {
      items.push(goiBaoCao({ ...(v.report_id || {}), status: v.report_id?.status }, v, v.user_id));
    });
    items.sort((a, b) => new Date(b.at) - new Date(a.at));

    res.json({
      moderator: {
        id: kdv._id,
        name: tenNguoi(kdv),
        role: kdv.role,
        avatar_url: kdv.avatar_url || '',
        warnings: (kdv.moderator_warnings || []).map(w => ({ at: w.at, by: tenNguoi(w.by), reason: w.reason }))
          .sort((a, b) => new Date(b.at) - new Date(a.at))
      },
      summary: {
        rejected: tuChoi.length,
        violations: viPham.length,
        revoked: viPham.filter(v => v.revoked && v.revoked_kind === 'single').length,
        ai_disagree: items.filter(i => i.ai_disagree).length
      },
      items,
      reject_reasons: Object.keys(LY_DO_TU_CHOI).length // giữ tương thích nếu app cần
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// POST /api/dashboard/moderators/:id/warn  Body: { reason }
exports.warn = async (req, res) => {
  try {
    if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ message: 'Mã không hợp lệ' });
    const reason = String(req.body?.reason || '').trim().slice(0, 500);
    if (reason.length < 5) return res.status(400).json({ message: 'Ghi lý do cảnh cáo (ít nhất 5 ký tự)' });
    const kdv = await User.findById(req.params.id).select('role username full_name moderator_warnings');
    if (!kdv) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    if (!['moderator', 'manager'].includes(kdv.role)) {
      return res.status(400).json({ message: 'Chỉ cảnh cáo được kiểm duyệt viên' });
    }
    kdv.moderator_warnings.push({ at: new Date(), by: req.user._id, reason });
    await kdv.save();
    const lan = kdv.moderator_warnings.length;
    await taoThongBao([kdv._id], {
      type: 'moderator_warning',
      title: 'Ban quản lý cảnh cáo về kiểm duyệt',
      body: `Lý do: ${reason}. Đây là lần cảnh cáo thứ ${lan}. ` +
        'Hãy xem kỹ ảnh và gợi ý của AI trước khi từ chối hoặc ghi vi phạm cho người dân.'
    });
    res.json({ message: `Đã gửi cảnh cáo (lần ${lan}) tới ${tenNguoi(kdv)}`, warnings: lan });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
