const fs = require('fs');
const path = require('path');
const Category = require('../models/Category');
const Report = require('../models/Report');
const Incident = require('../models/Incident');
const Notification = require('../models/Notification');
const ReportSession = require('../models/ReportSession');
const { LOAI, TEN_LOAI, UU_TIEN_MAC_DINH } = require('../config/categories');

// [PHIÊN 16] DỌN DỮ LIỆU CỦA LOẠI SỰ CỐ ĐÃ BỎ (Ngập nước, Khác...)
// Dùng chung cho:
//   - server.js: tự chạy mỗi lần khởi động backend -> dữ liệu loại cũ không bao giờ còn hiện lên app
//   - migrateCategories.js (npm run migrate:categories): xem trước số liệu / chạy tay
// Các bước:
//   1. Bảng categories: ghi lại đúng các loại đang dùng
//   2. Sự cố thuộc loại đã bỏ: xóa cùng báo cáo, thông báo và ảnh của chúng
//   3. Báo cáo khai loại đã bỏ nhưng nằm trong sự cố loại hợp lệ (admin đã đổi loại): xóa báo cáo,
//      đếm lại số người báo của sự cố (không còn ai thì xóa sự cố)
//   4. Phiên gửi phản ánh còn ghi loại đã bỏ: xóa loại đó khỏi phiên (giữ số liệu tiến độ)
// xacNhan = false: chỉ đếm, không đổi gì

const khongHopLe = () => ({ $nin: LOAI });

const xoaAnh = (reports) => {
  let so = 0;
  for (const r of reports) {
    for (const anh of r.images || []) {
      const file = path.join(__dirname, '..', '..', anh);
      try {
        if (fs.existsSync(file)) { fs.unlinkSync(file); so++; }
      } catch (_) { /* ảnh đang bị khóa / đã xóa: bỏ qua */ }
    }
  }
  return so;
};

const demTheoLoai = (ds) =>
  ds.reduce((m, x) => ({ ...m, [x.category_code]: (m[x.category_code] || 0) + 1 }), {});

async function donDuLieuLoaiCu({ xacNhan = false } = {}) {
  // ----- Đếm trước -----
  const suCoBo = await Incident.find({ category_code: khongHopLe() }).select('_id category_code').lean();
  const idSuCoBo = suCoBo.map(i => i._id);
  const baoCaoBo = await Report.find({
    $or: [{ incident_id: { $in: idSuCoBo } }, { category_code: khongHopLe() }]
  }).select('_id category_code incident_id images').lean();
  const tapSuCoBo = new Set(idSuCoBo.map(String));
  const suCoCanDemLai = [...new Set(baoCaoBo
    .filter(r => r.incident_id && !tapSuCoBo.has(String(r.incident_id)))
    .map(r => String(r.incident_id)))];
  const soThongBao = await Notification.countDocuments({ incident_id: { $in: idSuCoBo } });
  const soPhien = await ReportSession.countDocuments({
    $or: [
      { category_code: { $ne: null, ...khongHopLe() } },
      { ai_label: { $ne: null, ...khongHopLe() } }
    ]
  });
  const soDanhMucCu = await Category.countDocuments({ code: khongHopLe() });

  const ketQua = {
    su_co: suCoBo.length,
    su_co_theo_loai: demTheoLoai(suCoBo),
    bao_cao: baoCaoBo.length,
    bao_cao_theo_loai: demTheoLoai(baoCaoBo),
    can_dem_lai: suCoCanDemLai.length,
    thong_bao: soThongBao,
    phien: soPhien,
    danh_muc_cu: soDanhMucCu,
    da_xoa: false
  };
  ketQua.co_du_lieu_cu = Boolean(
    ketQua.su_co || ketQua.bao_cao || ketQua.thong_bao || ketQua.phien || ketQua.danh_muc_cu
  );
  if (!xacNhan || !ketQua.co_du_lieu_cu) return ketQua;

  // ----- 1. Bảng categories -----
  await Category.deleteMany({ code: khongHopLe() });
  for (const code of LOAI) {
    await Category.updateOne(
      { code },
      { code, name_vi: TEN_LOAI[code], default_priority: UU_TIEN_MAC_DINH[code] },
      { upsert: true }
    );
  }

  // ----- 2 + 3. Báo cáo, sự cố, thông báo, ảnh -----
  ketQua.anh = xoaAnh(baoCaoBo);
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
  await ReportSession.updateMany({ category_code: { $ne: null, ...khongHopLe() } }, { category_code: null });
  await ReportSession.updateMany({ ai_label: { $ne: null, ...khongHopLe() } }, { ai_label: null });

  ketQua.su_co_da_xoa = suCoBo.length + soXoaThem;
  ketQua.da_dem_lai = soDemLai;
  ketQua.da_xoa = true;
  return ketQua;
}

module.exports = { donDuLieuLoaiCu };
