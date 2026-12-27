// [PHIÊN 14E] TRỢ LÝ ĐIỀU HÀNH CHO BAN QUẢN LÝ
//
// Cách làm (để trả lời ĐÚNG số liệu, không bịa):
//   1. Hệ thống TỰ TÍNH từ database: điểm nóng theo tuyến đường, danh sách ưu tiên xử lý,
//      các đề xuất theo luật (quá hạn, tồn đọng, tăng đột biến...). Phần này không cần AI,
//      luôn chạy được và giải thích được từng con số.
//   2. Gemini (Google, có gói miễn phí) chỉ đóng vai trò DIỄN GIẢI: nhận bản tóm tắt số liệu ở bước 1
//      + kiến thức xử lý sự cố, trả lời câu hỏi tự do của Ban quản lý bằng tiếng Việt.
//   3. Gemini lỗi / hết lượt miễn phí / chưa có khóa API: tự chuyển sang trả lời bằng luật (bước 1).
//
// Bảo mật & riêng tư:
//   - Khóa API chỉ nằm ở backend (.env), app không biết khóa.
//   - Chỉ gửi số liệu TỔNG HỢP và tên đường/khu vực; KHÔNG gửi tên, tài khoản, số điện thoại người dân.

const axios = require('axios');
const { tinhDashboard, khuVuc, HAN_XU_LY_GIO } = require('./dashboardService');
const { TEN_LOAI, TEN_LOAI_THUONG, LOAI, LOAI_AI } = require('../config/categories');

const MOT_GIO = 60 * 60 * 1000;
const MOT_NGAY = 24 * MOT_GIO;
const LECH_GIO_VN = 7 * MOT_GIO;

const TEN_MUC = { low: 'Thấp', medium: 'Trung bình', high: 'Cao', danger: 'Nguy hiểm', none: 'Chưa có mức' };
const TRONG_SO_MUC = { danger: 4, high: 3, medium: 2, low: 1, none: 2 }; // chưa có mức: chưa duyệt, coi như vừa
const DIEM_MUC = { danger: 100, high: 60, medium: 30, low: 10, none: 25 };

// Model Gemini dùng lần lượt: model đầu hết lượt miễn phí / lỗi thì thử model sau.
// Đổi model trong .env: GEMINI_MODEL=gemini-3.5-flash,gemini-3.5-flash-lite
// [PHIÊN 24] Google đã ngừng gemini-2.5-flash / flash-lite cho khóa mới (lỗi 404) -> dùng dòng 3.5.
// Các model mặc định luôn được thử SAU danh sách trong .env, nên .env còn ghi model cũ vẫn chạy được;
// gemini-flash-latest là tên tự trỏ tới bản Flash mới nhất, để lần sau Google đổi model vẫn không hỏng
const MODEL_MAC_DINH = 'gemini-3.5-flash,gemini-3.5-flash-lite,gemini-flash-latest';
const URL_GEMINI = 'https://generativelanguage.googleapis.com/v1beta';

// ===================== KIẾN THỨC XỬ LÝ SỰ CỐ =====================
// Biện pháp chung theo từng loại (an toàn trước, sửa chữa sau, xử lý tận gốc).
// Không nêu tên cơ quan cụ thể để tránh sai; dùng tên chung "đơn vị duy tu", "điện lực khu vực"...
const CACH_XU_LY = {
  pothole: [
    'Trước mắt: cắm biển hoặc rào cảnh báo; ổ gà giữa làn xe chạy, mức Cao nên xử lý trong 24–72 giờ',
    'Vá tạm: bê tông nhựa nguội, làm nhanh, dùng được cả khi trời mưa',
    'Vá bền: cắt vuông mép, làm sạch, tưới nhựa dính bám rồi rải và lu lèn bê tông nhựa nóng',
    'Nhiều ổ gà trên cùng tuyến: khảo sát, cào bóc và thảm lại cả đoạn; kiểm tra thoát nước mặt đường vì nước đọng là nguyên nhân chính'
  ],
  // [PHIÊN 20] Sụt lún (đổi từ "sụt lở"): mặt đường lún, sụp xuống do nền yếu hoặc rỗng bên dưới
  land_subsidence: [
    'Ngay lập tức: rào chắn, biển báo, phân luồng; lún sâu hoặc chắn hết đường thì tạm cấm lưu thông và thông báo tuyến tránh',
    'Tìm nguyên nhân trước khi sửa: rò rỉ cống thoát nước, vỡ ống cấp nước, nền đất yếu, công trình đào đường gần đó',
    'Sửa tận gốc: xử lý chỗ rò, đào bỏ phần nền hỏng, đắp và lu lèn lại móng rồi mới hoàn trả mặt đường',
    'Theo dõi các vết nứt, lún xung quanh sau mỗi trận mưa lớn'
  ],
  fallen_tree: [
    'Cây vướng dây điện: không tự xử lý, báo điện lực khu vực cắt điện trước khi cưa dọn',
    'Cây chắn đường: rào cảnh báo, cưa dọn thân và cành, thông đường trong vài giờ',
    'Sau đó: kiểm tra các cây cùng tuyến (nghiêng, mục gốc, sâu bệnh), tỉa cành trước mùa mưa bão'
  ],
  road_crack: [
    'Nứt nhỏ, chân chim: trám vết nứt bằng nhựa đường hoặc vật liệu chuyên dụng để nước không thấm xuống nền',
    'Nứt dài, rộng: cắt mở rộng rồi trám kín; theo dõi xem vết nứt có lan rộng không',
    'Nứt kèm lún, sụp: rào chắn ngay, khảo sát nền đường và cống ngầm (có thể sắp sụt), xử lý như sụt lún',
    'Khi model AI chưa học vết nứt thì báo cáo phải duyệt tay: nên duyệt sớm và thu thập ảnh để huấn luyện thêm cho AI'
  ]
};

