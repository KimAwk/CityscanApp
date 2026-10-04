// Tạo / nâng quyền admin mặc định cho tài khoản KimAnh
//
// Cách chạy (trong thư mục backend):
//   npm run seed:admin
//     -> Nếu tài khoản KimAnh đã có: nâng lên admin (giữ nguyên mật khẩu cũ)
//   npm run seed:admin -- <matkhau>
//     -> Nếu tài khoản KimAnh chưa có: tạo mới với mật khẩu này (ít nhất 6 ký tự)
//
// Có thể chạy lại nhiều lần, không tạo trùng.
require('dotenv').config();
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const User = require('./models/User');

const ADMIN_USERNAME = 'KimAnh';
const ADMIN_FULL_NAME = 'Võ Kim Anh';

const seed = async () => {
  try {
    await mongoose.connect(process.env.MONGODB_URI);
    console.log('Đã kết nối database');

    // Tìm không phân biệt hoa thường để bắt cả trường hợp đã đăng ký "kimanh"
    let user = await User.findOne({
      username: { $regex: `^${ADMIN_USERNAME}$`, $options: 'i' }
    });

    if (user) {
      if (user.role === 'admin') {
        console.log(`✅ "${user.username}" đã là admin, không cần đổi`);
      } else {
        user.role = 'admin';
        await user.save();
        console.log(`✅ Đã nâng "${user.username}" lên admin`);
      }
    } else {
      const password = process.argv[2] || process.env.ADMIN_PASSWORD;
      if (!password || password.length < 6) {
        console.error(`❌ Chưa có tài khoản ${ADMIN_USERNAME}. Chạy lại kèm mật khẩu (>= 6 ký tự):`);
        console.error('   npm run seed:admin -- <matkhau>');
        process.exit(1);
      }

      const salt = await bcrypt.genSalt(10);
      user = await User.create({
        username: ADMIN_USERNAME,
        password: await bcrypt.hash(password, salt),
        full_name: ADMIN_FULL_NAME,
        role: 'admin'
      });
      console.log(`✅ Đã tạo tài khoản admin "${ADMIN_USERNAME}"`);
    }

    await mongoose.disconnect();
    process.exit(0);
  } catch (error) {
    console.error('Lỗi:', error.message);
    process.exit(1);
  }
};

seed();
