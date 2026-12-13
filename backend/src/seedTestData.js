require('dotenv').config();
const fs = require('fs');
const path = require('path');

// GỬI HÀNG LOẠT ẢNH THỬ NGHIỆM QUA API: node src/seedTestData.js [thư mục ảnh]
// Cấu trúc thư mục (mặc định backend/test-images):
//   test-images/pothole/*.jpg           test-images/road_crack/*.jpg
//   test-images/land_subsidence/*.jpg   test-images/fallen_tree/*.jpg
// [PHIÊN 20] Tên thư mục cũ (landslide, crack, Land-Subsidence...) cũng được: tự đổi về mã loại
// Tên thư mục con = loại NGƯỜI GỬI KHAI BÁO. Muốn thử AI phát hiện khai sai,
// cố ý bỏ ảnh cây đổ vào thư mục pothole...

const API = `http://localhost:${process.env.PORT || 3000}/api`;
// [PHIÊN 22] AI nay chạy trên điện thoại. Script này gửi từ máy tính nên dùng ai-service/app.py (Python,
// chỉ để thử nghiệm) chấm ảnh thay cho điện thoại, rồi gửi kèm kết quả (ai_result) giống app.
// Không chạy app.py thì báo cáo vẫn gửi được nhưng không có kết quả AI (chờ kiểm duyệt viên duyệt).
const AI_URL = process.env.AI_TEST_URL || 'http://localhost:5000';
let coAI = false;
const MAT_KHAU = 'demo123';
const { LOAI: LOAI_HOP_LE, chuanHoaNhan } = require('./config/categories'); // [PHIÊN 14D]
const CAU_TRA_LOI = {
  pothole: ['le', 'giua_lan'],
  land_subsidence: ['khong_chan', 'mot_phan', 'chan_het'],
  fallen_tree: ['khong_chan', 'chan_duong', 'vuong_dien'],
  road_crack: ['nut_nho', 'nut_rong', 'nut_lun']
};
const TAM = { lat: 10.7769, lng: 106.7009 }; // trung tâm TP.HCM
const BAN_KINH_DO = 0.04;      // rải ngẫu nhiên trong khoảng ±4,4 km
const TI_LE_BAO_TRUNG = 0.2;   // 20% ảnh được gửi như "người khác báo lại cùng chỗ"
const MOI_TAI_KHOAN_TOI_DA = 4; // dưới giới hạn chống spam 5 báo cáo / 10 phút

const ngauNhien = (ds) => ds[Math.floor(Math.random() * ds.length)];
const cho = (ms) => new Promise(r => setTimeout(r, ms));
const viTriNgauNhien = () => ({
  lat: TAM.lat + (Math.random() * 2 - 1) * BAN_KINH_DO,
  lng: TAM.lng + (Math.random() * 2 - 1) * BAN_KINH_DO
});
// Lệch vài mét so với 1 điểm (nằm trong bán kính gộp)
const lechNhe = (p) => ({
  lat: p.lat + (Math.random() * 2 - 1) * 0.00008,
  lng: p.lng + (Math.random() * 2 - 1) * 0.00008
});
const loaiFile = (f) => (/\.png$/i.test(f) ? 'image/png' : 'image/jpeg');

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

// Nhờ ai-service (máy tính) chấm ảnh, trả về chuỗi JSON giống kết quả AI trên điện thoại
const chamAnh = async (duongDanAnh) => {
  if (!coAI) return null;
  try {
    const form = new FormData();
    form.append('image', new Blob([fs.readFileSync(duongDanAnh)], { type: loaiFile(duongDanAnh) }),
      path.basename(duongDanAnh));
    const res = await fetch(AI_URL + '/predict', { method: 'POST', body: form });
    if (!res.ok) return null;
    return JSON.stringify({ ...(await res.json()), model: 'ai-service (thử nghiệm)' });
  } catch {
    return null;
  }
};

