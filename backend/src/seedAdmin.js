// [PHIÊN 14] ĐẶT QUYỀN MẶC ĐỊNH CHO NHÓM
// [PHIÊN 21] 4 vai trò:
//   KimAnh    -> Ban quản lý (manager): Dashboard điều hành, tài khoản, vi phạm
//   QuangDieu -> Kiểm duyệt viên (moderator): duyệt báo cáo, nghiệm thu, điều phối
//   nhanvien1, nhanvien2 -> Nhân viên hiện trường (field_officer): nhận việc, sửa, gửi ảnh nghiệm thu
//
// Cách chạy (trong thư mục backend):
//   npm run seed:admin
//   npm run seed:admin -- <matkhau>
//     -> Chỉ cần mật khẩu khi CHƯA có tài khoản KimAnh / nhanvien1 / nhanvien2:
//        script tạo mới các tài khoản còn thiếu với mật khẩu này
//
// Tài khoản QuangDieu phải tự đăng ký trên app trước, script không tạo hộ.
// Tìm tên đăng nhập không phân biệt hoa thường. Chạy lại nhiều lần không sao.
require('dotenv').config();
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const User = require('./models/User');
const { ROLE_NAMES } = require('./config/roles');

const DANH_SACH = [
  { username: 'KimAnh', full_name: 'Võ Kim Anh', role: 'manager', taoNeuChuaCo: true },
  { username: 'QuangDieu', full_name: 'Trần Quang Diệu', role: 'moderator', taoNeuChuaCo: false },
  { username: 'nhanvien1', full_name: 'Nguyễn Văn Hùng', role: 'field_officer', taoNeuChuaCo: true },
  { username: 'nhanvien2', full_name: 'Lê Thị Mai', role: 'field_officer', taoNeuChuaCo: true }
];

// Tên đăng nhập chỉ có chữ, số, _ và . -> thoát dấu . để regex hiểu là dấu chấm thật
const timTheoTen = (username) =>
  User.findOne({ username: { $regex: `^${username.replace(/\./g, '\\.')}$`, $options: 'i' } });

const datQuyen = async ({ username, full_name, role, taoNeuChuaCo }) => {
  let user = await timTheoTen(username);

  if (user) {
    if (user.role === role) {
      console.log(`✅ "${user.username}" đã là ${ROLE_NAMES[role]}, không cần đổi`);
      return;
    }
    const cu = ROLE_NAMES[user.role] || user.role;
    user.role = role;
    user.is_locked = false; // nhân sự không được ở trạng thái khóa
    user.report_locked = false;
    await user.save();
    console.log(`✅ "${user.username}": ${cu} -> ${ROLE_NAMES[role]}`);
    return;
  }

  if (!taoNeuChuaCo) {
    console.warn(`⚠️  Chưa có tài khoản "${username}". Hãy đăng ký trên app rồi chạy lại lệnh này`);
    return;
  }

  const password = process.argv[2] || process.env.ADMIN_PASSWORD;
  if (!password || password.length < 6) {
    console.error(`❌ Chưa có tài khoản ${username}. Chạy lại kèm mật khẩu (>= 6 ký tự):`);
    console.error('   npm run seed:admin -- <matkhau>');
    return;
  }
  const salt = await bcrypt.genSalt(10);
  user = await User.create({
    username,
    password: await bcrypt.hash(password, salt),
    full_name,
    role
  });
  console.log(`✅ Đã tạo tài khoản "${username}" với quyền ${ROLE_NAMES[role]}`);
};

const seed = async () => {
  try {
    await mongoose.connect(process.env.MONGODB_URI);
    console.log('Đã kết nối database');

    for (const tk of DANH_SACH) {
      await datQuyen(tk);
    }

    await mongoose.disconnect();
    process.exit(0);
  } catch (error) {
    console.error('Lỗi:', error.message);
    process.exit(1);
  }
};

seed();
