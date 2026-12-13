const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');

// [PHIÊN 23] KHO ẢNH TRONG MONGODB (GridFS)
// Đưa backend lên máy chủ online (Render...) thì ổ đĩa của máy chủ bị xóa mỗi lần khởi động lại /
// cập nhật code, ảnh lưu ở thư mục uploads/ sẽ mất. Nên mỗi ảnh nhận được ngoài file trên ổ đĩa
// còn được chép vào MongoDB Atlas (cơ sở dữ liệu đang dùng), bucket "anh":
//   - Đường dẫn ảnh giữ nguyên dạng cũ: /uploads/abc.jpg, /uploads/avatars/x.jpg -> app không phải sửa
//   - Xem ảnh: tìm trên ổ đĩa trước (máy cũ vẫn chạy như trước), không có thì lấy từ MongoDB
//   - Backend chạy trên laptop hay trên mạng đều thấy cùng một kho ảnh
// Ảnh cũ chỉ có trên laptop: backend tự chép lên MongoDB mỗi lần khởi động (dongBoAnhCu),
// hoặc chạy tay  node src/chuyenAnhLenDb.js.
// Tắt (chỉ lưu ổ đĩa như trước): đặt LUU_ANH_DB=false trong .env

const TEN_BUCKET = 'anh';
const THU_MUC_UPLOADS = path.join(__dirname, '..', '..', 'uploads');
const BAT = () => String(process.env.LUU_ANH_DB ?? 'true').toLowerCase() !== 'false';

const LOAI_FILE = {
  '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png',
  '.webp': 'image/webp', '.gif': 'image/gif', '.heic': 'image/heic'
};
const loaiFile = (ten) => LOAI_FILE[path.extname(ten).toLowerCase()] || 'application/octet-stream';

const sanSang = () => mongoose.connection.readyState === 1;
const bucket = () => new mongoose.mongo.GridFSBucket(mongoose.connection.db, { bucketName: TEN_BUCKET });
const bangFile = () => mongoose.connection.db.collection(`${TEN_BUCKET}.files`);

// '/uploads/abc.jpg' -> 'abc.jpg'; '/uploads/avatars/x.jpg' -> 'avatars/x.jpg'
const tenTuUrl = (url) => String(url || '').replace(/^\/?uploads\//, '');

// Chép 1 file trên ổ đĩa vào MongoDB với tên lấy theo đường dẫn /uploads/...
async function luuAnh(duongDanFile, url) {
  if (!BAT()) return;
  const ten = tenTuUrl(url);
  if (!ten) return;
  await new Promise((xong, loi) => {
    fs.createReadStream(duongDanFile)
      .on('error', loi)
      .pipe(bucket().openUploadStream(ten, { metadata: { contentType: loaiFile(ten) } }))
      .on('error', loi)
      .on('finish', xong);
  });
}

// Chép các ảnh multer vừa nhận (req.files / [req.file]) theo đúng thứ tự đường dẫn đã lưu.
// Lỗi thì ghi log rồi cho qua: ảnh vẫn còn trên ổ đĩa, không làm hỏng việc gửi báo cáo
async function luuCacAnh(files, urls) {
  if (!BAT() || !files || !files.length) return;
  try {
    await Promise.all(files.map((f, i) => luuAnh(f.path, urls[i])));
  } catch (loi) {
    console.error('⚠️ Không chép được ảnh vào MongoDB:', loi.message);
  }
}

// Xóa ảnh (cả trên ổ đĩa lẫn trong MongoDB). Không thấy thì thôi
async function xoaAnh(url) {
  const ten = tenTuUrl(url);
  if (!ten || ten.includes('..')) return;
  try {
    const file = path.join(THU_MUC_UPLOADS, ten);
    if (fs.existsSync(file)) fs.unlinkSync(file);
  } catch (_) { /* file đang bị khóa: bỏ qua */ }
  if (!sanSang()) return;
  try {
    const ds = await bangFile().find({ filename: ten }, { projection: { _id: 1 } }).toArray();
    for (const f of ds) await bucket().delete(f._id);
  } catch (loi) {
    console.error('⚠️ Không xóa được ảnh trong MongoDB:', loi.message);
  }
}

// Middleware gắn sau express.static('uploads'): ổ đĩa không có file thì lấy từ MongoDB
async function phucVuAnh(req, res, next) {
  let ten;
  try {
    ten = decodeURIComponent(req.path.replace(/^\/+/, ''));
  } catch (_) {
    return res.status(400).end();
  }
  if (!ten || ten.includes('..')) return next();
  if (!sanSang()) return res.status(503).json({ message: 'Máy chủ đang khởi động, thử lại sau' });
  try {
    const file = await bangFile().findOne({ filename: ten }, { sort: { uploadDate: -1 } });
    if (!file) return res.status(404).json({ message: 'Không tìm thấy ảnh' });
    res.set('Content-Type', file.metadata?.contentType || loaiFile(ten));
    res.set('Content-Length', String(file.length));
    // Tên ảnh không bao giờ dùng lại cho ảnh khác nên cho điện thoại lưu đệm lâu
    res.set('Cache-Control', 'public, max-age=31536000, immutable');
    bucket().openDownloadStream(file._id)
      .on('error', () => res.destroy())
      .pipe(res);
  } catch (loi) {
    next(loi);
  }
}

// Ảnh đã có trong MongoDB chưa (dùng cho script chép ảnh cũ)
async function daCo(url) {
  return Boolean(await bangFile().findOne({ filename: tenTuUrl(url) }, { projection: { _id: 1 } }));
}

// Liệt kê mọi file trong thư mục uploads (kể cả thư mục con avatars)
const lietKeFile = (thuMuc) => fs.readdirSync(thuMuc, { withFileTypes: true }).flatMap(m => {
  const duongDan = path.join(thuMuc, m.name);
  return m.isDirectory() ? lietKeFile(duongDan) : [duongDan];
});

// TỰ CHÉP ẢNH CŨ: gọi lúc backend khởi động (chạy nền, không làm chậm server).
// Ảnh nào trong uploads/ chưa có trong MongoDB thì chép lên, có rồi thì bỏ qua.
// Trên máy chủ online thư mục uploads trống nên không làm gì
async function dongBoAnhCu() {
  if (!BAT() || !sanSang() || !fs.existsSync(THU_MUC_UPLOADS)) return { chep: 0 };
  const ds = lietKeFile(THU_MUC_UPLOADS);
  if (!ds.length) return { chep: 0 };
  const daCoSan = new Set(await bangFile().distinct('filename'));
  let chep = 0;
  for (const file of ds) {
    const ten = path.relative(THU_MUC_UPLOADS, file).split(path.sep).join('/');
    if (daCoSan.has(ten)) continue;
    try {
      await luuAnh(file, '/uploads/' + ten);
      chep++;
    } catch (loi) {
      console.error(`⚠️ Không chép được ảnh ${ten}:`, loi.message);
    }
  }
  if (chep) console.log(`🖼️ Đã tự chép ${chep} ảnh cũ từ thư mục uploads lên MongoDB`);
  return { chep };
}

module.exports = { luuAnh, luuCacAnh, xoaAnh, phucVuAnh, daCo, dongBoAnhCu, THU_MUC_UPLOADS };
