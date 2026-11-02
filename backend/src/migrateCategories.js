require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const Category = require('./models/Category');
const Report = require('./models/Report');
const Incident = require('./models/Incident');
const Notification = require('./models/Notification');
const ReportSession = require('./models/ReportSession');
const { LOAI, TEN_LOAI, UU_TIEN_MAC_DINH } = require('./config/categories');

// [PHIÊN 14D] CHUYỂN DỮ LIỆU SANG DANH MỤC MỚI: npm run migrate:categories [-- --xac-nhan]
// Danh mục mới chỉ còn: ổ gà, sụt lở, cây đổ, nứt đường (bỏ Ngập nước và Khác)
//   1. Bảng categories: ghi lại đúng 4 loại mới
//   2. Sự cố thuộc loại đã bỏ: xóa cùng báo cáo, thông báo và ảnh của chúng
//   3. Báo cáo khai loại đã bỏ nhưng nằm trong sự cố loại hợp lệ (admin đã đổi loại): xóa báo cáo,
//      đếm lại số người báo của sự cố (không còn ai thì xóa sự cố)
//   4. Phiên gửi phản ánh còn ghi loại đã bỏ: xóa loại đó khỏi phiên (giữ số liệu tiến độ)
// Không có --xac-nhan thì chỉ ĐẾM và in ra, không đổi gì (để xem trước cho chắc)

const xacNhan = process.argv.includes('--xac-nhan');
const khongHopLe = { $nin: LOAI };

const xoaAnh = (reports) => {
  let so = 0;
  for (const r of reports) {
    for (const anh of r.images || []) {
      const file = path.join(__dirname, '..', anh);
      if (fs.existsSync(file)) { fs.unlinkSync(file); so++; }
    }
  }
  return so;
};

const chay = async () => {
  await mongoose.connect(process.env.MONGODB_URI);
  console.log(`Đã kết nối database. Danh mục mới: ${LOAI.map(l => TEN_LOAI[l]).join(', ')}`);

  // ----- Đếm trước -----
  const suCoBo = await Incident.find({ category_code: khongHopLe }).select('_id category_code').lean();
  const idSuCoBo = suCoBo.map(i => i._id);
  const baoCaoBo = await Report.find({
    $or: [{ incident_id: { $in: idSuCoBo } }, { category_code: khongHopLe }]
  }).select('_id category_code incident_id images').lean();
  const idSuCoBo$ = new Set(idSuCoBo.map(String));
  const suCoCanDemLai = [...new Set(baoCaoBo
    .filter(r => r.incident_id && !idSuCoBo$.has(String(r.incident_id)))
    .map(r => String(r.incident_id)))];
  const soThongBao = await Notification.countDocuments({ incident_id: { $in: idSuCoBo } });
  const soPhien = await ReportSession.countDocuments({
    $or: [{ category_code: { $ne: null, ...khongHopLe } }, { ai_label: { $ne: null, ...khongHopLe } }]
  });

  const demTheoLoai = (ds) => ds.reduce((m, x) => ({ ...m, [x.category_code]: (m[x.category_code] || 0) + 1 }), {});
  console.log('Sự cố thuộc loại đã bỏ:', suCoBo.length, JSON.stringify(demTheoLoai(suCoBo)));
  console.log('Báo cáo sẽ xóa:', baoCaoBo.length, JSON.stringify(demTheoLoai(baoCaoBo)));
  console.log('Sự cố hợp lệ cần đếm lại người báo:', suCoCanDemLai.length);
  console.log('Thông báo của sự cố bị xóa:', soThongBao, '| Phiên gửi phản ánh cần bỏ loại cũ:', soPhien);

  if (!xacNhan) {
    console.log('\nChưa đổi gì. Kiểm tra số liệu ở trên rồi chạy lại với: npm run migrate:categories -- --xac-nhan');
    await mongoose.disconnect();
    return;
  }

  // ----- 1. Bảng categories -----
  await Category.deleteMany({ code: khongHopLe });
  for (const code of LOAI) {
    await Category.updateOne(
      { code },
      { code, name_vi: TEN_LOAI[code], default_priority: UU_TIEN_MAC_DINH[code] },
      { upsert: true }
    );
  }

  // ----- 2 + 3. Báo cáo, sự cố, thông báo, ảnh -----
  const soAnh = xoaAnh(baoCaoBo);
  await Report.deleteMany({ _id: { $in: baoCaoBo.map(r => r._id) } });
  await Incident.deleteMany({ _id: { $in: idSuCoBo } });
  await Notification.deleteMany({ incident_id: { $in: idSuCoBo } });

  let soDemLai = 0;
  let soXoaThem = 0;
  for (const id of suCoCanDemLai) {
    const conLai = await Report.find({ incident_id: id }).select('user_id').lean();
    if (conLai.length === 0) {
      await Incident.deleteOne({ _id: id });
      await Notification.deleteMany({ incident_id: id });
      soXoaThem++;
    } else {
      const nguoiBao = [...new Set(conLai.map(r => String(r.user_id)))];
      await Incident.updateOne({ _id: id }, { reporter_ids: nguoiBao, report_count: nguoiBao.length });
      soDemLai++;
    }
  }

  // ----- 4. Phiên gửi phản ánh -----
  await ReportSession.updateMany({ category_code: { $ne: null, ...khongHopLe } }, { category_code: null });
  await ReportSession.updateMany({ ai_label: { $ne: null, ...khongHopLe } }, { ai_label: null });

  console.log(`\n✅ Xong: categories = ${LOAI.join(', ')}; xóa ${suCoBo.length + soXoaThem} sự cố, ` +
    `${baoCaoBo.length} báo cáo, ${soAnh} ảnh; đếm lại ${soDemLai} sự cố`);
  await mongoose.disconnect();
};

chay().catch(async (loi) => {
  console.error('Lỗi:', loi.message);
  await mongoose.disconnect();
  process.exit(1);
});
