const fs = require('fs');
const path = require('path');
const User = require('../models/User');

// GỬI THÔNG BÁO ĐẨY qua Firebase Cloud Messaging (FCM)
// Chưa cấu hình Firebase thì bỏ qua, app vẫn có thông báo trong app (Phiên 7A)

let messaging; // undefined = chưa khởi tạo, null = không dùng được

const layMessaging = () => {
  if (messaging !== undefined) return messaging;
  messaging = null;
  try {
    const duongDan = process.env.FIREBASE_SERVICE_ACCOUNT;
    if (!duongDan) {
      console.log('ℹ️ Chưa cấu hình FIREBASE_SERVICE_ACCOUNT trong .env: chỉ có thông báo trong app');
      return messaging;
    }
    const fileKhoa = path.resolve(__dirname, '../../', duongDan);
    if (!fs.existsSync(fileKhoa)) {
      console.warn(`⚠️ Không thấy file khóa Firebase: ${fileKhoa}`);
      return messaging;
    }
    // Cách viết theo mô-đun của firebase-admin (bản 10 trở lên)
    const { initializeApp, cert } = require('firebase-admin/app');
    const { getMessaging } = require('firebase-admin/messaging');
    initializeApp({ credential: cert(require(fileKhoa)) });
    messaging = getMessaging();
    console.log('✅ Firebase đã sẵn sàng, sẽ gửi thông báo đẩy');
  } catch (error) {
    console.error('Lỗi khởi tạo Firebase:', error.message);
  }
  return messaging;
};

// Mã lỗi nghĩa là token không còn dùng được (gỡ app, xóa dữ liệu app...)
const LOI_TOKEN_HONG = [
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-argument'
];

// Gửi 1 thông báo tới nhiều thiết bị. Lỗi chỉ ghi log, không làm hỏng việc khác
exports.guiDay = async (tokens, { title, body, data = {} }) => {
  const fcm = layMessaging();
  if (!fcm || !tokens || tokens.length === 0) return 0;

  try {
    const kq = await fcm.sendEachForMulticast({
      tokens,
      notification: { title, body },
      data, // FCM chỉ nhận giá trị dạng chuỗi
      android: { priority: 'high' }
    });

    // Dọn token hỏng để lần sau không gửi vào chỗ chết nữa
    const tokenHong = [];
    kq.responses.forEach((r, i) => {
      if (!r.success && LOI_TOKEN_HONG.includes(r.error?.code)) tokenHong.push(tokens[i]);
    });
    if (tokenHong.length > 0) {
      await User.updateMany(
        { fcm_tokens: { $in: tokenHong } },
        { $pull: { fcm_tokens: { $in: tokenHong } } }
      );
    }
    return kq.successCount;
  } catch (error) {
    console.error('Lỗi gửi thông báo đẩy:', error.message);
    return 0;
  }
};

// Gọi lúc khởi động server để biết ngay Firebase đã cấu hình đúng chưa
exports.khoiDong = layMessaging;