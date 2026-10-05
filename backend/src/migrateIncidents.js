require('dotenv').config();
const mongoose = require('mongoose');
const Report = require('./models/Report');
const Incident = require('./models/Incident');
const { ganHoacTaoMoi } = require('./services/incidentService');

// Chạy 1 lần: gắn các report CŨ (tạo trước Phiên 3) vào sự cố
const chay = async () => {
  try {
    await mongoose.connect(process.env.MONGODB_URI);
    console.log('Đã kết nối database');

    // Tạo index 2dsphere cho incidents trước, vì $near cần index này
    await Incident.syncIndexes();

    // Report chưa có sự cố, bỏ qua report đã bị từ chối. Cũ nhất xử lý trước
    const reports = await Report.find({
      incident_id: null,
      status: { $ne: 'rejected' }
    }).sort({ created_at: 1 });

    let taoMoi = 0;
    let gop = 0;

    for (const r of reports) {
      const [longitude, latitude] = r.location.coordinates;
      let incidentId;

      try {
        const { incident, laMoi } = await ganHoacTaoMoi({
          category_code: r.category_code,
          longitude,
          latitude,
          user_id: r.user_id
        });
        incidentId = incident._id;
        if (laMoi) taoMoi++; else gop++;
      } catch (loi) {
        if (loi.code !== 'DA_BAO') throw loi;
        // Dữ liệu cũ: 1 người từng báo 2 lần cùng chỗ (lúc chưa có luật). Vẫn gắn chung sự cố
        incidentId = loi.incident_id;
        gop++;
      }

      await Report.updateOne({ _id: r._id }, { incident_id: incidentId });

      // Report cũ đã được duyệt thì sự cố của nó cũng là đã duyệt
      if (r.status === 'confirmed') {
        await Incident.updateOne(
          { _id: incidentId, status: 'pending_review' },
          { status: 'approved' }
        );
      }
    }

    console.log(`✅ Đã xử lý ${reports.length} report: tạo ${taoMoi} sự cố mới, gộp ${gop} report vào sự cố có sẵn`);
    await mongoose.disconnect();
    process.exit(0);
  } catch (error) {
    console.error('Lỗi:', error.message);
    process.exit(1);
  }
};

chay();