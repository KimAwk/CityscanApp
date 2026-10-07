require('dotenv').config();
const mongoose = require('mongoose');
const User = require('./models/User');
const { taoThongBao } = require('./services/notificationService');

// GỬI THỬ 1 THÔNG BÁO cho 1 tài khoản: node src/testPush.js <tên đăng nhập>
const chay = async () => {
  const username = process.argv[2];
  if (!username) {
    console.error('Cách dùng: node src/testPush.js <tên đăng nhập>');
    process.exit(1);
  }

  await mongoose.connect(process.env.MONGODB_URI);
  const user = await User.findOne({ username });
  if (!user) {
    console.error(`❌ Không có tài khoản "${username}"`);
    process.exit(1);
  }
  console.log(`Tài khoản ${username} có ${user.fcm_tokens?.length || 0} thiết bị đăng ký nhận thông báo đẩy`);

  await taoThongBao([user._id], {
    type: 'danger_nearby',
    title: '🔔 Thông báo thử CityScan',
    body: 'Thấy dòng này trên màn hình khóa nghĩa là thông báo đẩy đã chạy đúng.'
  });
  console.log('✅ Đã gửi. Xem trên emulator.');

  await mongoose.disconnect();
  process.exit(0);
};

chay().catch(e => { console.error('Lỗi:', e.message); process.exit(1); });