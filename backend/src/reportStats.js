require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const ExcelJS = require('exceljs');
const Report = require('./models/Report');
const Incident = require('./models/Incident');
const Notification = require('./models/Notification');

// THỐNG KÊ SỐ LIỆU CHO CHƯƠNG THỰC NGHIỆM: node src/reportStats.js
// In tóm tắt ra màn hình + xuất file Excel vào thư mục stats-output

// [PHIÊN 14D] Loại AI đã học (ma trận nhầm lẫn chỉ xét các loại này) + tên hiển thị
const { LOAI_AI: LOAI, TEN_LOAI: TEN_GOC } = require('./config/categories');
const TEN_LOAI = { ...TEN_GOC, none: 'Không phát hiện' };
const MUC = ['low', 'medium', 'high', 'danger'];
const TEN_MUC = { low: 'Thấp', medium: 'Trung bình', high: 'Cao', danger: 'Nguy hiểm' };
const TEN_TRANG_THAI = {
  pending_review: 'Chờ duyệt', approved: 'Đang chờ xử lý', resolved: 'Đã xử lý',
  rejected: 'Đã từ chối', expired: 'Hết hạn'
};

const phanTram = (tu, mau) => (mau === 0 ? 'chưa có dữ liệu' : `${((tu / mau) * 100).toFixed(1)}%`);
const trungBinh = (ds) => (ds.length ? ds.reduce((a, b) => a + b, 0) / ds.length : null);
const trungVi = (ds) => {
  if (!ds.length) return null;
  const s = [...ds].sort((a, b) => a - b);
  const giua = Math.floor(s.length / 2);
  return s.length % 2 ? s[giua] : (s[giua - 1] + s[giua]) / 2;
};
const lamTron = (x, so = 1) => (x === null ? 'chưa có dữ liệu' : Number(x.toFixed(so)));
const ngayGio = (d) => (d ? new Date(d).toLocaleString('vi-VN') : '');

// ===== TÍNH TOÁN (tách riêng để dễ kiểm tra) =====
const tinhThongKe = (reports, incidents) => {
  const suCoTheoId = new Map(incidents.map(i => [String(i._id), i]));

  // 1. Tổng quan
  const tongQuan = {
    soBaoCao: reports.length,
    soSuCo: incidents.length,
    soNguoiGui: new Set(reports.map(r => String(r.user_id))).size,
    baoCaoTheoTrangThai: {
      cho: reports.filter(r => ['pending_ai', 'pending_review'].includes(r.status)).length,
      duyet: reports.filter(r => r.status === 'confirmed').length,
      tuChoi: reports.filter(r => r.status === 'rejected').length
    },
    suCoTheoTrangThai: {},
    suCoTheoLoai: {},
    suCoNhieuNguoiBao: incidents.filter(i => (i.report_count || 0) >= 2).length
  };
  incidents.forEach(i => {
    tongQuan.suCoTheoTrangThai[i.status] = (tongQuan.suCoTheoTrangThai[i.status] || 0) + 1;
    tongQuan.suCoTheoLoai[i.category_code] = (tongQuan.suCoTheoLoai[i.category_code] || 0) + 1;
  });
  const soBaoCaoCoSuCo = reports.filter(r => r.incident_id).length;
  tongQuan.tiLeGop = tongQuan.soSuCo ? soBaoCaoCoSuCo / tongQuan.soSuCo : null;

  // 2. AI nhận diện loại: so loại AI đoán với loại admin chốt (chỉ báo cáo đã duyệt, AI có chạy)
  const cot = [...LOAI, 'none'];
  const maTranLoai = {};
  LOAI.forEach(t => { maTranLoai[t] = {}; cot.forEach(c => { maTranLoai[t][c] = 0; }); });
  let soDungLoai = 0;
  let soXetLoai = 0;
  reports.forEach(r => {
    if (r.status !== 'confirmed' || r.ai_confidence_score === null || r.ai_confidence_score === undefined) return;
    const suCo = suCoTheoId.get(String(r.incident_id));
    const that = suCo ? suCo.category_code : r.category_code;
    if (!LOAI.includes(that)) return; // loại AI chưa học (nứt đường)
    const doan = LOAI.includes(r.ai_predicted_category) ? r.ai_predicted_category : 'none';
    maTranLoai[that][doan]++;
    soXetLoai++;
    if (doan === that) soDungLoai++;
  });

  // Điểm tin cậy AI có tách được báo cáo thật / bị từ chối không
  const diemDuyet = reports.filter(r => r.status === 'confirmed' && r.ai_confidence_score != null).map(r => r.ai_confidence_score);
  const diemTuChoi = reports.filter(r => r.status === 'rejected' && r.ai_confidence_score != null).map(r => r.ai_confidence_score);

  // 3. Mức độ: AI gợi ý so với admin chốt (sự cố có đủ cả 2)
  const maTranMuc = {};
  MUC.forEach(a => { maTranMuc[a] = {}; MUC.forEach(b => { maTranMuc[a][b] = 0; }); });
  const lech = { dung: 0, lech1: 0, lech2: 0, aiThapHon: 0, aiCaoHon: 0, tong: 0 };
  incidents.forEach(i => {
    if (!MUC.includes(i.severity) || !MUC.includes(i.ai_severity)) return;
    maTranMuc[i.severity][i.ai_severity]++;
    const kc = MUC.indexOf(i.ai_severity) - MUC.indexOf(i.severity);
    lech.tong++;
    if (kc === 0) lech.dung++;
    else if (Math.abs(kc) === 1) lech.lech1++;
    else lech.lech2++;
    if (kc < 0) lech.aiThapHon++;
    if (kc > 0) lech.aiCaoHon++;
  });

  // 4. Thời gian từ lúc có sự cố đến lúc admin duyệt (phút)
  const phutDuyet = incidents
    .filter(i => i.reviewed_at && i.created_at)
    .map(i => (new Date(i.reviewed_at) - new Date(i.created_at)) / 60000)
    .filter(p => p >= 0);

  // 5. Người dân xác nhận
  const xacNhan = {
    soSuCoCoPhieu: incidents.filter(i => (i.still_count || 0) + (i.gone_count || 0) > 0).length,
    tongVanCon: incidents.reduce((a, i) => a + (i.still_count || 0), 0),
    tongDaHet: incidents.reduce((a, i) => a + (i.gone_count || 0), 0)
  };

  return {
    tongQuan, maTranLoai, soDungLoai, soXetLoai, diemDuyet, diemTuChoi,
    maTranMuc, lech, phutDuyet, xacNhan
  };
};

