require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/database');

const app = express();

// Cho phép app gọi tới và đọc dữ liệu JSON
app.use(cors());
app.use(express.json());

// Kết nối database
connectDB();

// Route thử nghiệm
app.get('/', (req, res) => {
  res.json({ message: 'CityScan API đang chạy' });
});

// Khởi động server
const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 Server chạy tại http://localhost:${PORT}`);
});