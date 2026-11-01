const mongoose = require('mongoose');
const User = require('../models/User');
const Report = require('../models/Report'); // [PHIÊN 13D] thống kê báo cáo từng người
const { ROLES, ROLE_RANK, ROLE_NAMES, laNhanSu } = require('../config/roles'); // [PHIÊN 14]

// DANH SÁCH TÀI KHOẢN (admin)
// [PHIÊN 13D] Kèm thống kê báo cáo của từng người để phát hiện tài khoản spam
exports.getUsers = async (req, res) => {
  try {
    const users = await User.find()
      .select('username full_name role created_at avatar_url is_locked locked_reason reject_strikes')
      .sort({ created_at: -1 })
      .lean();
    // [PHIÊN 14] Quyền cao lên đầu: Ban quản lý -> Quản trị viên -> Người dùng
    users.sort((a, b) => (ROLE_RANK[b.role] || 0) - (ROLE_RANK[a.role] || 0));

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
// Body: { "role": "user" } | { "role": "admin" } | { "role": "manager" }
// [PHIÊN 14] Quy tắc phân quyền 3 cấp:
//  - Quản trị viên: chỉ đổi qua lại Người dùng <-> Quản trị viên,
//    KHÔNG cấp quyền Ban quản lý và KHÔNG đụng tới tài khoản Ban quản lý
//  - Ban quản lý: đổi được mọi quyền
//  - Hệ thống luôn còn ít nhất 1 Ban quản lý (nếu đã có) và 1 nhân sự quản trị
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

    const user = await User.findById(id);
    if (!user) {
      return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    }

    const nguoiDoiLaBQL = req.user.role === 'manager';
    if (!nguoiDoiLaBQL && (role === 'manager' || user.role === 'manager')) {
      return res.status(403).json({ message: 'Chỉ Ban quản lý mới thay đổi được quyền Ban quản lý' });
    }
    if (user.role === role) {
      return res.status(400).json({ message: `Tài khoản đã có quyền ${ROLE_NAMES[role]}` });
    }
    if (user.is_locked && laNhanSu(role)) {
      return res.status(400).json({ message: 'Hãy mở khóa tài khoản trước khi cấp quyền quản trị' });
    }

    // Không hạ quyền Ban quản lý cuối cùng
    if (user.role === 'manager') {
      const soBQL = await User.countDocuments({ role: 'manager' });
      if (soBQL <= 1) {
        return res.status(400).json({ message: 'Không thể hạ quyền Ban quản lý cuối cùng' });
      }
    }
    // Không để hệ thống không còn ai quản trị
    if (laNhanSu(user.role) && !laNhanSu(role)) {
      const soNhanSu = await User.countDocuments({ role: { $in: ['admin', 'manager'] } });
      if (soNhanSu <= 1) {
        return res.status(400).json({ message: 'Không thể hạ quyền quản trị viên cuối cùng' });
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

    // [PHIÊN 14] Không khóa nhân sự quản trị (admin, Ban quản lý): phải hạ quyền trước
    if (khoa && laNhanSu(user.role)) {
      return res.status(400).json({ message: 'Hãy bỏ quyền quản trị trước khi khóa tài khoản này' });
    }
    if (khoa && lyDo.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do khóa (ít nhất 5 ký tự)' });
    }

    user.is_locked = khoa;
    user.locked_reason = khoa ? lyDo : '';
    user.locked_at = khoa ? new Date() : null;
    if (!khoa) user.reject_strikes = 0; // [PHIÊN 14B] mở khóa = cho làm lại, đếm vi phạm từ 0
    if (khoa) user.fcm_tokens = []; // không gửi thông báo đẩy tới máy của tài khoản bị khóa
    await user.save();

    res.json({ message: khoa ? 'Đã khóa tài khoản' : 'Đã mở khóa tài khoản' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
