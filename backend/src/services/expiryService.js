const Incident = require('../models/Incident');

// [PHIÊN 8] SỰ CỐ NGẬP TỰ HẾT HẠN
// Ngập rút nhanh: nếu 6 giờ không ai báo mới, không ai bấm "Vẫn còn"
// và admin cũng không duyệt lại, thì coi như đã hết
const GIO_HET_HAN_NGAP = 6;
const CHU_KY_KIEM_TRA = 15 * 60 * 1000; // 15 phút kiểm tra 1 lần

const donNgapHetHan = async () => {
  try {
    const moc = new Date(Date.now() - GIO_HET_HAN_NGAP * 60 * 60 * 1000);
    const kq = await Incident.updateMany(
      {
        category_code: 'flood',
        status: 'approved',
        last_reported_at: { $lt: moc },
        $and: [
          { $or: [{ last_confirmed_at: null }, { last_confirmed_at: { $lt: moc } }] },
          { $or: [{ reviewed_at: null }, { reviewed_at: { $lt: moc } }] }
        ]
      },
      { status: 'expired' }
    );
    if (kq.modifiedCount > 0) {
      console.log(`🌊 ${kq.modifiedCount} sự cố ngập đã tự hết hạn`);
    }
  } catch (error) {
    console.error('Lỗi dọn sự cố ngập hết hạn:', error.message);
  }
};

// Gọi 1 lần khi server khởi động
exports.batDauHenGio = () => {
  setTimeout(donNgapHetHan, 10 * 1000); // chờ 10 giây cho kết nối database xong
  setInterval(donNgapHetHan, CHU_KY_KIEM_TRA);
};

exports.donNgapHetHan = donNgapHetHan;