// ===== IN RA MÀN HÌNH =====
const inManHinh = (k, thongBao) => {
  const t = k.tongQuan;
  console.log('\n===== TỔNG QUAN =====');
  console.log(`Báo cáo: ${t.soBaoCao} (đã duyệt ${t.baoCaoTheoTrangThai.duyet}, từ chối ${t.baoCaoTheoTrangThai.tuChoi}, đang chờ ${t.baoCaoTheoTrangThai.cho})`);
  console.log(`Tỉ lệ báo cáo bị từ chối: ${phanTram(t.baoCaoTheoTrangThai.tuChoi, t.baoCaoTheoTrangThai.duyet + t.baoCaoTheoTrangThai.tuChoi)}`);
  console.log(`Sự cố: ${t.soSuCo} | Người gửi khác nhau: ${t.soNguoiGui}`);
  console.log(`Trung bình ${lamTron(t.tiLeGop, 2)} báo cáo / sự cố | ${t.suCoNhieuNguoiBao} sự cố có từ 2 người báo`);

  console.log('\n===== AI NHẬN DIỆN LOẠI SỰ CỐ =====');
  console.log(`Độ chính xác chung: ${phanTram(k.soDungLoai, k.soXetLoai)} (${k.soDungLoai}/${k.soXetLoai} báo cáo đã duyệt)`);
  LOAI.forEach(l => {
    const hang = k.maTranLoai[l];
    const tong = Object.values(hang).reduce((a, b) => a + b, 0);
    console.log(`  ${TEN_LOAI[l].padEnd(10)}: ${phanTram(hang[l], tong)} (${hang[l]}/${tong})`);
  });
  console.log(`Điểm tin cậy AI trung bình: báo cáo được duyệt ${lamTron(trungBinh(k.diemDuyet), 2)} | bị từ chối ${lamTron(trungBinh(k.diemTuChoi), 2)}`);

  console.log('\n===== MỨC ĐỘ: AI GỢI Ý SO VỚI ADMIN CHỐT =====');
  const l = k.lech;
  console.log(`Số sự cố so sánh được: ${l.tong}`);
  console.log(`  Đúng mức: ${phanTram(l.dung, l.tong)} | Lệch 1 mức: ${phanTram(l.lech1, l.tong)} | Lệch từ 2 mức: ${phanTram(l.lech2, l.tong)}`);
  console.log(`  AI đánh giá thấp hơn admin: ${l.aiThapHon} | cao hơn: ${l.aiCaoHon}`);

  console.log('\n===== THỜI GIAN DUYỆT =====');
  console.log(`Trung bình ${lamTron(trungBinh(k.phutDuyet))} phút | trung vị ${lamTron(trungVi(k.phutDuyet))} phút (${k.phutDuyet.length} sự cố)`);

  console.log('\n===== NGƯỜI DÂN XÁC NHẬN & THÔNG BÁO =====');
  console.log(`${k.xacNhan.soSuCoCoPhieu} sự cố có phiếu | Vẫn còn: ${k.xacNhan.tongVanCon} | Đã hết: ${k.xacNhan.tongDaHet}`);
  console.log(`Thông báo đã tạo: ${Object.entries(thongBao).map(([a, b]) => `${a} ${b}`).join(', ') || '0'}`);
};

