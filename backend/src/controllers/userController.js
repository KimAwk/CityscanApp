const mongoose = require('mongoose');
const User = require('../models/User');
const Report = require('../models/Report'); // [PHIÊN 13D] thống kê báo cáo từng người

// DANH SÁCH TÀI KHOẢN (admin)
// [PHIÊN 13D] Kèm thống kê báo cáo của từng người để phát hiện tài khoản spam
exports.getUsers = async (req, res) => {
  try {
    const users = await User.find()
      .select('username full_name role created_at avatar_url is_locked locked_reason')
      .sort({ role: 1, created_at: -1 }) // admin lên đầu ('admin' < 'user')
      .lean();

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

// ĐỔI QUYỀN TÀI KHOẢN (admin)
// Body: { "role": "admin" } hoặc { "role": "user" }
exports.setRole = async (req, res) => {
  try {
    const { role } = req.body;
    const { id } = req.params;

    if (!['user', 'admin'].includes(role)) {
      return res.status(400).json({ message: 'Quyền không hợp lệ (chỉ user hoặc admin)' });
    }
    if (!mongoose.isValidObjectId(id)) {
      return res.status(400).json({ message: 'Mã tài khoản không hợp lệ' });
    }

    const user = await User.findById(id);
    if (!user) {
      return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    }

    // Không cho hạ quyền admin cuối cùng, tránh hệ thống không còn ai quản trị
    if (user.role === 'admin' && role === 'user') {
      const soAdmin = await User.countDocuments({ role: 'admin' });
      if (soAdmin <= 1) {
        return res.status(400).json({ message: 'Không thể hạ quyền admin cuối cùng' });
      }
    }

    user.role = role;
    await user.save();

    res.json({
      message: role === 'admin' ? 'Đã cấp quyền admin' : 'Đã chuyển về tài khoản thường',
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

    if (khoa && user.role === 'admin') {
      return res.status(400).json({ message: 'Hãy bỏ quyền admin trước khi khóa tài khoản này' });
    }
    if (khoa && lyDo.length < 5) {
      return res.status(400).json({ message: 'Vui lòng nhập lý do khóa (ít nhất 5 ký tự)' });
    }

    user.is_locked = khoa;
    user.locked_reason = khoa ? lyDo : '';
    user.locked_at = khoa ? new Date() : null;
    if (khoa) user.fcm_tokens = []; // không gửi thông báo đẩy tới máy của tài khoản bị khóa
    await user.save();

    res.json({ message: khoa ? 'Đã khóa tài khoản' : 'Đã mở khóa tài khoản' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
