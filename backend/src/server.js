require('dotenv').config();
const express = require('express');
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

app.use('/uploads', express.static('uploads'));

// [PHIÊN 16] Kết nối xong thì tự dọn dữ liệu của loại sự cố đã bỏ (Ngập nước, Khác...),
// để các loại đó không bao giờ hiện lại trên app. Không còn gì để dọn thì không làm gì
connectDB().then(async () => {
  try {
    const kq = await require('./services/categoryCleanup').donDuLieuLoaiCu({ xacNhan: true });
    if (kq.da_xoa) {
      console.log(`🧹 Đã xóa dữ liệu loại sự cố đã bỏ: ${kq.su_co_da_xoa} sự cố, ${kq.bao_cao} báo cáo, ` +
        `${kq.thong_bao} thông báo, ${kq.anh} ảnh`);
    }
  } catch (loi) {
    console.error('Lỗi dọn dữ liệu loại sự cố đã bỏ:', loi.message);
  }
});

// Route thử nghiệm
app.get('/', (req, res) => {
  res.json({ message: 'CityScan API đang chạy' });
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
require('./services/pushService').khoiDong(); // [PHIÊN 7B] kiểm tra Firebase khi khởi động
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