// ===================== HÀM PHỤ =====================

const msCua = (x) => {
  if (!x) return null;
  const t = new Date(x).getTime();
  return Number.isNaN(t) ? null : t;
};
const hai = (n) => String(n).padStart(2, '0');
const gioVN = (ms) => new Date(ms + LECH_GIO_VN);
const gioPhut = (ms) => {
  const d = gioVN(ms);
  return `${hai(d.getUTCHours())}:${hai(d.getUTCMinutes())} ${hai(d.getUTCDate())}/${hai(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
};
const phanTram = (x) => (x === null || x === undefined ? 'chưa có' : `${Math.round(x * 100)}%`);
const thoiGian = (gio) => {
  if (gio === null || gio === undefined) return 'chưa có';
  if (gio < 1) return `${Math.max(1, Math.round(gio * 60))} phút`;
  if (gio < 48) return `${Math.round(gio)} giờ`;
  return `${Math.round(gio / 24)} ngày`;
};
const mucCua = (i) => i.severity || i.ai_severity || 'none';
// [PHIÊN 21] Đang xử lý / chờ nghiệm thu cũng là đang mở
const { TRANG_THAI_MO, hanXuLy, daQuaHan } = require('../config/incidentFlow');
const laDangMo = (i) => TRANG_THAI_MO.includes(i.status);

// Sự cố đã duyệt mà chưa xử lý quá hạn đề xuất (Nguy hiểm 24 giờ, Cao 3 ngày, TB 5 ngày, Thấp 7 ngày)
const soGioQuaHan = (i, now) => {
  if (!daQuaHan(i, now)) return 0;
  return (now - hanXuLy(i)) / MOT_GIO;
};

// Tên đường từ địa chỉ: "80/68 Dương Quảng Hàm, An Nhơn, ..." -> "Dương Quảng Hàm"
// Bỏ số nhà; bỏ chữ "Đường" ở đầu để gộp "Đường Lê Lợi" với "Lê Lợi"; gặp phường/quận trước thì không có tên đường
const LA_HANH_CHINH = /^(phường|xã|thị trấn|quận|huyện|thị xã|thành phố|tp\.?|tỉnh|việt nam|vietnam|viet nam|hồ chí minh|ho chi minh|hà nội)(?=[\s,.]|$)/i;
const SO_NHA = /^(số\s*)?\d+[a-zA-Z]?(\s*[/-]\s*\d+[a-zA-Z]?)*\s*/i;
const tenDuong = (diaChi) => {
  const phan = String(diaChi || '').split(',').map(s => s.trim()).filter(Boolean);
  for (const p of phan.slice(0, 2)) {
    if (LA_HANH_CHINH.test(p)) return null;
    let ten = p.replace(SO_NHA, '').trim();
    if (!/\p{L}/u.test(ten)) continue; // chỉ có số nhà, xét phần tiếp theo
    ten = ten.replace(/^(đường|duong|đ\.)\s+/i, '').replace(/\s+/g, ' ');
    if (ten.length >= 2) return ten;
  }
  return null;
};
exports.tenDuong = tenDuong;

// ===================== 1. SỐ LIỆU CHO TRỢ LÝ =====================

// Địa chỉ mới nhất (khác rỗng) của mỗi sự cố. reports đã xếp mới nhất trước (dashboardData)
const diaChiTheoSuCo = (reports) => {
  const m = new Map();
  reports.forEach(r => {
    const k = String(r.incident_id);
    if (r.address_text && !m.has(k)) m.set(k, r.address_text);
  });
  return m;
};

// ĐIỂM NÓNG: tuyến đường có từ 2 sự cố của kỳ đang xem mà CHƯA XỬ LÝ trở lên, xếp theo điểm rủi ro
// Điểm = Σ trọng số mức độ × (1 + log2(số người báo)) + 2 nếu sự cố đã quá hạn
const tinhDiemNong = (incidents, diaChi, now) => {
  const nhom = new Map();
  incidents.filter(laDangMo).forEach(i => {
    const dc = diaChi.get(String(i._id)) || '';
    const duong = tenDuong(dc);
    if (!duong) return;
    const kv = khuVuc(dc);
    const key = `${duong.toLowerCase()}|${kv}`;
    const g = nhom.get(key) || {
      street: duong, area: kv, open: 0, pending_review: 0, danger: 0, high: 0, overdue: 0,
      reports: 0, still_votes: 0, by_category: {}, oldest_days: 0, score: 0, incident_ids: []
    };
    const muc = mucCua(i);
    const quaHan = soGioQuaHan(i, now) > 0;
    g.open++;
    if (i.status === 'pending_review') g.pending_review++;
    if (muc === 'danger') g.danger++;
    if (muc === 'high') g.high++;
    if (quaHan) g.overdue++;
    g.reports += i.report_count || 1;
    g.still_votes += i.still_count || 0;
    g.by_category[i.category_code] = (g.by_category[i.category_code] || 0) + 1;
    g.oldest_days = Math.max(g.oldest_days, (now - (msCua(i.created_at) || now)) / MOT_NGAY);
    g.score += TRONG_SO_MUC[muc] * (1 + Math.log2(Math.max(1, i.report_count || 1))) + (quaHan ? 2 : 0);
    g.incident_ids.push(String(i._id));
    nhom.set(key, g);
  });
  return [...nhom.values()]
    .filter(g => g.open >= 2)
    .sort((a, b) => b.score - a.score || b.open - a.open)
    .slice(0, 8)
    .map(g => ({
      ...g,
      oldest_days: Math.round(g.oldest_days * 10) / 10,
      score: Math.round(g.score * 10) / 10,
      incident_ids: g.incident_ids.slice(0, 10)
    }));
};

// ƯU TIÊN XỬ LÝ: sự cố đang mở xếp theo điểm ưu tiên
// Điểm = mức độ (Nguy hiểm 100 · Cao 60 · TB 30 · Thấp 10 · chưa có 25) + 50 nếu quá hạn
//      + 5 × số người báo (tối đa 10) + 2 × số ngày tồn (tối đa 30) + 3 × (phiếu "Vẫn còn" − "Đã hết")
const tinhUuTien = (incidents, diaChi, now) => incidents
  .filter(laDangMo)
  .map(i => {
    const muc = mucCua(i);
    const quaHan = soGioQuaHan(i, now);
    const tuoi = (now - (msCua(i.created_at) || now)) / MOT_NGAY;
    const diem = DIEM_MUC[muc] + (quaHan > 0 ? 50 : 0) + Math.min(i.report_count || 1, 10) * 5 +
      Math.min(tuoi, 30) * 2 + ((i.still_count || 0) - (i.gone_count || 0)) * 3;
    const lyDo = [];
    if (muc !== 'none') lyDo.push(`mức ${TEN_MUC[muc]}`);
    if (quaHan > 0) lyDo.push(`quá hạn ${thoiGian(quaHan)}`);
    if ((i.report_count || 1) >= 2) lyDo.push(`${i.report_count} người báo`);
    if (i.status === 'pending_review') lyDo.push(`chờ duyệt ${thoiGian(tuoi * 24)}`);
    else lyDo.push(`tồn ${thoiGian(tuoi * 24)}`);
    if ((i.still_count || 0) > 0) lyDo.push(`${i.still_count} người xác nhận vẫn còn`);
    const dc = diaChi.get(String(i._id)) || '';
    return {
      id: String(i._id),
      category_code: i.category_code,
      severity: muc === 'none' ? null : muc,
      status: i.status,
      street: tenDuong(dc),
      area: khuVuc(dc),
      address: dc.split(',').slice(0, 2).join(',').trim(),
      report_count: i.report_count || 1,
      reasons: lyDo,
      score: Math.round(diem)
    };
  })
  .sort((a, b) => b.score - a.score)
  .slice(0, 6);

// Số báo cáo theo loại trong 2 kỳ để phát hiện loại tăng đột biến
const theoLoaiHaiKy = (reports, ky) => {
  const tu = msCua(ky.from);
  const den = msCua(ky.to) + 1;
  const tuT = msCua(ky.previous_from);
  const denT = msCua(ky.previous_to) + 1;
  const dem = {};
  LOAI.forEach(l => { dem[l] = { now: 0, prev: 0 }; });
  reports.forEach(r => {
    const t = msCua(r.created_at);
    if (!dem[r.category_code] || t === null) return;
    if (t >= tu && t < den) dem[r.category_code].now++;
    else if (t >= tuT && t < denT) dem[r.category_code].prev++;
  });
  return dem;
};

// Khung 3 giờ có nhiều báo cáo nhất
const gioCaoDiem = (theoGio) => {
  if (!Array.isArray(theoGio) || theoGio.every(x => !x)) return null;
  let tot = 0;
  let max = -1;
  for (let h = 0; h < 24; h++) {
    const tong = theoGio[h] + theoGio[(h + 1) % 24] + theoGio[(h + 2) % 24];
    if (tong > max) { max = tong; tot = h; }
  }
  return { from: tot, to: (tot + 3) % 24, count: max };
};

// ĐỀ XUẤT THEO LUẬT: mỗi đề xuất có mức (critical / warning / info), vấn đề và việc nên làm
const taoDeXuat = ({ d, diemNong, uuTien, loaiHaiKy, incidents, now }) => {
  const ds = [];
  const b = d.backlog;
  const k = d.kpis;
  const ai = d.ai;
  const caoDiem = gioCaoDiem(d.distribution?.by_hour);

  if (b.overdue_danger > 0) {
    const noi = uuTien.filter(p => p.severity === 'danger' && p.reasons.some(x => x.startsWith('quá hạn')))
      .slice(0, 3).map(p => (p.street ? `đường ${p.street}` : p.area)).filter(Boolean);
    ds.push({
      level: 'critical',
      title: `${b.overdue_danger} sự cố Nguy hiểm quá ${HAN_XU_LY_GIO.danger} giờ chưa xử lý`,
      action: `Điều đội xử lý ngay trong hôm nay${noi.length ? `, trước hết tại: ${[...new Set(noi)].join(', ')}` : ''}; ` +
        'trong lúc chờ phải có rào chắn, biển cảnh báo tại chỗ'
    });
  }
  const quaHanKhac = b.overdue - b.overdue_danger;
  if (quaHanKhac > 0) {
    ds.push({
      level: 'warning',
      title: `${quaHanKhac} sự cố khác đã quá hạn xử lý (Cao ${HAN_XU_LY_GIO.high} giờ, Trung bình ${HAN_XU_LY_GIO.medium / 24} ngày, Thấp ${HAN_XU_LY_GIO.low / 24} ngày)`,
      action: 'Lên lịch xử lý trong tuần, gộp các điểm gần nhau để điều một đội làm cả tuyến'
    });
  }
  diemNong.filter(g => g.open >= 3).slice(0, 2).forEach(g => {
    const loaiChinh = Object.entries(g.by_category).sort((x, y) => y[1] - x[1])[0][0];
    ds.push({
      level: g.danger > 0 ? 'critical' : 'warning',
      title: `Đường ${g.street} (${g.area}) có ${g.open} sự cố chưa xử lý` +
        `${g.danger ? `, ${g.danger} nguy hiểm` : ''}`,
      action: `Khảo sát cả tuyến, sửa theo đoạn thay vì vá từng điểm; chủ yếu là ${TEN_LOAI_THUONG[loaiChinh]}` +
        (loaiChinh === 'pothole' ? ', kiểm tra thoát nước mặt đường' : '')
    });
  });
  if (b.pending_review >= 5 || (b.oldest_pending_hours || 0) > 24) {
    ds.push({
      level: (b.oldest_pending_hours || 0) > 48 ? 'warning' : 'info',
      title: `${b.pending_review} sự cố đang chờ duyệt, lâu nhất ${thoiGian(b.oldest_pending_hours)}`,
      action: caoDiem
        ? `Bố trí thêm người duyệt khung ${caoDiem.from}:00–${caoDiem.to}:00 (giờ người dân gửi nhiều nhất)`
        : 'Bố trí thêm người duyệt để rút ngắn thời gian chờ'
    });
  }
  Object.entries(loaiHaiKy).forEach(([loai, x]) => {
    if (x.now >= 5 && x.now >= x.prev * 1.5 && x.now - x.prev >= 3) {
      ds.push({
        level: 'warning',
        // Kỳ trước quá ít thì % không có ý nghĩa, chỉ nêu số
        title: `Báo cáo ${TEN_LOAI_THUONG[loai]} tăng ${x.prev >= 5 ? `${Math.round((x.now / x.prev - 1) * 100)}%` : 'mạnh'} ` +
          `(${x.prev} → ${x.now})`,
        action: loai === 'pothole' || loai === 'road_crack'
          ? 'Kiểm tra chất lượng mặt đường sau mưa và các tuyến xe tải nặng, chuẩn bị vật tư vá đường'
          : loai === 'fallen_tree'
            ? 'Rà soát cây xanh có nguy cơ đổ, tỉa cành trên các tuyến chính'
            : 'Rà soát các khu vực có công trình đào đường, cống ngầm, đường ống cấp nước (nguyên nhân hay gặp của sụt lún)'
      });
    }
  });
  const nutChoDuyet = incidents.filter(i => i.category_code === 'road_crack' && i.status === 'pending_review').length;
  if (nutChoDuyet >= 3 && !LOAI_AI.includes('road_crack')) {
    ds.push({
      level: 'info',
      title: `${nutChoDuyet} sự cố nứt đường đang chờ duyệt tay`,
      action: 'AI chưa nhận diện được vết nứt: nên duyệt sớm và lưu ảnh lại để huấn luyện thêm cho AI'
    });
  }
  const tu = ai.auto_approval;
  if (tu && tu.auto >= 5 && tu.overturned / tu.auto > 0.1) {
    ds.push({
      level: 'warning',
      title: `${tu.overturned}/${tu.auto} báo cáo AI tự duyệt bị kiểm duyệt viên lật lại`,
      action: 'Cân nhắc nâng ngưỡng tin cậy để AI tự duyệt, hoặc kiểm tra lại những loại AI hay nhầm'
    });
  }
  if (ai.category.samples >= 10 && ai.category.accuracy !== null && ai.category.accuracy < 0.7) {
    ds.push({
      level: 'info',
      title: `AI chỉ nhận đúng loại ${phanTram(ai.category.accuracy)} báo cáo`,
      action: 'Bổ sung ảnh thực tế đã duyệt vào dữ liệu huấn luyện AI'
    });
  }
  const s = d.submission;
  if (s.started >= 5 && s.completion_rate !== null && s.completion_rate < 0.6 && s.biggest_drop) {
    ds.push({
      level: 'info',
      title: `Chỉ ${phanTram(s.completion_rate)} lượt người dân gửi phản ánh thành công`,
      action: `Người dân hay dừng trước bước "${s.biggest_drop.label}": nên đơn giản hóa bước này`
    });
  }
  const tg = k.avg_resolve_hours;
  if (tg && tg.value !== null && tg.previous && tg.value > tg.previous * 1.3) {
    ds.push({
      level: 'warning',
      title: `Thời gian xử lý trung bình tăng lên ${thoiGian(tg.value)} (trước ${thoiGian(tg.previous)})`,
      action: 'Kiểm tra năng lực đội xử lý, ưu tiên các sự cố tồn lâu'
    });
  }
  d.areas.filter(a => a.area !== 'Chưa rõ' && a.received >= 5 && a.resolve_rate !== null && a.resolve_rate < 0.3)
    .slice(0, 1)
    .forEach(a => {
      ds.push({
        level: 'info',
        title: `${a.area}: mới xử lý ${phanTram(a.resolve_rate)} báo cáo (${a.open} còn tồn)`,
        action: 'Làm việc với đơn vị duy tu phụ trách khu vực này về tiến độ'
      });
    });
  if (!ds.length) {
    ds.push({ level: 'good', title: 'Chưa thấy vấn đề nổi bật trong kỳ', action: 'Tiếp tục theo dõi các sự cố mới' });
  }
  const thuTu = { critical: 0, warning: 1, info: 2, good: 3 };
  return ds.sort((x, y) => thuTu[x.level] - thuTu[y.level]).slice(0, 6);
};

// TẠO NGỮ CẢNH: số liệu kỳ đang xem (giống dashboard) + điểm nóng + ưu tiên + đề xuất
exports.taoNguCanh = ({ reports, incidents, users, sessions, now = Date.now(), ky = {} }) => {
  const d = tinhDashboard({ reports, incidents, users, sessions, now, ...ky });
  const diaChi = diaChiTheoSuCo(reports);
  // [DF_16] Điểm nóng theo KỲ ĐANG XEM: chỉ tính sự cố phát sinh trong kỳ (và còn chưa xử lý)
  const tuKy = msCua(d.period.from);
  const denKy = msCua(d.period.to);
  const trongKy = incidents.filter(i => {
    const t = msCua(i.created_at);
    return t !== null && t >= tuKy && t <= denKy;
  });
  const diemNong = tinhDiemNong(trongKy, diaChi, now);
  const uuTien = tinhUuTien(incidents, diaChi, now);
  const loaiHaiKy = theoLoaiHaiKy(reports, d.period);
  const deXuat = taoDeXuat({ d, diemNong, uuTien, loaiHaiKy, incidents, now });
  return { now, d, diemNong, uuTien, loaiHaiKy, deXuat, caoDiem: gioCaoDiem(d.distribution?.by_hour) };
};

// ===================== 2. VĂN BẢN SỐ LIỆU GỬI CHO GEMINI =====================

const soVoiCua = (p) => (['month', 'compare'].includes(p.kind)
  ? (p.same_period ? `cùng kỳ ${p.previous_label}` : p.previous_label)
  : p.previous_label);

const dongKpi = (ten, kpi, dinhDang = (x) => x) =>
  `${ten}: ${kpi.value === null ? 'chưa có' : dinhDang(kpi.value)} (kỳ so sánh: ${kpi.previous === null ? 'chưa có' : dinhDang(kpi.previous)})`;

exports.vanBanSoLieu = (nc) => {
  const { d, diemNong, uuTien, loaiHaiKy, deXuat, caoDiem } = nc;
  const p = d.period;
  const k = d.kpis;
  const b = d.backlog;
  const ton = d.open_reports;
  const dong = [];
  dong.push(`THỜI ĐIỂM: ${gioPhut(nc.now)} (giờ Việt Nam)`);
  dong.push(`KỲ ĐANG XEM: ${p.label}, so với ${soVoiCua(p)}`);
  dong.push('');
  dong.push('TỔNG QUAN KỲ ĐANG XEM:');
  dong.push(`- ${dongKpi('Báo cáo nhận', k.reports)}`);
  dong.push(`- ${dongKpi('Báo cáo đã xử lý', k.reports_resolved)}`);
  dong.push(`- ${dongKpi('Sự cố mới', k.incidents)}; trong đó mức Nguy hiểm: ${k.danger.value}`);
  dong.push(`- ${dongKpi('Tỉ lệ báo cáo được duyệt', k.approval_rate, phanTram)}`);
  dong.push(`- ${dongKpi('Thời gian xử lý trung bình', k.avg_resolve_hours, thoiGian)}`);
  dong.push(`- ${dongKpi('Thời gian kiểm duyệt viên duyệt (trung vị)', k.median_review_hours, thoiGian)}`);
  dong.push(`- ${dongKpi('AI nhận đúng loại sự cố', k.ai_accuracy, phanTram)}`);
  dong.push(`- ${dongKpi('AI tự động duyệt', k.auto_rate, phanTram)}; bị kiểm duyệt viên lật lại: ${d.ai.auto_approval.overturned}`);
  dong.push(`- ${dongKpi('Người dân hoàn tất gửi phản ánh', k.submission_rate, phanTram)}`);
  dong.push(`- ${dongKpi('Người dân tham gia', k.active_reporters)}`);
  dong.push('');
  dong.push('THEO LOẠI SỰ CỐ (báo cáo nhận kỳ này / kỳ so sánh · đã xử lý · còn tồn):');
  d.by_category.forEach(c => {
    dong.push(`- ${TEN_LOAI[c.code] || c.code}: ${c.received} / ${loaiHaiKy[c.code]?.prev ?? 0} · ${c.resolved} · ${c.open}`);
  });
  dong.push('');
  dong.push('THEO KHU VỰC (báo cáo nhận · đã xử lý · còn tồn · nguy hiểm):');
  d.areas.forEach(a => dong.push(`- ${a.area}: ${a.received} · ${a.resolved} · ${a.open} · ${a.danger}`));
  dong.push('');
  dong.push('TỒN ĐỌNG HIỆN TẠI (không phụ thuộc kỳ):');
  dong.push(`- Báo cáo chưa xử lý: ${ton.total} (chờ duyệt ${ton.pending_review}, đã duyệt chờ xử lý ${ton.waiting}); ` +
    `theo mức: Nguy hiểm ${ton.by_severity.danger}, Cao ${ton.by_severity.high}, TB ${ton.by_severity.medium}, ` +
    `Thấp ${ton.by_severity.low}`);
  dong.push(`- Sự cố chờ duyệt: ${b.pending_review} (lâu nhất ${thoiGian(b.oldest_pending_hours)}); ` +
    `đã duyệt chờ xử lý: ${b.approved_open}; nguy hiểm đang mở: ${b.danger_open}`);
  dong.push(`- Quá hạn xử lý: ${b.overdue} (Nguy hiểm quá ${HAN_XU_LY_GIO.danger} giờ: ${b.overdue_danger}; ` +
    `hạn mức Cao ${HAN_XU_LY_GIO.high} giờ, Trung bình ${HAN_XU_LY_GIO.medium} giờ, Thấp ${HAN_XU_LY_GIO.low} giờ)`);
  dong.push('');
  dong.push(`ĐIỂM NÓNG ${p.label} - TUYẾN ĐƯỜNG CÓ TỪ 2 SỰ CỐ PHÁT SINH TRONG KỲ MÀ CHƯA XỬ LÝ (xếp theo mức rủi ro):`);
  if (!diemNong.length) dong.push('- Trong kỳ chưa có tuyến đường nào có từ 2 sự cố chưa xử lý');
  diemNong.forEach((g, i) => {
    const loai = Object.entries(g.by_category).map(([l, n]) => `${n} ${TEN_LOAI_THUONG[l] || l}`).join(', ');
    dong.push(`${i + 1}. Đường ${g.street} (${g.area}): ${g.open} sự cố (${loai}); nguy hiểm ${g.danger}, cao ${g.high}; ` +
      `${g.reports} lượt báo; quá hạn ${g.overdue}; chờ duyệt ${g.pending_review}; tồn lâu nhất ${thoiGian(g.oldest_days * 24)}`);
  });
  dong.push('');
  dong.push('SỰ CỐ NÊN ƯU TIÊN XỬ LÝ:');
  uuTien.forEach((x, i) => {
    dong.push(`${i + 1}. ${TEN_LOAI[x.category_code] || x.category_code} tại ${x.address || x.area}: ${x.reasons.join(', ')}`);
  });
  if (caoDiem) dong.push(`\nKHUNG GIỜ NGƯỜI DÂN GỬI NHIỀU NHẤT: ${caoDiem.from}:00–${caoDiem.to}:00 (${caoDiem.count} báo cáo)`);
  dong.push('');
  dong.push('ĐỀ XUẤT HỆ THỐNG TỰ TÍNH THEO LUẬT:');
  deXuat.forEach(x => dong.push(`- [${x.level}] ${x.title}. Nên: ${x.action}`));
  return dong.join('\n');
};

const vanBanKienThuc = () => Object.entries(CACH_XU_LY)
  .map(([loai, ds]) => `${TEN_LOAI[loai]}:\n${ds.map(x => `- ${x}`).join('\n')}`)
  .join('\n');

const huongDanHeThong = (nc) => `Bạn là "Trợ lý điều hành CityScan", trợ lý AI cho Ban quản lý hạ tầng giao thông đô thị.
CityScan: người dân chụp ảnh phản ánh sự cố đường sá (ổ gà, sụt lún, cây đổ, nứt đường), AI nhận diện ảnh và đánh giá mức độ, kiểm duyệt viên duyệt, đơn vị duy tu xử lý. Nhiều người báo cùng một chỗ được gộp thành một sự cố.

NGUYÊN TẮC:
1. Chỉ dựa vào DỮ LIỆU HỆ THỐNG và KIẾN THỨC XỬ LÝ SỰ CỐ bên dưới. Không bịa số liệu, tên đường, sự cố. Dữ liệu không có thì nói rõ "chưa có dữ liệu".
2. Trả lời bằng tiếng Việt, ngắn gọn, đi thẳng vào việc cần làm, dẫn số liệu cụ thể. Luôn đặt an toàn người tham gia giao thông lên trước.
3. Khi đề xuất, nêu rõ: làm gì, ở đâu, mức ưu tiên, cần phối hợp với ai (dùng tên chung như "đơn vị duy tu", "điện lực khu vực", không bịa tên cơ quan).
4. Định dạng: văn bản thường, mỗi ý một dòng bắt đầu bằng "• ", được in đậm bằng **...**. Không dùng bảng, không dùng tiêu đề #. Khoảng 200 chữ trừ khi được yêu cầu chi tiết.
5. Câu hỏi ngoài phạm vi quản lý sự cố hạ tầng: lịch sự từ chối và gợi ý câu hỏi phù hợp.
6. Bạn chỉ gợi ý; quyết định cuối cùng thuộc Ban quản lý.

=== DỮ LIỆU HỆ THỐNG ===
${exports.vanBanSoLieu(nc)}

=== KIẾN THỨC XỬ LÝ SỰ CỐ ===
${vanBanKienThuc()}`;

// ===================== 3. GỌI GEMINI =====================

const cacModel = () => [...new Set(
  `${process.env.GEMINI_MODEL || ''},${MODEL_MAC_DINH}`.split(',').map(s => s.trim()).filter(Boolean)
)];

// [PHIÊN 24] Tắt / giảm "suy nghĩ" để trả lời nhanh và tiết kiệm lượt miễn phí. Mỗi dòng model nhận
// tham số khác nhau (flash-lite 3.5 báo lỗi nếu gửi thinkingBudget = 0) -> lỗi 400 thì gửi lại không có tham số này
const cauHinhSuyNghi = (model) => {
  if (/flash-lite/.test(model) && !/2\.5/.test(model)) return null; // flash-lite mới: mặc định đã nhẹ
  if (/flash/.test(model)) return { thinkingBudget: 0 };
  return null;
};
exports.thongTinAI = () => ({
  enabled: Boolean(process.env.GEMINI_API_KEY),
  provider: 'Google Gemini',
  model: cacModel()[0]
});

const loiAI = (ma, chiTiet) => Object.assign(new Error(chiTiet || ma), { ma });

// lichSu: [{ role: 'user' | 'model', text }] (đã giới hạn ở controller)
const goiGemini = async ({ heThong, lichSu, cauHoi }) => {
  const khoa = process.env.GEMINI_API_KEY;
  if (!khoa) throw loiAI('no_key');
  const goc = process.env.GEMINI_API_URL || URL_GEMINI;
  const contents = [
    ...lichSu.map(t => ({ role: t.role === 'user' ? 'user' : 'model', parts: [{ text: t.text }] })),
    { role: 'user', parts: [{ text: cauHoi }] }
  ];
  let loiCuoi = loiAI('error');
  const guiYeuCau = (model, body) =>
    axios.post(`${goc}/models/${encodeURIComponent(model)}:generateContent`, body, {
      headers: { 'x-goog-api-key': khoa, 'Content-Type': 'application/json' },
      timeout: 30000
    });
  for (const model of cacModel()) {
    const body = {
      systemInstruction: { parts: [{ text: heThong }] },
      contents,
      generationConfig: { temperature: 0.4, maxOutputTokens: 1500 }
    };
    const suyNghi = cauHinhSuyNghi(model);
    if (suyNghi) body.generationConfig.thinkingConfig = suyNghi;
    try {
      let r;
      try {
        r = await guiYeuCau(model, body);
      } catch (e) {
        // Model không nhận tham số suy nghĩ: gửi lại không có tham số đó
        if (e.response?.status !== 400 || !body.generationConfig.thinkingConfig) throw e;
        delete body.generationConfig.thinkingConfig;
        r = await guiYeuCau(model, body);
      }
      const ung = r.data?.candidates?.[0];
      const text = (ung?.content?.parts || []).filter(x => x.text && !x.thought).map(x => x.text).join('').trim();
      if (text) return { text, model };
      loiCuoi = loiAI('empty', ung?.finishReason || r.data?.promptFeedback?.blockReason || 'không có nội dung');
    } catch (e) {
      const st = e.response?.status;
      const msg = e.response?.data?.error?.message || e.message;
      loiCuoi = loiAI(st === 429 ? 'quota' : (st === 401 || st === 403) ? 'key' : 'error', msg);
      console.error(`Lỗi gọi Gemini (${model}):`, st || '', msg);
      if (st === 401 || st === 403) break; // sai khóa API: đổi model cũng vô ích
    }
  }
  throw loiCuoi;
};

// ===================== 4. TRẢ LỜI BẰNG LUẬT (khi không dùng được Gemini) =====================

const boDau = (s) => String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/g, 'd').replace(/Đ/g, 'D').toLowerCase();

const vanBanDiemNong = (nc) => {
  if (!nc.diemNong.length) return `• Trong ${nc.d.period.label} chưa có tuyến đường nào có từ 2 sự cố chưa xử lý.`;
  return [`**Tuyến đường có nhiều sự cố chưa xử lý (${nc.d.period.label}):**`, ...nc.diemNong.slice(0, 5).map((g, i) => {
    const loai = Object.entries(g.by_category).map(([l, n]) => `${n} ${TEN_LOAI_THUONG[l]}`).join(', ');
    return `• **${i + 1}. Đường ${g.street}** (${g.area}): ${g.open} sự cố (${loai})` +
      `${g.danger ? `, ${g.danger} nguy hiểm` : ''}${g.overdue ? `, ${g.overdue} quá hạn` : ''}; ` +
      `tồn lâu nhất ${thoiGian(g.oldest_days * 24)}`;
  }), '• Nên khảo sát cả tuyến và sửa theo đoạn thay vì vá từng điểm.'].join('\n');
};

const vanBanUuTien = (nc) => {
  if (!nc.uuTien.length) return '• Không có sự cố nào đang chờ xử lý.';
  return ['**Nên xử lý trước:**', ...nc.uuTien.slice(0, 5).map((x, i) =>
    `• **${i + 1}. ${TEN_LOAI[x.category_code]}** tại ${x.address || x.area}: ${x.reasons.join(', ')}`)].join('\n');
};

const vanBanDeXuat = (nc) => ['**Đề xuất cho Ban quản lý:**', ...nc.deXuat.map(x =>
  `• ${x.level === 'critical' ? '🔴' : x.level === 'warning' ? '🟠' : x.level === 'good' ? '🟢' : '🔵'} ` +
  `**${x.title}**: ${x.action}`)].join('\n');

const vanBanCachXuLy = (loai) => {
  const ds = loai ? [loai] : Object.keys(CACH_XU_LY);
  return ds.map(l => [`**Xử lý ${TEN_LOAI_THUONG[l]}:**`, ...CACH_XU_LY[l].map(x => `• ${x}`)].join('\n')).join('\n\n');
};

const vanBanTomTat = (nc) => {
  const { d } = nc;
  const k = d.kpis;
  const p = d.period;
  const loaiNhieu = [...d.by_category].sort((a, b) => b.received - a.received)[0];
  const kvNhieu = d.areas.find(a => a.area !== 'Chưa rõ');
  const doi = k.reports.delta_pct;
  return [
    `**Tình hình ${p.label}** (so với ${soVoiCua(p)}):`,
    `• Nhận **${k.reports.value}** báo cáo${doi !== null ? ` (${doi >= 0 ? 'tăng' : 'giảm'} ${Math.round(Math.abs(doi) * 100)}%)` : ''}, ` +
      `đã xử lý ${k.reports_resolved.value}.`,
    `• Đang tồn **${d.open_reports.total}** báo cáo chưa xử lý, ${d.backlog.danger_open} sự cố nguy hiểm đang mở, ` +
      `${d.backlog.overdue} sự cố quá hạn.`,
    `• Thời gian xử lý trung bình: ${thoiGian(k.avg_resolve_hours.value)}; kiểm duyệt viên duyệt mất ${thoiGian(k.median_review_hours.value)}.`,
    `• AI nhận đúng loại ${phanTram(k.ai_accuracy.value)}, tự duyệt ${phanTram(k.auto_rate.value)} báo cáo.`,
    loaiNhieu && loaiNhieu.received ? `• Nhiều nhất: ${TEN_LOAI_THUONG[loaiNhieu.code]} (${loaiNhieu.received} báo cáo)` +
      `${kvNhieu ? `; khu vực nhiều nhất: ${kvNhieu.area} (${kvNhieu.received})` : ''}.` : null,
    nc.deXuat[0] ? `• Việc cần chú ý nhất: **${nc.deXuat[0].title}**.` : null
  ].filter(Boolean).join('\n');
};

const vanBanNhanLuc = (nc) => {
  const b = nc.d.backlog;
  const c = nc.caoDiem;
  return [
    '**Bố trí nhân lực:**',
    c ? `• Người dân gửi nhiều nhất khung ${c.from}:00–${c.to}:00 (${c.count} báo cáo): nên có người trực duyệt khung này.`
      : '• Chưa đủ dữ liệu về khung giờ gửi báo cáo.',
    `• Đang có ${b.pending_review} sự cố chờ duyệt (lâu nhất ${thoiGian(b.oldest_pending_hours)}) và ${b.approved_open} sự cố chờ đội xử lý.`,
    b.overdue ? `• ${b.overdue} sự cố đã quá hạn: ưu tiên đội xử lý cho các sự cố này trước.` : null,
    nc.diemNong[0] ? `• Gom việc theo tuyến: đường ${nc.diemNong[0].street} (${nc.diemNong[0].area}) có ${nc.diemNong[0].open} sự cố, ` +
      'điều một đội làm cả tuyến sẽ tiết kiệm thời gian di chuyển.' : null
  ].filter(Boolean).join('\n');
};

// Đoán ý câu hỏi bằng từ khóa (không dấu) rồi trả lời từ số liệu đã tính
const traLoiTheoLuat = (cauHoi, nc) => {
  const q = boDau(cauHoi);
  const loai = /o ga|ho tren/.test(q) ? 'pothole' : /sut lun|sut lo|sat lo|lun|sup/.test(q) ? 'land_subsidence'
    : /cay do|cay xanh|nhanh cay|cay nga|do cay/.test(q) ? 'fallen_tree' : /nut/.test(q) ? 'road_crack' : null;
  // Hỏi về 1 tuyến đường cụ thể
  const duong = nc.diemNong.find(g => q.includes(boDau(g.street)));
  if (duong) {
    const loaiChinh = Object.entries(duong.by_category).sort((x, y) => y[1] - x[1])[0][0];
    return [vanBanDiemNong({ ...nc, diemNong: [duong] }), '', vanBanCachXuLy(loaiChinh)].join('\n');
  }
  if (/cach|giai quyet|khac phuc|bien phap|sua chua/.test(q)) return vanBanCachXuLy(loai);
  if (/diem nong|duong nao|tuyen|nhieu su co|khu vuc nao/.test(q)) return vanBanDiemNong(nc);
  if (/uu tien|xu ly truoc|lam truoc|gap|khan cap/.test(q)) return vanBanUuTien(nc);
  if (/tom tat|tinh hinh|tong quan|bao cao|cuoc hop/.test(q)) return vanBanTomTat(nc);
  if (/nhan luc|bo tri|nguoi duyet|khung gio|truc|doi xu ly/.test(q)) return vanBanNhanLuc(nc);
  if (/de xuat|goi y|nen lam|khuyen nghi|can lam/.test(q)) return vanBanDeXuat(nc);
  return ['Câu này nằm ngoài số liệu sự cố mình đang có. Mình có thể giúp:',
    '• Điểm nóng: tuyến đường nhiều sự cố chưa xử lý',
    '• Sự cố nên ưu tiên xử lý hôm nay',
    '• Cách xử lý từng loại sự cố',
    '• Tóm tắt tình hình kỳ đang xem, bố trí nhân lực, đề xuất cho Ban quản lý'].join('\n');
};

// ===================== 5. HÀM CHÍNH =====================

const GHI_CHU = {
  no_key: 'Chưa cấu hình khóa Gemini (GEMINI_API_KEY) nên đang trả lời bằng gợi ý tự động từ số liệu.',
  key: 'Khóa Gemini không hợp lệ nên đang trả lời bằng gợi ý tự động từ số liệu.',
  quota: 'Gemini đã hết lượt miễn phí tạm thời nên đang trả lời bằng gợi ý tự động từ số liệu.',
  empty: 'Gemini không trả lời được câu này nên đang dùng gợi ý tự động từ số liệu.',
  error: 'Không kết nối được Gemini nên đang trả lời bằng gợi ý tự động từ số liệu.'
};

exports.traLoi = async ({ cauHoi, lichSu = [], nc }) => {
  try {
    const kq = await goiGemini({ heThong: huongDanHeThong(nc), lichSu, cauHoi });
    return { answer: kq.text, source: 'gemini', model: kq.model };
  } catch (e) {
    return {
      answer: traLoiTheoLuat(cauHoi, nc),
      source: 'rules',
      model: null,
      note: GHI_CHU[e.ma] || GHI_CHU.error
    };
  }
};

// Câu hỏi gợi ý cho Ban quản lý (bấm là hỏi)
exports.cauHoiGoiY = (nc) => {
  const ds = [
    'Những tuyến đường nào đang có nhiều sự cố chưa xử lý?',
    'Hôm nay nên ưu tiên xử lý sự cố nào trước?',
    'Tóm tắt tình hình kỳ này để báo cáo cuộc họp',
    'Đề xuất cho Ban quản lý dựa trên số liệu hiện tại',
    'Nên bố trí người duyệt và đội xử lý thế nào?',
    'Cách xử lý ổ gà và nứt đường hiệu quả?'
  ];
  if (nc.diemNong[0]) ds.splice(1, 0, `Phân tích đường ${nc.diemNong[0].street} và đề xuất cách xử lý`);
  return ds;
};

exports.CACH_XU_LY = CACH_XU_LY;
exports.traLoiTheoLuat = traLoiTheoLuat;
