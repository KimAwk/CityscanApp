const mongoose = require('mongoose');
const User = require('../models/User');
const Report = require('../models/Report'); // [PHIÊN 13D] thống kê báo cáo từng người
const Incident = require('../models/Incident'); // [PHIÊN 21] khối lượng việc của nhân viên hiện trường
const Violation = require('../models/Violation'); // [PHIÊN 21]
const { ROLES, ROLE_RANK, ROLE_NAMES, laNhanSu } = require('../config/roles'); // [PHIÊN 14]
const { SO_LAN_KHOA, LY_DO_TU_CHOI } = require('../config/violations');
const { thuHoiViPham, moKhoaQuyenGui, tenViPham } = require('../services/strikeService');
const { baoMoKhoa, baoThuHoiViPham } = require('../services/notificationService');
const { daQuaHan } = require('../config/incidentFlow');
const { TEN_LOAI } = require('../config/categories');

// DANH SÁCH TÀI KHOẢN (admin)
// [PHIÊN 13D] Kèm thống kê báo cáo của từng người để phát hiện tài khoản spam
exports.getUsers = async (req, res) => {
  try {
    const users = await User.find()
      .select('username full_name email phone auth_provider role created_at avatar_url is_locked locked_reason reject_strikes ' +
        'report_locked report_locked_at report_locked_reason')
      .sort({ created_at: -1 })
      .lean();
    // [PHIÊN 14] Quyền cao lên đầu: Ban quản lý -> Kiểm duyệt viên -> Nhân viên hiện trường -> Người dân
    // [PHIÊN 21] Trong nhóm người dân: người bị khóa quyền gửi lên trước để Ban quản lý thấy ngay
    users.sort((a, b) => (ROLE_RANK[b.role] || 0) - (ROLE_RANK[a.role] || 0) ||
      Number(b.report_locked === true) - Number(a.report_locked === true));

    // Gom báo cáo theo người gửi: tổng, được duyệt, bị từ chối, lần gửi gần nhất
    const thongKe = await Report.aggregate([
      {
        $group: {
          _id: '$user_id',
          tong: { $sum: 1 },
          duyet: { $sum: { $cond: [{ $eq: ['$status', 'confirmed'] }, 1, 0] } },
          tuChoi: { $sum: { $cond: [{ $eq: ['$status', 'rejected'] }, 1, 0] } },
          ganNhat: { $max: '$created_at' }
        }
      }
    ]);
    const theoNguoi = new Map(thongKe.map(t => [String(t._id), t]));

    res.json(users.map(u => {
      const t = theoNguoi.get(String(u._id)) || { tong: 0, duyet: 0, tuChoi: 0, ganNhat: null };
      const daXet = t.duyet + t.tuChoi;
      return {
        ...u,
        strike_limit: SO_LAN_KHOA,
        report_total: t.tong,
        report_confirmed: t.duyet,
        report_rejected: t.tuChoi,
        reject_rate: daXet ? t.tuChoi / daXet : null,
        last_report_at: t.ganNhat
      };
    }));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐỔI QUYỀN TÀI KHOẢN
// Body: { "role": "citizen" | "moderator" | "field_officer" | "manager" }
// [PHIÊN 21] Chỉ Ban quản lý đổi quyền (route đã chặn). Quy tắc:
//  - Không tự đổi quyền của mình
//  - Hệ thống luôn còn ít nhất 1 Ban quản lý
//  - Tài khoản đang bị khóa / khóa quyền gửi báo cáo phải mở khóa trước khi thành nhân sự
//  - Nhân viên đang giữ việc thì phải thu hồi / giao lại việc trước khi đổi quyền
exports.setRole = async (req, res) => {
  try {
    const role = req.body?.role;
    const { id } = req.params;

    if (!ROLES.includes(role)) {
      return res.status(400).json({ message: 'Quyền không hợp lệ' });
    }
    if (!mongoose.isValidObjectId(id)) {
      return res.status(400).json({ message: 'Mã tài khoản không hợp lệ' });
    }
    if (String(req.user._id) === id) {
      return res.status(400).json({ message: 'Không tự đổi quyền của chính mình được' });
    }

    const user = await User.findById(id);
    if (!user) {
      return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    }
    if (user.role === role) {
      return res.status(400).json({ message: `Tài khoản đã có quyền ${ROLE_NAMES[role]}` });
    }
    if ((user.is_locked || user.report_locked) && laNhanSu(role)) {
      return res.status(400).json({ message: 'Hãy mở khóa tài khoản trước khi cấp quyền nhân sự' });
    }
    // Không hạ quyền Ban quản lý cuối cùng
    if (user.role === 'manager') {
      const soBQL = await User.countDocuments({ role: 'manager' });
      if (soBQL <= 1) {
        return res.status(400).json({ message: 'Không thể hạ quyền Ban quản lý cuối cùng' });
      }
    }
    if (user.role === 'field_officer') {
      const dangGiu = await Incident.countDocuments({ assignee: user._id, status: { $in: ['in_progress', 'pending_verification'] } });
      if (dangGiu > 0) {
        return res.status(400).json({
          message: `Nhân viên đang giữ ${dangGiu} việc. Hãy thu hồi hoặc giao lại trước khi đổi quyền`
        });
      }
    }

    user.role = role;
    await user.save();

    res.json({
      message: `Đã chuyển ${user.full_name || user.username} thành ${ROLE_NAMES[role]}`,
      user: { id: user._id, username: user.username, full_name: user.full_name, role: user.role }
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 13D] KHÓA / MỞ KHÓA TÀI KHOẢN (admin)
// Body: { "locked": true, "reason": "Gửi ảnh rác nhiều lần" } hoặc { "locked": false }
exports.setLock = async (req, res) => {
  try {
    const { id } = req.params;
    const khoa = req.body?.locked === true;
    const lyDo = (req.body?.reason || '').trim();

    if (!mongoose.isValidObjectId(id)) {
      return res.status(400).json({ message: 'Mã tài khoản không hợp lệ' });
    }
    if (String(req.user._id) === id) {
      return res.status(400).json({ message: 'Không thể tự khóa tài khoản của mình' });
    }

    const user = await User.findById(id);
    if (!user) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });

    // [PHIÊN 14] Không khóa nhân sự (Kiểm duyệt viên, Nhân viên, Ban quản lý): phải hạ quyền trước
    if (khoa && laNhanSu(user.role)) {
      return res.status(400).json({ message: 'Hãy chuyển về Người dân trước khi khóa tài khoản này' });
    }
    if (khoa && lyDo.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do khóa (ít nhất 5 ký tự)' });
    }

    user.is_locked = khoa;
    user.locked_reason = khoa ? lyDo : '';
    user.locked_at = khoa ? new Date() : null;
    // [PHIÊN 21] Khóa CẢ tài khoản là thao tác tay của Ban quản lý (khác khóa quyền gửi báo cáo do vi phạm).
    // Mở khóa tài khoản không đụng tới số vi phạm: muốn xóa vi phạm thì dùng "Mở khóa gửi báo cáo"
    if (khoa) user.fcm_tokens = []; // không gửi thông báo đẩy tới máy của tài khoản bị khóa
    await user.save();

    res.json({ message: khoa ? 'Đã khóa tài khoản' : 'Đã mở khóa tài khoản' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ===== [PHIÊN 21] VI PHẠM + KHÓA QUYỀN GỬI BÁO CÁO (Ban quản lý) =====

// Lịch sử vi phạm + khóa / mở khóa của 1 người. GET /api/users/:id/violations
exports.getViolations = async (req, res) => {
  try {
    const { id } = req.params;
    if (!mongoose.isValidObjectId(id)) return res.status(400).json({ message: 'Mã tài khoản không hợp lệ' });
    const user = await User.findById(id)
      .select('username full_name role reject_strikes report_locked report_locked_at report_locked_reason lock_events')
      .populate('lock_events.by', 'username full_name')
      .lean();
    if (!user) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });

    const ds = await Violation.find({ user_id: id })
      .sort({ created_at: -1 })
      .populate('moderator_id', 'username full_name')
      .populate('revoked_by', 'username full_name')
      .lean();
    const anh = await Report.find({ _id: { $in: ds.map(v => v.report_id).filter(Boolean) } })
      .select('images address_text').lean();
    const anhTheoId = new Map(anh.map(r => [String(r._id), r]));
    const ten = (u) => (u ? u.full_name || u.username : null);

    res.json({
      user: {
        id: user._id,
        username: user.username,
        full_name: user.full_name,
        role: user.role,
        strikes: user.reject_strikes || 0,
        strike_limit: SO_LAN_KHOA,
        report_locked: user.report_locked === true,
        report_locked_at: user.report_locked_at,
        report_locked_reason: user.report_locked_reason || ''
      },
      lock_events: [...(user.lock_events || [])].reverse().map(e => ({
        kind: e.kind, at: e.at, reason: e.reason, by_name: ten(e.by) || 'Hệ thống tự khóa'
      })),
      violations: ds.map(v => {
        const r = anhTheoId.get(String(v.report_id));
        return {
          id: v._id,
          reason_code: v.reason_code,
          reason_label: tenViPham(v.reason_code),
          note: v.note || '',
          category_code: v.category_code,
          category_name: TEN_LOAI[v.category_code] || null,
          image_url: r?.images?.[0] || null,
          address_text: r?.address_text || '',
          incident_id: v.incident_id,
          moderator_name: ten(v.moderator_id),
          created_at: v.created_at,
          revoked: v.revoked === true,
          revoked_kind: v.revoked_kind || null,
          revoked_by_name: ten(v.revoked_by),
          revoked_at: v.revoked_at,
          revoked_reason: v.revoked_reason || ''
        };
      })
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Mở khóa quyền gửi báo cáo. POST /api/users/:id/unlock-report  Body: { reason }
// Thu hồi mọi vi phạm còn hiệu lực (đếm về 0), lịch sử vẫn giữ
exports.unlockReport = async (req, res) => {
  try {
    const { id } = req.params;
    const lyDo = String(req.body?.reason || '').trim().slice(0, 300);
    if (!mongoose.isValidObjectId(id)) return res.status(400).json({ message: 'Mã tài khoản không hợp lệ' });
    if (lyDo.length < 5) return res.status(400).json({ message: 'Vui lòng nhập lý do mở khóa (ít nhất 5 ký tự)' });
    const user = await User.findById(id).select('report_locked reject_strikes full_name username').lean();
    if (!user) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    if (!user.report_locked && !user.reject_strikes) {
      return res.status(400).json({ message: 'Tài khoản này không bị khóa và không có vi phạm nào' });
    }
    const so = await moKhoaQuyenGui(id, req.user._id, lyDo);
    await baoMoKhoa(id, lyDo);
    res.json({
      message: `Đã mở khóa cho ${user.full_name || user.username}` + (so ? ` (thu hồi ${so} vi phạm, lịch sử vẫn giữ)` : '')
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Thu hồi 1 vi phạm (Kiểm duyệt viên từ chối sai). POST /api/users/violations/:vid/revoke  Body: { reason }
exports.revokeViolation = async (req, res) => {
  try {
    const { vid } = req.params;
    const lyDo = String(req.body?.reason || '').trim().slice(0, 300);
    if (!mongoose.isValidObjectId(vid)) return res.status(400).json({ message: 'Mã vi phạm không hợp lệ' });
    if (lyDo.length < 5) return res.status(400).json({ message: 'Vui lòng nhập lý do thu hồi (ít nhất 5 ký tự)' });
    const v = await Violation.findById(vid);
    if (!v) return res.status(404).json({ message: 'Không tìm thấy vi phạm' });
    if (v.revoked) return res.status(400).json({ message: 'Vi phạm này đã được thu hồi trước đó' });
    const kq = await thuHoiViPham(v, req.user._id, lyDo);
    await baoThuHoiViPham(v.user_id, kq.strikes, kq.unlocked);
    res.json({
      message: 'Đã thu hồi vi phạm' + (kq.unlocked ? ', tài khoản được mở khóa quyền gửi báo cáo' : ''),
      strikes: kq.strikes,
      unlocked: kq.unlocked
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// Nhân viên hiện trường + khối lượng việc (Kiểm duyệt viên chọn người để giao). GET /api/users/field-officers
exports.getFieldOfficers = async (req, res) => {
  try {
    const nv = await User.find({ role: 'field_officer', is_locked: { $ne: true } })
      .select('username full_name avatar_url').lean();
    const viec = await Incident.find({ assignee: { $in: nv.map(u => u._id) }, status: { $in: ['in_progress', 'pending_verification'] } })
      .select('assignee status severity ai_severity approved_at auto_approved_at reviewed_at').lean();
    const xong = await Incident.aggregate([
      { $match: { status: 'resolved', resolved_via: 'verification', 'completion.by': { $in: nv.map(u => u._id) } } },
      { $group: { _id: '$completion.by', so: { $sum: 1 }, lanDau: { $sum: { $cond: [{ $eq: ['$return_count', 0] }, 1, 0] } } } }
    ]);
    const xongTheo = new Map(xong.map(x => [String(x._id), x]));
    const now = Date.now();
    res.json(nv.map(u => {
      const cua = viec.filter(i => String(i.assignee) === String(u._id));
      const x = xongTheo.get(String(u._id));
      return {
        id: u._id,
        name: u.full_name || u.username,
        username: u.username,
        avatar_url: u.avatar_url || '',
        in_progress: cua.filter(i => i.status === 'in_progress').length,
        pending_verification: cua.filter(i => i.status === 'pending_verification').length,
        overdue: cua.filter(i => daQuaHan(i, now)).length,
        completed: x?.so || 0,
        first_pass_rate: x?.so ? x.lanDau / x.so : null
      };
    }).sort((a, b) => a.in_progress - b.in_progress || b.completed - a.completed));
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

exports.LY_DO_TU_CHOI = LY_DO_TU_CHOI;
