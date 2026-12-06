const Incident = require('../models/Incident');
const { hanXuLy, daQuaHan } = require('../config/incidentFlow');
const { LOAI } = require('../config/categories');
const { baoQuaHan } = require('./notificationService');

// [PHIÊN 21] NHẮC QUÁ HẠN XỬ LÝ
// 15 phút / lần: sự cố chờ nhận việc hoặc đang xử lý mà đã quá hạn theo mức độ
// (Nguy hiểm 24 giờ, Cao 3 ngày, Trung bình 5 ngày, Thấp 7 ngày) -> báo Kiểm duyệt viên (và nhân viên đang giữ).
// Mỗi sự cố chỉ báo 1 lần; thu hồi / giao lại thì đếm lại từ đầu (overdue_notified_at = null)
const CHU_KY = 15 * 60 * 1000;

const kiemTraQuaHan = async (now = Date.now()) => {
  const ds = await Incident.find({
    status: { $in: ['approved', 'in_progress'] },
    category_code: { $in: LOAI },
    overdue_notified_at: null
  });
  let soBao = 0;
  for (const suCo of ds) {
    if (!daQuaHan(suCo, now)) continue;
    // Có điều kiện: 2 tiến trình chạy cùng lúc cũng chỉ báo 1 lần
    const daDanh = await Incident.findOneAndUpdate(
      { _id: suCo._id, overdue_notified_at: null },
      {
        $set: { overdue_notified_at: new Date(now) },
        $push: { history: { action: 'overdue', by: null, at: new Date(now) } }
      },
      { returnDocument: 'after' }
    );
    if (!daDanh) continue;
    await baoQuaHan(daDanh, (now - hanXuLy(daDanh)) / 3600000);
    soBao++;
  }
  if (soBao) console.log(`⏰ Đã nhắc ${soBao} sự cố quá hạn xử lý`);
  return soBao;
};

const khoiDong = () => {
  const chay = () => kiemTraQuaHan().catch(e => console.error('Lỗi nhắc quá hạn:', e.message));
  setTimeout(chay, 20 * 1000).unref(); // chờ kết nối database xong
  setInterval(chay, CHU_KY).unref();
};

module.exports = { kiemTraQuaHan, khoiDong };
