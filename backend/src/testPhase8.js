require('dotenv').config();
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const User = require('./models/User');
const Report = require('./models/Report');
const Incident = require('./models/Incident');
const Notification = require('./models/Notification');
const { donNgapHetHan } = require('./services/expiryService');

// TEST TỰ ĐỘNG PHIÊN 8: node src/testPhase8.js <mật khẩu KimAnh> [--giu]
// Gọi API thật của backend (backend phải đang chạy), tự tạo + tự xóa dữ liệu thử

const API = `http://localhost:${process.env.PORT || 3000}/api`;
const MAT_KHAU_TEST = 'test123';
const LAT = 10.6;   // vùng thử nghiệm riêng, cách xa dữ liệu thật
const LNG = 106.5;

let soDat = 0;
let soTruot = 0;
const kiemTra = (dung, moTa) => {
  if (dung) { soDat++; console.log(`  ✅ ${moTa}`); }
  else { soTruot++; console.log(`  ❌ ${moTa}`); }
};
const cho = (ms) => new Promise(r => setTimeout(r, ms));

// Gọi API dạng JSON
const goi = async (method, duongDan, token, body) => {
  const res = await fetch(API + duongDan, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {})
    },
    body: body ? JSON.stringify(body) : undefined
  });
  return { status: res.status, data: await res.json().catch(() => ({})) };
};

const dangNhap = async (username, password) =>
  (await goi('POST', '/auth/login', null, { username, password })).data.token;

const taoTaiKhoan = async (username) => {
  await goi('POST', '/auth/register', null, {
    username, password: MAT_KHAU_TEST, full_name: 'Tai khoan test Phien 8'
  });
  return dangNhap(username, MAT_KHAU_TEST);
};

