// [PHIÊN 28] ẢNH TẢI LÊN TRƯỚC, đang chờ người dân bấm Gửi
// Mỗi người chỉ giữ 1 ảnh (chọn ảnh khác thì xóa ảnh cũ). Quá 30 phút không gửi thì tự xóa.
// Giữ trong bộ nhớ server: server khởi động lại thì mã mất, app tự gửi lại kèm ảnh như trước
const crypto = require('crypto');
const fs = require('fs');

const HAN_MS = 30 * 60 * 1000;
const SO_LAN_TOI_DA = 30; // số lần tải ảnh tối đa của 1 người trong 30 phút
const kho = new Map(); // userId -> { ma, file, hash, luc }
const dem = new Map(); // userId -> [thời điểm các lần tải]

const xoaFile = (file) => fs.unlink(file.path, () => {});

// Cất ảnh, trả về mã ảnh. Tải quá nhiều lần thì trả null
exports.cat = (userId, file, hash) => {
  const id = String(userId);
  const luc = Date.now();
  const cacLan = (dem.get(id) || []).filter(t => luc - t < HAN_MS);
  if (cacLan.length >= SO_LAN_TOI_DA) return null;
  dem.set(id, [...cacLan, luc]);

  const cu = kho.get(id);
  if (cu) xoaFile(cu.file);
  const ma = crypto.randomUUID();
  kho.set(id, { ma, file, hash, luc });
  return ma;
};

// Lấy ảnh ra để tạo báo cáo (chỉ dùng được 1 lần, phải đúng người đã tải lên). Không có thì trả null
exports.lay = (ma, userId) => {
  const id = String(userId);
  const anh = kho.get(id);
  if (!anh || anh.ma !== String(ma) || Date.now() - anh.luc > HAN_MS) return null;
  kho.delete(id);
  return anh;
};

// Dọn ảnh hết hạn mỗi 5 phút
setInterval(() => {
  const luc = Date.now();
  for (const [id, anh] of kho) {
    if (luc - anh.luc > HAN_MS) { xoaFile(anh.file); kho.delete(id); }
  }
  for (const [id, cacLan] of dem) {
    if (cacLan.every(t => luc - t >= HAN_MS)) dem.delete(id);
  }
}, 5 * 60 * 1000).unref();
