const mongoose = require('mongoose');
const User = require('../models/User');

// DANH SÁCH TÀI KHOẢN (admin)
exports.getUsers = async (req, res) => {
  try {
    const users = await User.find()
      .select('username full_name role created_at')
      .sort({ role: 1, created_at: -1 }); // admin lên đầu ('admin' < 'user')

    res.json(users);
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
