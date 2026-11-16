const User = require('../models/User');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

// Hàm tạo token từ id người dùng
const taoToken = (userId) => {
  return jwt.sign({ id: userId }, process.env.JWT_SECRET, {
    expiresIn: '30d'
  });
};

// Thông tin người dùng trả về cho app (không bao giờ trả mật khẩu)
// [PHIÊN 21] role luôn là tên mới (citizen / moderator / field_officer / manager)
//            + trạng thái khóa quyền gửi báo cáo để app hiện thông báo ngay khi mở
const { chuanHoaRole } = require('../config/roles');
const { SO_LAN_KHOA } = require('../config/violations');
const thongTinUser = (user) => ({
  id: user._id,
  username: user.username,
  full_name: user.full_name,
  role: chuanHoaRole(user.role),
  report_locked: user.report_locked === true,
  report_locked_reason: user.report_locked_reason || '',
  strikes: user.reject_strikes || 0,
  strike_limit: SO_LAN_KHOA
});

// ĐĂNG KÝ
exports.register = async (req, res) => {
  try {
    const username = (req.body.username || '').trim();
    const password = req.body.password || '';
    const full_name = (req.body.full_name || '').trim();

    // Kiểm tra đủ thông tin
    if (!username || !password || !full_name) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin' });
    }
    if (!/^[a-zA-Z0-9_.]{3,30}$/.test(username)) {
      return res.status(400).json({
        message: 'Tên đăng nhập 3-30 ký tự, chỉ gồm chữ không dấu, số, dấu _ hoặc .'
      });
    }
    if (password.length < 6) {
      return res.status(400).json({ message: 'Mật khẩu phải có ít nhất 6 ký tự' });
    }

    // Kiểm tra username đã tồn tại chưa
    const daTonTai = await User.findOne({ username });
    if (daTonTai) {
      return res.status(400).json({ message: 'Tên đăng nhập đã tồn tại' });
    }

    // Mã hóa mật khẩu
    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    // Tạo người dùng mới. Role luôn là 'citizen' (Người dân), KHÔNG lấy role từ request
    const user = await User.create({
      username,
      password: hashedPassword,
      full_name,
      role: 'citizen'
    });

    res.status(201).json({
      token: taoToken(user._id),
      user: thongTinUser(user)
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐĂNG NHẬP
exports.login = async (req, res) => {
  try {
    const username = (req.body.username || '').trim();
    const password = req.body.password || '';

    if (!username || !password) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin' });
    }

    const user = await User.findOne({ username });
    if (!user) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    const dungMatKhau = await bcrypt.compare(password, user.password);
    if (!dungMatKhau) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    // [PHIÊN 13D] Tài khoản bị khóa thì không cho đăng nhập.
    // Kiểm tra SAU mật khẩu: người lạ đoán tên đăng nhập không biết được tài khoản nào bị khóa
    if (user.is_locked) {
      return res.status(403).json({
        code: 'ACCOUNT_LOCKED',
        message: `Tài khoản đã bị khóa${user.locked_reason ? `: ${user.locked_reason}` : ''}`
      });
    }

    res.json({
      token: taoToken(user._id),
      user: thongTinUser(user)
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LẤY THÔNG TIN TÀI KHOẢN ĐANG ĐĂNG NHẬP
// App gọi khi mở lại để kiểm tra token còn hạn và lấy role mới nhất
exports.me = async (req, res) => {
  res.json({ user: thongTinUser(req.user) });
};
