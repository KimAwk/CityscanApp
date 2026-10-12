const jwt = require('jsonwebtoken');
const User = require('../models/User');

// Kiểm tra token đăng nhập. Gắn người dùng (lấy mới từ DB) vào req.user
// Lấy từ DB mỗi lần để khi admin đổi quyền thì có hiệu lực ngay, không phải chờ token hết hạn
exports.verifyToken = async (req, res, next) => {
  try {
    const header = req.headers.authorization || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;

    if (!token) {
      return res.status(401).json({ message: 'Vui lòng đăng nhập' });
    }

    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const user = await User.findById(decoded.id).select('-password');

    if (!user) {
      return res.status(401).json({ message: 'Tài khoản không tồn tại' });
    }

    // [PHIÊN 13D] Bị khóa trong lúc đang dùng: chặn MỌI API ngay lập tức.
    // Vì user được lấy mới từ DB mỗi lần (xem chú thích trên) nên khóa có hiệu lực tức thì,
    // không cần chờ token hết hạn
    if (user.is_locked) {
      return res.status(403).json({
        code: 'ACCOUNT_LOCKED',
        message: `Tài khoản đã bị khóa${user.locked_reason ? `: ${user.locked_reason}` : ''}`
      });
    }

    req.user = user;
    next();
  } catch (error) {
    return res.status(401).json({ message: 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn' });
  }
};

// Chỉ cho admin đi tiếp. Luôn đặt SAU verifyToken
exports.requireAdmin = (req, res, next) => {
  if (!req.user || req.user.role !== 'admin') {
    return res.status(403).json({ message: 'Chỉ admin mới có quyền thực hiện' });
  }
  next();
};