const guiBaoCao = async (token, { category, answer, lat, lng, duongDanAnh }) => {
  const form = new FormData();
  const aiResult = await chamAnh(duongDanAnh);
  if (aiResult) form.append('ai_result', aiResult);
  form.append('category_code', category);
  form.append('latitude', String(lat));
  form.append('longitude', String(lng));
  if (answer) form.append('answer', answer);
  form.append('description', `Du lieu thu nghiem - ${path.basename(duongDanAnh)}`);
  form.append(
    'images',
    new Blob([fs.readFileSync(duongDanAnh)], { type: loaiFile(duongDanAnh) }),
    path.basename(duongDanAnh)
  );
  const res = await fetch(API + '/reports', {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}` },
    body: form
  });
  return { status: res.status, data: await res.json().catch(() => ({})) };
};

const chay = async () => {
  const thuMuc = path.resolve(process.argv[2] || path.join(__dirname, '..', 'test-images'));
  if (!fs.existsSync(thuMuc)) {
    console.error(`❌ Không thấy thư mục ảnh: ${thuMuc}`);
    console.error('   Tạo các thư mục con pothole, land_subsidence, fallen_tree, road_crack rồi bỏ ảnh vào');
    process.exit(1);
  }

  // Backend phải đang chạy. AI service (thử nghiệm) có thì dùng, không có thì báo cáo không kèm kết quả AI
  try { await fetch(API + '/reports/map'); } catch {
    console.error(`❌ Không gọi được backend ${API}. Hãy chạy npm run dev trước`);
    process.exit(1);
  }
  try { coAI = (await fetch(AI_URL + '/')).ok; } catch { coAI = false; }
  if (!coAI) {
    console.log(`⚠️ Không gọi được AI service thử nghiệm ${AI_URL}: báo cáo sẽ không kèm kết quả AI.`);
    console.log('   Muốn có số liệu AI: chạy python app.py trong thư mục ai-service rồi chạy lại script này\n');
  }

  // Liệt kê ảnh theo thư mục loại
  // [PHIÊN 20] Tên thư mục đổi về mã loại như nhãn model (Land-Subsidence -> land_subsidence...)
  const danhSach = [];
  for (const ten of fs.readdirSync(thuMuc)) {
    const loai = chuanHoaNhan(ten);
    const d = path.join(thuMuc, ten);
    if (!loai || !LOAI_HOP_LE.includes(loai) || !fs.statSync(d).isDirectory()) continue;
    for (const f of fs.readdirSync(d)) {
      if (/\.(jpe?g|png)$/i.test(f)) danhSach.push({ loai, file: path.join(d, f) });
    }
  }
  if (danhSach.length === 0) {
    console.error('❌ Không có ảnh .jpg/.png nào trong các thư mục loại');
    process.exit(1);
  }
  danhSach.sort(() => Math.random() - 0.5); // trộn thứ tự cho giống thực tế
  console.log(`Tìm thấy ${danhSach.length} ảnh`);

  // Tạo đủ tài khoản demo để không ai vượt giới hạn chống spam
  const soTaiKhoan = Math.max(3, Math.ceil(danhSach.length / MOI_TAI_KHOAN_TOI_DA) + 2);
  const tien = `demo_${Date.now() % 100000}`;
  const taiKhoan = [];
  for (let i = 1; i <= soTaiKhoan; i++) {
    const username = `${tien}_${i}`;
    await goi('POST', '/auth/register', null, {
      username, password: MAT_KHAU, full_name: `Nguoi dung demo ${i}`
    });
    const token = await dangNhap(username, MAT_KHAU);
    if (!token) {
      console.error(`❌ Không tạo được tài khoản ${username}`);
      process.exit(1);
    }
    taiKhoan.push({ username, token, daGui: 0 });
  }
  console.log(`Đã tạo ${soTaiKhoan} tài khoản demo (${tien}_1 ... ${tien}_${soTaiKhoan}, mật khẩu ${MAT_KHAU})\n`);

  const cacCho = []; // các chỗ đã có sự cố: { loai, lat, lng, nguoiBao[] }
  const kq = { moi: 0, gop: 0, trung: 0, loi: 0 };

  for (let i = 0; i < danhSach.length; i++) {
    const anh = danhSach[i];
    const nhan = `[${i + 1}/${danhSach.length}] ${anh.loai}/${path.basename(anh.file)}`;

    // 20%: giả làm người khác báo lại 1 chỗ cùng loại đã có (để có sự cố nhiều người báo)
    const choCu = cacCho.filter(c => c.loai === anh.loai);
    const goc = choCu.length > 0 && Math.random() < TI_LE_BAO_TRUNG ? ngauNhien(choCu) : null;
    const viTri = goc ? lechNhe(goc) : viTriNgauNhien();

    // Tài khoản còn lượt gửi, và chưa từng báo chỗ này
    const ungVien = taiKhoan.filter(t =>
      t.daGui < MOI_TAI_KHOAN_TOI_DA && (!goc || !goc.nguoiBao.includes(t.username)));
    if (ungVien.length === 0) {
      console.log('⚠️ Hết tài khoản còn lượt gửi, dừng lại');
      break;
    }
    const tk = ngauNhien(ungVien);

    const r = await guiBaoCao(tk.token, {
      category: anh.loai,
      answer: ngauNhien(CAU_TRA_LOI[anh.loai]),
      ...viTri,
      duongDanAnh: anh.file
    });

    if (r.status === 201) {
      tk.daGui++;
      if (r.data.incident?.la_su_co_moi) {
        cacCho.push({ loai: anh.loai, ...viTri, nguoiBao: [tk.username] });
        kq.moi++;
        console.log(`  ✅ ${nhan} → sự cố mới`);
      } else {
        if (goc) goc.nguoiBao.push(tk.username);
        kq.gop++;
        console.log(`  🔗 ${nhan} → gộp vào sự cố có sẵn (${r.data.incident?.report_count} người báo)`);
      }
    } else if (r.status === 409 && /Ảnh này/.test(r.data.message || '')) {
      kq.trung++;
      console.log(`  ⏭️  ${nhan} → ảnh trùng với ảnh đã gửi, bỏ qua`);
    } else {
      kq.loi++;
      console.log(`  ❌ ${nhan} → ${r.status} ${r.data.message || ''}`);
    }

    await cho(500); // nghỉ chút giữa 2 lần gửi
  }

  console.log(`\nXONG: ${kq.moi} sự cố mới, ${kq.gop} báo cáo được gộp, ${kq.trung} ảnh trùng, ${kq.loi} lỗi`);
  console.log('Tiếp theo: đăng nhập admin trên app để duyệt, rồi chạy node src/reportStats.js');
  process.exit(0);
};

chay().catch(e => { console.error('Lỗi:', e.message); process.exit(1); });