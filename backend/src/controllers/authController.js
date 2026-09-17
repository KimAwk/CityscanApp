const User = require('../models/User');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

// Hàm tạo token từ id người dùng
const taoToken = (userId) => {
  return jwt.sign({ id: userId }, process.env.JWT_SECRET, {
    expiresIn: '30d'
  });
};

// ĐĂNG KÝ
exports.register = async (req, res) => {
  try {
    const { username, password, full_name } = req.body;

    // Kiểm tra đủ thông tin
    if (!username || !password || !full_name) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin' });
    }

    // Kiểm tra username đã tồn tại chưa
    const daTonTai = await User.findOne({ username });
    if (daTonTai) {
      return res.status(400).json({ message: 'Tên đăng nhập đã tồn tại' });
    }

    // Mã hóa mật khẩu
    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    // Tạo người dùng mới
    const user = await User.create({
      username,
      password: hashedPassword,
      full_name
    });

    // Trả về token + thông tin (không trả mật khẩu)
    res.status(201).json({
      token: taoToken(user._id),
      user: {
        id: user._id,
        username: user.username,
        full_name: user.full_name,
        role: user.role
      }
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐĂNG NHẬP
exports.login = async (req, res) => {
  try {
    const { username, password } = req.body;

    if (!username || !password) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin' });
    }

    // Tìm người dùng
    const user = await User.findOne({ username });
    if (!user) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    // So sánh mật khẩu
    const dungMatKhau = await bcrypt.compare(password, user.password);
    if (!dungMatKhau) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    res.json({
      token: taoToken(user._id),
      user: {
        id: user._id,
        username: user.username,
        full_name: user.full_name,
        role: user.role
      }
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};