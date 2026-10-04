const multer = require('multer');
const path = require('path');
const fs = require('fs');

// Tự tạo thư mục uploads nếu chưa có (vd: máy vừa clone repo, uploads không nằm trong Git)
fs.mkdirSync('uploads', { recursive: true });

// Nơi lưu ảnh và cách đặt tên
const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, 'uploads/');
  },
  filename: (req, file, cb) => {
    // Đặt tên duy nhất: thời gian + tên gốc
    const uniqueName = Date.now() + '-' + Math.round(Math.random() * 1e9) + path.extname(file.originalname);
    cb(null, uniqueName);
  }
});

// Chỉ cho phép file ảnh
const fileFilter = (req, file, cb) => {
  if (file.mimetype.startsWith('image/')) {
    cb(null, true);
  } else {
    const err = new Error('Chỉ chấp nhận file ảnh');
    err.status = 400; // lỗi do người gửi, không phải lỗi server
    cb(err, false);
  }
};

const upload = multer({
  storage,
  fileFilter,
  limits: { fileSize: 5 * 1024 * 1024 } // tối đa 5MB mỗi ảnh
});

module.exports = upload;