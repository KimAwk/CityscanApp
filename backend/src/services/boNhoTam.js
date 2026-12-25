// BỘ NHỚ TẠM: nhiều người cùng xem một dữ liệu thì chỉ tính 1 lần rồi dùng chung.
// Có người gửi / duyệt / sửa dữ liệu thì xóa ngay, nên người dùng vẫn thấy số liệu mới.
// Thay đổi do server tự làm (AI duyệt, nhắc quá hạn) hiện chậm nhất sau GIU_MS.
const GIU_MS = 10 * 1000;
const kho = new Map(); // khóa -> { ketQua: Promise, hetHan }

exports.dungChung = (khoa, tinh) => {
  const cu = kho.get(khoa);
  if (cu && cu.hetHan > Date.now()) return cu.ketQua;
  if (kho.size >= 50) kho.clear(); // không để tốn bộ nhớ

  const moi = { hetHan: Infinity }; // đang tính: người đến sau chờ chung, không tính lại
  moi.ketQua = Promise.resolve().then(tinh).then(
    kq => { moi.hetHan = Date.now() + GIU_MS; return kq; },
    loi => { if (kho.get(khoa) === moi) kho.delete(khoa); throw loi; }
  );
  kho.set(khoa, moi);
  return moi.ketQua;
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
