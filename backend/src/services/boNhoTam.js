// BỘ NHỚ TẠM: nhiều người cùng xem một dữ liệu thì chỉ tính 1 lần rồi dùng chung.
// Có người gửi / duyệt / sửa dữ liệu thì xóa ngay, nên người dùng vẫn thấy số liệu mới.
// Thay đổi do server tự làm (AI duyệt, nhắc quá hạn) hiện chậm nhất sau GIU_MS.
const GIU_MS = 10 * 1000;
const kho = new Map(); // khóa -> { ketQua: Promise, hetHan }

const dungChung = (khoa, tinh, giuMs = GIU_MS) => {
  const cu = kho.get(khoa);
  if (cu && cu.hetHan > Date.now()) return cu.ketQua;
  if (kho.size >= 500) kho.clear(); // không để tốn bộ nhớ

  const moi = { hetHan: Infinity }; // đang tính: người đến sau chờ chung, không tính lại
  moi.ketQua = Promise.resolve().then(tinh).then(
    kq => { moi.hetHan = Date.now() + giuMs; return kq; },
    loi => { if (kho.get(khoa) === moi) kho.delete(khoa); throw loi; }
  );
  kho.set(khoa, moi);
  return moi.ketQua;
};
exports.dungChung = dungChung;

// Server tự ghi dữ liệu sau khi đã trả lời (VD: tạo thông báo) thì gọi để người dùng thấy ngay
exports.xoaHet = () => kho.clear();

// Trả dữ liệu dùng chung: đổi sang chuỗi JSON 1 lần rồi gửi thẳng, không đổi lại cho từng người
exports.guiChung = async (res, khoa, tinh) => {
  const noiDung = await dungChung(khoa, async () => Buffer.from(JSON.stringify(await tinh())));
  res.set('Content-Type', 'application/json; charset=utf-8').send(noiDung);
};

// Gắn vào server.js: mọi yêu cầu ghi (POST, PUT, PATCH, DELETE) đều xóa bộ nhớ tạm
exports.xoaKhiGhi = (req, res, next) => {
  if (!['GET', 'HEAD', 'OPTIONS'].includes(req.method)) {
    const guiJson = res.json;
    res.json = function (duLieu) { kho.clear(); return guiJson.call(this, duLieu); };
    res.on('finish', () => kho.clear());
  }
  next();
};
