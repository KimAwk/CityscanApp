require('dotenv').config();
const mongoose = require('mongoose');
const Category = require('./models/Category');

const categories = [
  { code: 'pothole', name_vi: 'Ổ gà', default_priority: 3 },
  { code: 'flood', name_vi: 'Ngập nước', default_priority: 4 },
  { code: 'landslide', name_vi: 'Sụt lở', default_priority: 5 },
  { code: 'fallen_tree', name_vi: 'Cây đổ', default_priority: 4 },
  { code: 'other', name_vi: 'Khác', default_priority: 1 }
];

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