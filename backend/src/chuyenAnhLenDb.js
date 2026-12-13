// [PHIÊN 23] CHÉP ẢNH CŨ TRÊN LAPTOP LÊN MONGODB (chạy 1 lần trước khi dùng máy chủ online)
// Ảnh gửi trước khi có kho ảnh trong MongoDB chỉ nằm ở backend/uploads trên laptop, máy chủ online
// không thấy. Script chép toàn bộ ảnh trong uploads/ (kể cả uploads/avatars) vào MongoDB,
// ảnh đã có thì bỏ qua nên chạy lại bao nhiêu lần cũng được.
//   cd backend
//   node src/chuyenAnhLenDb.js
require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const { luuAnh, daCo, THU_MUC_UPLOADS } = require('./services/khoAnh');

const lietKe = (thuMuc) => fs.readdirSync(thuMuc, { withFileTypes: true }).flatMap(m => {
  const duongDan = path.join(thuMuc, m.name);
  return m.isDirectory() ? lietKe(duongDan) : [duongDan];
});

(async () => {
  if (!fs.existsSync(THU_MUC_UPLOADS)) {
    console.log('Không có thư mục uploads, không có ảnh nào để chép');
    return;
  }
  await mongoose.connect(process.env.MONGODB_URI);
  const ds = lietKe(THU_MUC_UPLOADS);
  let chep = 0;
  let boQua = 0;
  for (const file of ds) {
    const url = '/uploads/' + path.relative(THU_MUC_UPLOADS, file).split(path.sep).join('/');
    if (await daCo(url)) { boQua++; continue; }
    await luuAnh(file, url);
    chep++;
    if (chep % 20 === 0) console.log(`  đã chép ${chep} ảnh...`);
  }
  console.log(`✅ Xong: chép ${chep} ảnh, ${boQua} ảnh đã có sẵn trong MongoDB`);
  await mongoose.disconnect();
})().catch(async (loi) => {
  console.error('❌ Lỗi:', loi.message);
  await mongoose.disconnect();
  process.exit(1);
});