// Gửi 1 báo cáo kèm "ảnh". Không truyền ảnh thì tạo dữ liệu ngẫu nhiên (mỗi lần 1 ảnh khác)
const guiBaoCao = async (token, { lat, lng, category = 'pothole', answer = 'le', anh }) => {
  const form = new FormData();
  form.append('category_code', category);
  form.append('latitude', String(lat));
  form.append('longitude', String(lng));
  form.append('answer', answer);
  form.append('description', 'Bao cao tu dong cua script test Phien 8');
  form.append('images', new Blob([anh || crypto.randomBytes(2048)], { type: 'image/jpeg' }), 'test.jpg');

  const res = await fetch(API + '/reports', {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}` },
    body: form
  });
  return { status: res.status, data: await res.json().catch(() => ({})) };
};

const bo = (token, suCoId, value) => goi('POST', `/incidents/${suCoId}/vote`, token, { value });

const chay = async () => {
  const matKhauAdmin = process.argv[2];
  const giuDuLieu = process.argv.includes('--giu');
  if (!matKhauAdmin) {
    console.error('Cách dùng: node src/testPhase8.js <mật khẩu KimAnh> [--giu]');
    process.exit(1);
  }

  // Backend phải đang chạy
  try {
    await fetch(API + '/reports/map');
  } catch {
    console.error(`❌ Không gọi được ${API}. Hãy chạy backend (npm run dev) trước`);
    process.exit(1);
  }
  await mongoose.connect(process.env.MONGODB_URI);

  const tokenAdmin = await dangNhap('kimanh', matKhauAdmin);
  if (!tokenAdmin) {
    console.error('❌ Đăng nhập KimAnh thất bại, kiểm tra lại mật khẩu');
    process.exit(1);
  }

  // 4 tài khoản thử, tên có số ngẫu nhiên để chạy lại nhiều lần không bị trùng
  const tien = `p8_${Date.now() % 1000000}`;
  const ten = [1, 2, 3, 4].map(i => `${tien}_${i}`);
  const tk = [];
  for (const t of ten) tk.push(await taoTaiKhoan(t));
  if (tk.some(t => !t)) {
    console.error('❌ Không tạo được tài khoản thử');
    process.exit(1);
  }
  console.log(`Đã tạo 4 tài khoản thử: ${ten.join(', ')}`);

  try {
    // ===== 8A: giới hạn số lần gửi =====
    console.log('\n== 8A. Chống spam: tối đa 5 báo cáo / 10 phút ==');
    const ketQua = [];
    for (let i = 0; i < 6; i++) {
      ketQua.push((await guiBaoCao(tk[0], { lat: LAT + i * 0.003, lng: LNG })).status);
    }
    kiemTra(ketQua.slice(0, 5).every(s => s === 201),
      `5 báo cáo đầu được nhận (mã: ${ketQua.slice(0, 5).join(', ')})`);
    kiemTra(ketQua[5] === 429, `Báo cáo thứ 6 bị chặn, mã 429 (thực tế: ${ketQua[5]})`);

    // ===== 8A: ảnh gửi lại =====
    console.log('\n== 8A. Chống spam: ảnh gửi lại ==');
    const anhGoc = crypto.randomBytes(2048);
    const lan1 = await guiBaoCao(tk[1], { lat: LAT + 0.05, lng: LNG, anh: anhGoc });
    kiemTra(lan1.status === 201, `Lần đầu gửi ảnh được nhận (mã: ${lan1.status})`);
    const lan2 = await guiBaoCao(tk[2], { lat: LAT + 0.08, lng: LNG, anh: anhGoc });
    kiemTra(lan2.status === 409,
      `Người khác gửi lại đúng ảnh đó bị chặn, mã 409 (thực tế: ${lan2.status} - ${lan2.data.message})`);

    // ===== 8B: Vẫn còn / Đã hết =====
    console.log('\n== 8B. Vẫn còn / Đã hết ==');
    const suCo1 = lan1.data.incident?.id;
    const duyet1 = await goi('POST', `/incidents/admin/${suCo1}/approve`, tokenAdmin, { severity: 'medium' });
    kiemTra(duyet1.status === 200, `Admin duyệt sự cố ở mức Trung bình (mã: ${duyet1.status})`);

    let v = await bo(tk[0], suCo1, 'still');
    kiemTra(v.data.still_count === 1, `Người 1 bấm "Vẫn còn" → Vẫn còn: ${v.data.still_count}`);
    await bo(tk[2], suCo1, 'gone');
    v = await bo(tk[3], suCo1, 'gone');
    kiemTra(v.data.gone_count === 2 && v.data.status === 'approved',
      `2 người bấm "Đã hết" → chưa đủ 3, sự cố vẫn hiện (trạng thái: ${v.data.status})`);
    v = await bo(tk[0], suCo1, 'gone');
    kiemTra(v.data.still_count === 0 && v.data.gone_count === 3,
      `Người 1 đổi phiếu sang "Đã hết" → Vẫn còn ${v.data.still_count}, Đã hết ${v.data.gone_count}`);
    kiemTra(v.data.status === 'resolved', `Đủ 3 người báo "Đã hết" → sự cố tự đóng (trạng thái: ${v.data.status})`);
    const soThongBao = await Notification.countDocuments({ incident_id: suCo1, type: 'incident_resolved' });
    kiemTra(soThongBao >= 1, `Người đã báo sự cố nhận thông báo "đã xử lý" (${soThongBao} thông báo)`);

    // ===== 8B: Nguy hiểm không tự đóng =====
    console.log('\n== 8B. Sự cố Nguy hiểm không tự đóng ==');
    const bc2 = await guiBaoCao(tk[3], { lat: LAT + 0.11, lng: LNG, category: 'flood', answer: 'yen_xe' });
    const suCo2 = bc2.data.incident?.id;
    await goi('POST', `/incidents/admin/${suCo2}/approve`, tokenAdmin, { severity: 'danger' });
    for (const t of [tk[0], tk[1], tk[2]]) v = await bo(t, suCo2, 'gone');
    kiemTra(v.data.gone_count === 3 && v.data.status === 'approved',
      `3 người báo "Đã hết" nhưng sự cố Nguy hiểm vẫn giữ trên bản đồ (trạng thái: ${v.data.status})`);

    // ===== 8B: Ngập tự hết hạn =====
    console.log('\n== 8B. Ngập tự hết hạn sau 6 giờ ==');
    const bayGioTruoc = new Date(Date.now() - 7 * 60 * 60 * 1000);
    await Incident.updateOne(
      { _id: suCo2 },
      { last_reported_at: bayGioTruoc, reviewed_at: bayGioTruoc, last_confirmed_at: null }
    );
    await donNgapHetHan();
    const sau = await Incident.findById(suCo2).lean();
    kiemTra(sau?.status === 'expired',
      `Giả lập 7 giờ không ai xác nhận → sự cố ngập hết hạn (trạng thái: ${sau?.status})`);
  } finally {
    // ===== Dọn dữ liệu thử =====
    await cho(3000); // chờ phần AI chạy nền của các báo cáo xong
    if (giuDuLieu) {
      console.log('\n(Giữ lại dữ liệu thử vì có --giu)');
    } else {
      const users = await User.find({ username: { $in: ten } }).select('_id').lean();
      const ids = users.map(u => u._id);
      const reports = await Report.find({ user_id: { $in: ids } }).lean();
      for (const r of reports) {
        for (const anh of r.images || []) fs.unlink(path.join(__dirname, '..', anh), () => {});
      }
      const suCoIds = [...new Set(reports.map(r => String(r.incident_id)).filter(x => x !== 'null'))];
      await Report.deleteMany({ user_id: { $in: ids } });
      await Incident.deleteMany({ _id: { $in: suCoIds } });
      await Notification.deleteMany({ $or: [{ user_id: { $in: ids } }, { incident_id: { $in: suCoIds } }] });
      await User.deleteMany({ _id: { $in: ids } });
      console.log('\n🧹 Đã xóa toàn bộ dữ liệu thử');
    }
  }

  console.log(`\nKẾT QUẢ: ${soDat} đạt, ${soTruot} không đạt`);
  await mongoose.disconnect();
  process.exit(soTruot === 0 ? 0 : 1);
};

chay().catch(e => { console.error('Lỗi:', e.message); process.exit(1); });