// ===== XUẤT EXCEL =====
const xuatExcel = async (k, incidents, thongBao, duongDan) => {
  const wb = new ExcelJS.Workbook();
  const dam = (row) => { row.font = { bold: true }; };

  // Sheet 1: Tổng quan
  const s1 = wb.addWorksheet('Tổng quan');
  s1.columns = [{ width: 45 }, { width: 22 }];
  const t = k.tongQuan;
  dam(s1.addRow(['Chỉ số', 'Giá trị']));
  [
    ['Tổng số báo cáo', t.soBaoCao],
    ['Báo cáo đã duyệt', t.baoCaoTheoTrangThai.duyet],
    ['Báo cáo bị từ chối', t.baoCaoTheoTrangThai.tuChoi],
    ['Báo cáo đang chờ', t.baoCaoTheoTrangThai.cho],
    ['Tỉ lệ báo cáo bị từ chối', phanTram(t.baoCaoTheoTrangThai.tuChoi, t.baoCaoTheoTrangThai.duyet + t.baoCaoTheoTrangThai.tuChoi)],
    ['Tổng số sự cố (sau khi gộp)', t.soSuCo],
    ['Số người gửi khác nhau', t.soNguoiGui],
    ['Trung bình số báo cáo / sự cố', lamTron(t.tiLeGop, 2)],
    ['Sự cố có từ 2 người báo', t.suCoNhieuNguoiBao],
    ['Độ chính xác AI nhận diện loại', phanTram(k.soDungLoai, k.soXetLoai)],
    ['Mức AI gợi ý đúng bằng mức admin chốt', phanTram(k.lech.dung, k.lech.tong)],
    ['Mức AI lệch không quá 1 mức', phanTram(k.lech.dung + k.lech.lech1, k.lech.tong)],
    ['Thời gian duyệt trung bình (phút)', lamTron(trungBinh(k.phutDuyet))],
    ['Thời gian duyệt trung vị (phút)', lamTron(trungVi(k.phutDuyet))],
    ['Điểm tin cậy AI TB - báo cáo được duyệt', lamTron(trungBinh(k.diemDuyet), 2)],
    ['Điểm tin cậy AI TB - báo cáo bị từ chối', lamTron(trungBinh(k.diemTuChoi), 2)],
    ['Phiếu "Vẫn còn"', k.xacNhan.tongVanCon],
    ['Phiếu "Đã hết"', k.xacNhan.tongDaHet]
  ].forEach(r => s1.addRow(r));
  s1.addRow([]);
  dam(s1.addRow(['Sự cố theo loại', '']));
  Object.entries(t.suCoTheoLoai).forEach(([l, so]) => s1.addRow([TEN_LOAI[l] || l, so]));
  s1.addRow([]);
  dam(s1.addRow(['Sự cố theo trạng thái', '']));
  Object.entries(t.suCoTheoTrangThai).forEach(([s, so]) => s1.addRow([TEN_TRANG_THAI[s] || s, so]));
  s1.addRow([]);
  dam(s1.addRow(['Thông báo đã tạo theo loại', '']));
  Object.entries(thongBao).forEach(([l, so]) => s1.addRow([l, so]));

  // Sheet 2: Ma trận nhầm lẫn - AI nhận diện loại
  const s2 = wb.addWorksheet('AI nhận diện loại');
  const cot = [...LOAI, 'none'];
  dam(s2.addRow(['Loại admin chốt \\ AI đoán', ...cot.map(c => TEN_LOAI[c]), 'Tổng', 'Độ chính xác']));
  LOAI.forEach(l => {
    const hang = k.maTranLoai[l];
    const tong = Object.values(hang).reduce((a, b) => a + b, 0);
    s2.addRow([TEN_LOAI[l], ...cot.map(c => hang[c]), tong, phanTram(hang[l], tong)]);
  });
  s2.addRow([]);
  s2.addRow(['Độ chính xác chung', phanTram(k.soDungLoai, k.soXetLoai)]);
  s2.columns.forEach(c => { c.width = 18; });
  s2.getColumn(1).width = 28;

  // Sheet 3: Ma trận nhầm lẫn - mức độ
  const s3 = wb.addWorksheet('Mức độ AI vs admin');
  dam(s3.addRow(['Mức admin chốt \\ AI gợi ý', ...MUC.map(m => TEN_MUC[m]), 'Tổng']));
  MUC.forEach(a => {
    const hang = k.maTranMuc[a];
    s3.addRow([TEN_MUC[a], ...MUC.map(b => hang[b]), MUC.reduce((x, b) => x + hang[b], 0)]);
  });
  s3.addRow([]);
  [
    ['Số sự cố so sánh được', k.lech.tong],
    ['Đúng mức', phanTram(k.lech.dung, k.lech.tong)],
    ['Lệch 1 mức', phanTram(k.lech.lech1, k.lech.tong)],
    ['Lệch từ 2 mức', phanTram(k.lech.lech2, k.lech.tong)],
    ['AI đánh giá thấp hơn admin', k.lech.aiThapHon],
    ['AI đánh giá cao hơn admin', k.lech.aiCaoHon]
  ].forEach(r => s3.addRow(r));
  s3.columns.forEach(c => { c.width = 16; });
  s3.getColumn(1).width = 28;

  // Sheet 4: Chi tiết từng sự cố (dùng cho phụ lục)
  const s4 = wb.addWorksheet('Chi tiết sự cố');
  s4.columns = [
    { header: 'Mã sự cố', key: 'id', width: 26 },
    { header: 'Loại', key: 'loai', width: 12 },
    { header: 'Trạng thái', key: 'tt', width: 16 },
    { header: 'Mức AI gợi ý', key: 'ai', width: 14 },
    { header: 'Mức admin chốt', key: 'admin', width: 15 },
    { header: 'Số người báo', key: 'so', width: 13 },
    { header: 'Vẫn còn', key: 'con', width: 9 },
    { header: 'Đã hết', key: 'het', width: 9 },
    { header: 'Tạo lúc', key: 'tao', width: 20 },
    { header: 'Duyệt lúc', key: 'duyet', width: 20 },
    { header: 'Phút chờ duyệt', key: 'phut', width: 15 }
  ];
  dam(s4.getRow(1));
  incidents.forEach(i => s4.addRow({
    id: String(i._id),
    loai: TEN_LOAI[i.category_code] || i.category_code,
    tt: TEN_TRANG_THAI[i.status] || i.status,
    ai: TEN_MUC[i.ai_severity] || '',
    admin: TEN_MUC[i.severity] || '',
    so: i.report_count || 0,
    con: i.still_count || 0,
    het: i.gone_count || 0,
    tao: ngayGio(i.created_at),
    duyet: ngayGio(i.reviewed_at),
    phut: i.reviewed_at && i.created_at
      ? Math.round((new Date(i.reviewed_at) - new Date(i.created_at)) / 60000) : ''
  }));

  await wb.xlsx.writeFile(duongDan);
};

const chay = async () => {
  await mongoose.connect(process.env.MONGODB_URI);

  const reports = await Report.find().lean();
  const incidents = await Incident.find().sort({ created_at: 1 }).lean();
  const demThongBao = await Notification.aggregate([{ $group: { _id: '$type', so: { $sum: 1 } } }]);
  const thongBao = Object.fromEntries(demThongBao.map(d => [d._id, d.so]));

  const k = tinhThongKe(reports, incidents);
  inManHinh(k, thongBao);

  const thuMuc = path.join(__dirname, '..', 'stats-output');
  fs.mkdirSync(thuMuc, { recursive: true });
  const ngay = new Date().toISOString().slice(0, 10);
  const file = path.join(thuMuc, `cityscan-stats-${ngay}.xlsx`);
  await xuatExcel(k, incidents, thongBao, file);
  console.log(`\n📊 Đã xuất file Excel: ${file}`);

  await mongoose.disconnect();
  process.exit(0);
};

module.exports = { tinhThongKe };

if (require.main === module) {
  chay().catch(e => { console.error('Lỗi:', e.message); process.exit(1); });
}