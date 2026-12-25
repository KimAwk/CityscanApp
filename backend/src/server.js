require('dotenv').config();
const express = require('express');
const path = require('path');
const cors = require('cors');
const connectDB = require('./config/database');
const authRoutes = require('./routes/authRoutes');
const categoryRoutes = require('./routes/categoryRoutes');
const reportRoutes = require('./routes/reportRoutes');
const incidentRoutes = require('./routes/incidentRoutes');
const userRoutes = require('./routes/userRoutes');
const notificationRoutes = require('./routes/notificationRoutes');


// Thiếu JWT_SECRET thì token ký/kiểm tra sai hết, dừng luôn cho dễ phát hiện
if (!process.env.JWT_SECRET) {
  console.error('❌ Thiếu JWT_SECRET trong file .env');
  process.exit(1);
}

const app = express();

app.use(cors());
app.use(express.json());
app.use(require('./services/boNhoTam').xoaKhiGhi); // xóa bộ nhớ tạm khi có người ghi dữ liệu

// [PHIÊN 23] Ảnh: tìm trên ổ đĩa trước, không có thì lấy trong MongoDB (services/khoAnh.js).
// Máy chủ online xóa ổ đĩa mỗi lần khởi động lại nên ảnh phải nằm trong cơ sở dữ liệu
app.use('/uploads', express.static('uploads'), require('./services/khoAnh').phucVuAnh);

// [PHIÊN 16] Kết nối xong thì tự dọn dữ liệu của loại sự cố đã bỏ (Ngập nước, Khác...),
// để các loại đó không bao giờ hiện lại trên app. Không còn gì để dọn thì không làm gì
connectDB().then(async () => {
  // [PHIÊN 23] Tự chép ảnh cũ (chỉ có trên laptop) lên MongoDB, chạy nền
  require('./services/khoAnh').dongBoAnhCu().catch(loi => console.error('Lỗi tự chép ảnh cũ:', loi.message));
  try {
    const kq = await require('./services/categoryCleanup').donDuLieuLoaiCu({ xacNhan: true });
    // [PHIÊN 20] Đổi mã cũ (landslide -> land_subsidence, crack -> road_crack): giữ nguyên dữ liệu
    if (kq.da_xoa && kq.doi_ma) {
      console.log(`🔁 Đã đổi ${kq.doi_ma} bản ghi sang mã loại mới (sụt lún: land_subsidence, nứt đường: road_crack)`);
    }
    if (kq.da_xoa && (kq.su_co_da_xoa || kq.bao_cao || kq.thong_bao)) {
      console.log(`🧹 Đã xóa dữ liệu loại sự cố đã bỏ: ${kq.su_co_da_xoa} sự cố, ${kq.bao_cao} báo cáo, ` +
        `${kq.thong_bao} thông báo, ${kq.anh} ảnh`);
    }
  } catch (loi) {
    console.error('Lỗi dọn dữ liệu loại sự cố đã bỏ:', loi.message);
  }
  // [PHIÊN 21] Đổi dữ liệu cũ sang luồng 4 vai trò (user -> citizen, admin -> moderator, ...)
  try {
    const kq = await require('./services/roleMigration').chuyenDuLieuPhien21();
    if (kq.role || kq.chuyen_khoa || kq.vi_pham_cu || kq.moc_duyet) {
      console.log(`👥 Đổi sang 4 vai trò: ${kq.role} tài khoản đổi tên vai trò, ${kq.chuyen_khoa} tài khoản ` +
        `chuyển sang khóa quyền gửi báo cáo, ${kq.vi_pham_cu} vi phạm cũ, ${kq.moc_duyet} sự cố có mốc hạn xử lý`);
    }
  } catch (loi) {
    console.error('Lỗi đổi dữ liệu 4 vai trò:', loi.message);
  }
});

// [PHIÊN 27] TRANG QUẢN TRỊ WEB (Kiểm duyệt viên, Ban quản lý): bản Flutter Web build sẵn,
// nằm ở backend/public/admin, mở tại /admin/. Cùng thư mục này còn được Render Static Site
// "cityscan" phục vụ ở https://cityscan.onrender.com/admin/ (xem backend/public/index.html)
const thuMucWeb = path.join(__dirname, '..', 'public', 'admin');
app.use('/admin', express.static(thuMucWeb, {
  setHeaders(res, duongDan) {
    // Trang chính và file khởi động luôn hỏi lại server để thấy ngay bản mới sau mỗi lần deploy
    if (/(index\.html|flutter_bootstrap\.js|flutter_service_worker\.js|version\.json)$/.test(duongDan)) {
      res.setHeader('Cache-Control', 'no-cache');
    }
  }
}));
app.get(['/quan-tri', '/web', '/web/'], (req, res) => res.redirect('/admin/'));

// Route thử nghiệm
app.get('/', (req, res) => {
  // [PHIÊN 23] thong_bao_day: máy chủ đã đọc được khóa Firebase, gửi được thông báo đẩy chưa
  res.json({
    message: 'CityScan API đang chạy',
    thong_bao_day: !!require('./services/pushService').khoiDong()
  });
});

// Các route
app.use('/api/auth', authRoutes);
app.use('/api/categories', categoryRoutes);
app.use('/api/reports', reportRoutes);
app.use('/api/incidents', incidentRoutes);
app.use('/api/users', userRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/profile', require('./routes/profileRoutes')); // [PHIÊN 9] hồ sơ người dùng
app.use('/api/dashboard', require('./routes/dashboardRoutes')); // [PHIÊN 14] Dashboard Ban quản lý
app.use('/api/report-sessions', require('./routes/reportSessionRoutes')); // [PHIÊN 14B] tiến độ gửi phản ánh
app.use('/api/assistant', require('./routes/assistantRoutes')); // [PHIÊN 14E] trợ lý điều hành AI (Gemini)
app.use('/api/tasks', require('./routes/taskRoutes')); // [PHIÊN 21] việc của Nhân viên hiện trường
app.use('/api/appeals', require('./routes/appealRoutes')); // [PHIÊN 25] yêu cầu kiểm tra lại khi bị khóa
require('./services/pushService').khoiDong(); // [PHIÊN 7B] kiểm tra Firebase khi khởi động
require('./services/overdueService').khoiDong(); // [PHIÊN 21] nhắc Ban quản lý sự cố quá hạn xử lý
require('./services/strikeService').khoiDongLamMoiThang(); // [PHIÊN 25] vi phạm đếm lại từ 0 mỗi tháng
// [PHIÊN 14D] Đã bỏ loại Ngập nước nên không còn hẹn giờ cho sự cố ngập tự hết hạn (expiryService)

// Bắt lỗi chung (vd: ảnh quá 5MB, không phải file ảnh) để trả JSON thay vì trang lỗi HTML
app.use((err, req, res, next) => {
  console.error('Lỗi:', err.message);
  const status = err.name === 'MulterError' ? 400 : (err.status || 500);
  res.status(status).json({ message: err.message || 'Lỗi server' });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 Server chạy tại http://localhost:${PORT}`);
});
