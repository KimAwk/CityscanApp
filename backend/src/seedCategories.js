require('dotenv').config();
const mongoose = require('mongoose');
const Category = require('./models/Category');

// [PHIÊN 14D] Lấy từ danh mục dùng chung: ổ gà, sụt lún, cây đổ, nứt đường
const { LOAI, TEN_LOAI, UU_TIEN_MAC_DINH } = require('./config/categories');
const categories = LOAI.map(code => ({
  code,
  name_vi: TEN_LOAI[code],
  default_priority: UU_TIEN_MAC_DINH[code]
}));

const seed = async () => {
  try {
    await mongoose.connect(process.env.MONGODB_URI);
    console.log('Đã kết nối database');

    await Category.deleteMany({}); // xóa cũ để tránh trùng
    await Category.insertMany(categories);
    console.log('✅ Đã thêm các loại vấn đề');

    process.exit(0);
  } catch (error) {
    console.error('Lỗi:', error.message);
    process.exit(1);
  }
};

seed();