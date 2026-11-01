// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH CHO BAN QUẢN LÝ
// [PHIÊN 14B] Lọc theo Tháng/Năm (hoặc 7/30 ngày), thẻ chính có biểu đồ tròn, xu hướng 2 đường theo tháng,
//             báo cáo theo loại và theo khu vực, tiến độ người dân gửi phản ánh (thanh %)
//
// File này CHỈ TÍNH TOÁN trên các mảng dữ liệu, KHÔNG gọi database:
//   - dễ kiểm thử (đưa dữ liệu mẫu vào là ra kết quả)
//   - dễ giải thích công thức khi bảo vệ khóa luận
// dashboardController.js lấy dữ liệu từ MongoDB rồi gọi tinhDashboard(...)
//
// Quy ước giờ: mọi mốc ngày/tháng tính theo giờ Việt Nam (UTC+7), không phụ thuộc giờ của máy chủ

const LOAI = ['pothole', 'flood', 'landslide', 'fallen_tree', 'other'];
const LOAI_AI = ['pothole', 'flood', 'landslide', 'fallen_tree']; // 4 lớp model YOLO học được
const MUC = ['low', 'medium', 'high', 'danger'];

const MOT_PHUT = 60 * 1000;
const MOT_GIO = 60 * MOT_PHUT;
const MOT_NGAY = 24 * MOT_GIO;
const LECH_GIO_VN = 7 * MOT_GIO;

// Hạn xử lý đề xuất (SLA) cho sự cố đã duyệt mà chưa xử lý xong
const HAN_XU_LY_GIO = { danger: 24, high: 72 };

// Phiên gửi phản ánh không thao tác quá lâu thì coi là bỏ dở
const PHUT_BO_DO = 30;

// Các bước gửi phản ánh, mỗi bước 20% (khớp models/ReportSession.js)
const BUOC_GUI = [
  ['photo', 'Chụp / chọn ảnh'],
  ['ai', 'AI nhận diện ảnh'],
  ['category', 'Chọn loại & mức độ'],
  ['location', 'Xác định vị trí'],
  ['submitted', 'Gửi thành công']
];

// Khoảng nhanh (ngoài chế độ chọn tháng)
const KHOANG = {
  '7d': { ten: '7 ngày qua', soNgay: 7 },
  '30d': { ten: '30 ngày qua', soNgay: 30 },
  '90d': { ten: '90 ngày qua', soNgay: 90 },
  '12m': { ten: '12 tháng qua', soThang: 12 }
};

// ===================== HÀM PHỤ =====================

const msCua = (x) => {
  if (!x) return null;
  const t = new Date(x).getTime();
  return Number.isNaN(t) ? null : t;
};

// x có nằm trong [a, b) không
const trong = (x, a, b) => {
  const t = msCua(x);
  return t !== null && t >= a && t < b;
};

const tiLe = (tu, mau) => (mau ? tu / mau : null);

const trungVi = (ds) => {
  if (!ds.length) return null;
  const s = [...ds].sort((a, b) => a - b);
  const giua = Math.floor(s.length / 2);
  return s.length % 2 ? s[giua] : (s[giua - 1] + s[giua]) / 2;
};

const trungBinh = (ds) => (ds.length ? ds.reduce((a, b) => a + b, 0) / ds.length : null);

const soGio = (tu, den) => (msCua(den) - msCua(tu)) / MOT_GIO;

const hai = (n) => String(n).padStart(2, '0');

// Ngày giờ theo giờ Việt Nam: dịch +7 giờ rồi đọc bằng getUTC...
const gioVN = (ms) => new Date(ms + LECH_GIO_VN);

const dauNgayVN = (ms) => Math.floor((ms + LECH_GIO_VN) / MOT_NGAY) * MOT_NGAY - LECH_GIO_VN;

// Ngày 1 của tháng (thang: 1-12, được phép tràn, vd 0 = tháng 12 năm trước) theo giờ VN
const dauThang = (nam, thang) => Date.UTC(nam, thang - 1, 1) - LECH_GIO_VN;

// Mức dùng để thống kê: mức admin chốt, chưa chốt thì lấy mức AI gợi ý
const mucCua = (suCo) => (suCo ? suCo.severity || suCo.ai_severity || 'none' : 'none');

// KHU VỰC từ địa chỉ app ghép: "số nhà + đường, phường, quận, thành phố" (address_service.dart)
// Bỏ phần quốc gia / tỉnh thành ở cuối, lấy phần Quận/Huyện; không có thì lấy phần cuối còn lại
// (địa chỉ sau sáp nhập 2025 có thể chỉ còn Phường)
const LA_QUOC_GIA = /^(việt nam|viet nam|vietnam)$/i;
const LA_TINH_THANH = /^(thành phố hồ chí minh|tp\.? ?hcm|tp\.? ?hồ chí minh|hồ chí minh|ho chi minh( city)?|thành phố (?!thủ đức).+|tỉnh .+|hà nội)$/i;
const LA_QUAN = /^(quận|huyện|thị xã|thành phố thủ đức|tp\.? ?thủ đức)\b/i;
const khuVuc = (diaChi) => {
  const phan = String(diaChi || '').split(',').map(s => s.trim()).filter(Boolean);
  while (phan.length && (LA_QUOC_GIA.test(phan.at(-1)) || LA_TINH_THANH.test(phan.at(-1)) ||
    /^\d{5,6}$/.test(phan.at(-1)))) {
    phan.pop();
  }
  let kq = phan.find(p => LA_QUAN.test(p)) || (phan.length >= 2 ? phan.at(-1) : null);
  if (!kq) return 'Chưa rõ';
  kq = kq.replace(/^quận\s+(?=\D)/i, ''); // "Quận Bình Thạnh" -> "Bình Thạnh", giữ "Quận 3"
  return kq;
};

// Kết quả AI của 1 báo cáo (AI chấm SAU khi gửi). Đọc theo lý do mà aiService.tinhDiemTinCay đã ghi:
//   matched: khớp loại khai · wrong_type: thấy vật thể khác loại · no_detection: không thấy sự cố
//   unsupported: loại "Khác" · failed: AI lỗi · not_scored: chưa chấm
const ketQuaAI = (r) => {
  if (r.ai_confidence_score === null || r.ai_confidence_score === undefined) return 'not_scored';
  const lyDo = r.ai_reason || '';
  if (lyDo.startsWith('AI xác nhận')) return 'matched';
  if (lyDo.startsWith('AI phát hiện')) return 'wrong_type';
  if (lyDo.startsWith('AI không phát hiện')) return 'no_detection';
  if (lyDo.startsWith('AI không nhận diện')) return 'unsupported';
  if (lyDo.startsWith('AI không phân tích')) return 'failed';
  const doan = String(r.ai_predicted_category || '').toLowerCase();
  if (!doan) return 'no_detection';
  return doan === r.category_code ? 'matched' : 'wrong_type';
};

// So sánh 2 giá trị: thay đổi tuyệt đối + thay đổi tương đối (%)
const soSanh = (hienTai, truoc) => ({
  value: hienTai,
  previous: truoc,
  delta: hienTai !== null && truoc !== null ? hienTai - truoc : null,
  delta_pct: hienTai !== null && truoc ? (hienTai - truoc) / truoc : null
});

// ===================== KỲ THỐNG KÊ =====================
// month = 'YYYY-MM' -> theo tháng; range = '7d' | '30d' | ... -> khoảng nhanh; không có gì -> tháng này.
// Kỳ trước: tháng đang chạy thì so với CÙNG SỐ NGÀY đầu tháng trước; tháng đã qua thì so cả tháng trước;
// khoảng nhanh thì so khoảng dài bằng nhau nằm liền trước
const xacDinhKy = (now, range, month) => {
  const homNay = gioVN(now);
  const namNay = homNay.getUTCFullYear();
  const thangNay = homNay.getUTCMonth() + 1;

  if (KHOANG[range] && !month) {
    const c = KHOANG[range];
    const tu = c.soThang
      ? dauThang(namNay, thangNay - (c.soThang - 1))
      : dauNgayVN(now) - (c.soNgay - 1) * MOT_NGAY;
    const den = now + 1;
    return {
      kind: 'range', key: range, label: c.ten, previous_label: 'kỳ liền trước',
      year: namNay, month: null, same_period: false,
      tu, den, tuTruoc: tu - (den - tu), denTruoc: tu
    };
  }

  const m = /^(\d{4})-(\d{2})$/.exec(String(month || ''));
  let nam = m ? Number(m[1]) : namNay;
  let thang = m ? Number(m[2]) : thangNay;
  if (thang < 1 || thang > 12 || dauThang(nam, thang) > now) {
    nam = namNay;
    thang = thangNay;
  }
  const tu = dauThang(nam, thang);
  const cuoiThang = dauThang(nam, thang + 1);
  const dangChay = cuoiThang > now;
  const den = Math.min(cuoiThang, now + 1);
  const tuTruoc = dauThang(nam, thang - 1);
  const denTruoc = dangChay ? Math.min(tuTruoc + (den - tu), tu) : tu;
  const t = gioVN(tuTruoc);
  return {
    kind: 'month', key: `${nam}-${hai(thang)}`,
    label: `tháng ${thang}/${nam}`,
    previous_label: `tháng ${t.getUTCMonth() + 1}/${t.getUTCFullYear()}`,
    year: nam, month: thang, same_period: dangChay,
    tu, den, tuTruoc, denTruoc
  };
};

// ===================== TÍNH TOÁN CHÍNH =====================

exports.KHOANG = KHOANG;
exports.ketQuaAI = ketQuaAI;
exports.khuVuc = khuVuc;

// Lý do AI KHÔNG tự duyệt (report.auto_decision, ghi ở reportController.xetTuDuyet)
const LY_DO_KHONG_TU_DUYET = ['no_detection', 'category_mismatch', 'low_confidence', 'unsupported', 'ai_error'];

exports.tinhDashboard = ({ reports, incidents, users, sessions = [], now = Date.now(), range, month, knn = null }) => {
  const ky = xacDinhKy(now, range, month);
  const { tu, den, tuTruoc, denTruoc } = ky;

  const suCoTheoId = new Map(incidents.map(i => [String(i._id), i]));
  const nguoiTheoId = new Map(users.map(u => [String(u._id), u]));
  const suCoCua = (r) => suCoTheoId.get(String(r.incident_id));

  // Loại của báo cáo: loại admin chốt cho sự cố (nếu có), không thì loại người gửi khai
  const loaiCua = (r) => suCoCua(r)?.category_code || r.category_code;

  // Trạng thái hiện tại của 1 báo cáo, nhìn từ người dân:
  //   pending: chờ duyệt · waiting: đã duyệt, chờ xử lý · resolved: đã xử lý
  //   expired: tự hết hạn (ngập rút) · rejected: bị từ chối
  const trangThaiBaoCao = (r) => {
    if (r.status === 'rejected') return 'rejected';
    if (r.status === 'resolved') return 'resolved';
    if (r.status !== 'confirmed') return 'pending';
    const sc = suCoCua(r);
    if (sc?.status === 'resolved') return 'resolved';
    if (sc?.status === 'expired') return 'expired';
    return 'waiting';
  };

  // Phiên gửi phản ánh: đã gửi / đang làm / bỏ dở
  const trangThaiPhien = (s) => {
    if (s.steps?.submitted) return 'submitted';
    const hoatDong = msCua(s.last_active_at) ?? msCua(s.started_at);
    return now - hoatDong > PHUT_BO_DO * MOT_PHUT ? 'abandoned' : 'in_progress';
  };

  // [PHIÊN 14B] Báo cáo AI tự duyệt chưa được người kiểm lại -> KHÔNG dùng để chấm AI
  // (lấy kết quả của AI để chấm chính AI thì luôn đúng 100%, số liệu sẽ bị thổi phồng)
  const nguoiDaXet = (r) => !r.auto_approved;

  // AI nhận đúng loại: so loại AI đoán với loại admin chốt của sự cố.
  // Cùng định nghĩa với "AI nhận đúng loại" ở màn Tổng quan (getAdminStats) để 2 màn khớp số
  const danhGiaLoaiAI = (dsBaoCao) => {
    let xet = 0;
    let dung = 0;
    dsBaoCao.forEach(r => {
      if (r.status !== 'confirmed' || !nguoiDaXet(r)) return;
      if (r.ai_confidence_score === null || r.ai_confidence_score === undefined) return;
      const that = suCoCua(r)?.category_code;
      if (!that || that === 'other') return;
      xet++;
      if (String(r.ai_predicted_category || '').toLowerCase() === that) dung++;
    });
    return { xet, dung };
  };

  // ----- 1. Bộ chỉ số của 1 khoảng [a, b). Dùng cho kỳ này, kỳ trước và từng tháng -----
  const chiSo = (a, b) => {
    const bc = reports.filter(r => trong(r.created_at, a, b));
    const duyet = bc.filter(r => r.status === 'confirmed').length;
    const tuChoi = bc.filter(r => r.status === 'rejected').length;
    const scMoi = incidents.filter(i => trong(i.created_at, a, b));
    const scXuLy = incidents.filter(i => i.status === 'resolved' && trong(i.resolved_at, a, b));
    const idXuLy = new Set(scXuLy.map(i => String(i._id)));
    // Báo cáo được xử lý trong kỳ = báo cáo hợp lệ thuộc sự cố được đóng "Đã xử lý" trong kỳ
    const bcXuLy = reports.filter(r => r.status === 'confirmed' && idXuLy.has(String(r.incident_id)));
    const gioXuLy = scXuLy
      .filter(i => i.created_at)
      .map(i => soGio(i.created_at, i.resolved_at))
      .filter(h => h >= 0);
    // Thời gian QUẢN TRỊ VIÊN duyệt (bỏ sự cố AI tự duyệt: duyệt tức thì, không phản ánh tải công việc)
    const gioDuyet = incidents
      .filter(i => !i.auto_approved && trong(i.reviewed_at, a, b) && i.created_at)
      .map(i => soGio(i.created_at, i.reviewed_at))
      .filter(h => h >= 0);
    const ai = danhGiaLoaiAI(bc);
    const phien = sessions.filter(s => trong(s.started_at, a, b));
    const phienGui = phien.filter(s => s.steps?.submitted).length;
    // [PHIÊN 14B] Tỉ lệ AI tự duyệt trên các báo cáo AI đã xét
    const daXetDuyet = bc.filter(r => r.auto_decision);
    const tuDuyet = daXetDuyet.filter(r => r.auto_approved).length;

    return {
      reports: bc.length,
      reports_resolved: bcXuLy.length,
      incidents: scMoi.length,
      incidents_resolved: scXuLy.length,
      danger: scMoi.filter(i => mucCua(i) === 'danger').length,
      confirmed: duyet,
      rejected: tuChoi,
      approval_rate: tiLe(duyet, duyet + tuChoi),
      ai_accuracy: tiLe(ai.dung, ai.xet),
      ai_samples: ai.xet,
      avg_resolve_hours: trungBinh(gioXuLy),
      median_resolve_hours: trungVi(gioXuLy),
      median_review_hours: trungVi(gioDuyet),
      active_reporters: new Set(bc.map(r => String(r.user_id))).size,
      new_users: users.filter(u => trong(u.created_at, a, b)).length,
      sessions_started: phien.length,
      sessions_submitted: phienGui,
      submission_rate: tiLe(phienGui, phien.length),
      avg_progress: trungBinh(phien.map(s => s.progress || 0)),
      auto_approved: tuDuyet,
      auto_rate: tiLe(tuDuyet, daXetDuyet.length)
    };
  };

  const csKy = chiSo(tu, den);
  const csTruoc = chiSo(tuTruoc, denTruoc);
  const kpis = {};
  Object.keys(csKy).forEach(k => { kpis[k] = soSanh(csKy[k], csTruoc[k]); });

  const bcKy = reports.filter(r => trong(r.created_at, tu, den));
  const scKy = incidents.filter(i => trong(i.created_at, tu, den));

  // ----- 2. Thẻ chính: báo cáo nhận trong kỳ (chia theo trạng thái hiện tại) -----
  const theoTrangThai = { pending: 0, waiting: 0, resolved: 0, expired: 0, rejected: 0 };
  bcKy.forEach(r => { theoTrangThai[trangThaiBaoCao(r)]++; });

  // ----- 3. Thẻ chính: báo cáo đang tồn (đã nhận, chưa xử lý) - TẠI THỜI ĐIỂM HIỆN TẠI -----
  const bcTon = reports.filter(r => ['pending', 'waiting'].includes(trangThaiBaoCao(r)));
  const tonTheoMuc = { danger: 0, high: 0, medium: 0, low: 0, none: 0 };
  bcTon.forEach(r => { tonTheoMuc[mucCua(suCoCua(r))]++; });
  const open_reports = {
    total: bcTon.length,
    pending_review: bcTon.filter(r => trangThaiBaoCao(r) === 'pending').length,
    waiting: bcTon.filter(r => trangThaiBaoCao(r) === 'waiting').length,
    by_severity: tonTheoMuc
  };

  // ----- 4. Xu hướng theo tháng trong năm: báo cáo nhận và báo cáo đã xử lý (2 đường) -----
  const homNay = gioVN(now);
  const thangCuoi = ky.year === homNay.getUTCFullYear() ? homNay.getUTCMonth() + 1 : 12;
  const cacThang = [];
  for (let t = 1; t <= thangCuoi; t++) {
    const a = dauThang(ky.year, t);
    const b = Math.min(dauThang(ky.year, t + 1), now + 1);
    const cs = chiSo(a, b);
    cacThang.push({
      key: `${ky.year}-${hai(t)}`,
      label: `T${t}`,
      received: cs.reports,
      resolved: cs.reports_resolved,
      incidents: cs.incidents,
      approval_rate: cs.approval_rate,
      ai_accuracy: cs.ai_accuracy,
      auto_rate: cs.auto_rate
    });
  }

  // ----- 5. Báo cáo trong kỳ theo loại sự cố -----
  const by_category = LOAI.map(code => {
    const ds = bcKy.filter(r => loaiCua(r) === code);
    return {
      code,
      received: ds.length,
      resolved: ds.filter(r => trangThaiBaoCao(r) === 'resolved').length,
      open: ds.filter(r => ['pending', 'waiting'].includes(trangThaiBaoCao(r))).length
    };
  }).sort((a, b) => b.received - a.received);

  // ----- 6. Báo cáo trong kỳ theo khu vực (quận/huyện) -----
  const theoKhuVuc = new Map();
  bcKy.forEach(r => {
    const kv = khuVuc(r.address_text);
    const t = theoKhuVuc.get(kv) || { area: kv, received: 0, resolved: 0, open: 0, rejected: 0, danger: 0 };
    const tt = trangThaiBaoCao(r);
    t.received++;
    if (tt === 'resolved') t.resolved++;
    if (tt === 'pending' || tt === 'waiting') t.open++;
    if (tt === 'rejected') t.rejected++;
    if (tt !== 'rejected' && mucCua(suCoCua(r)) === 'danger') t.danger++;
    theoKhuVuc.set(kv, t);
  });
  let areas = [...theoKhuVuc.values()].sort((a, b) => b.received - a.received);
  const SO_KHU_VUC = 7;
  if (areas.length > SO_KHU_VUC) {
    const conLai = areas.slice(SO_KHU_VUC - 1);
    const gop = { area: 'Khu vực khác', received: 0, resolved: 0, open: 0, rejected: 0, danger: 0 };
    conLai.forEach(t => {
      ['received', 'resolved', 'open', 'rejected', 'danger'].forEach(k => { gop[k] += t[k]; });
    });
    areas = [...areas.slice(0, SO_KHU_VUC - 1), gop];
  }
  areas = areas.map(t => ({ ...t, resolve_rate: tiLe(t.resolved, t.received - t.rejected) }));

  // ----- 7. Tiến độ người dân gửi phản ánh (thanh %) -----
  const phienKy = sessions.filter(s => trong(s.started_at, tu, den));
  const phienTheoTT = { submitted: 0, in_progress: 0, abandoned: 0 };
  phienKy.forEach(s => { phienTheoTT[trangThaiPhien(s)]++; });
  const buoc = BUOC_GUI.map(([key, label]) => {
    const count = phienKy.filter(s => s.steps?.[key]).length;
    return { key, label, count, rate: tiLe(count, phienKy.length) };
  });
  // Phiên bỏ dở dừng ở mức bao nhiêu %
  const dungO = { 0: 0, 20: 0, 40: 0, 60: 0, 80: 0 };
  phienKy.filter(s => trangThaiPhien(s) === 'abandoned').forEach(s => {
    const p = Math.min(80, Math.floor((s.progress || 0) / 20) * 20);
    dungO[p]++;
  });
  // Bước người dùng hay bỏ nhất: bước có tỉ lệ rơi (so với bước trước) lớn nhất
  let buocRoiNhieu = null;
  for (let i = 1; i < buoc.length; i++) {
    const truoc = buoc[i - 1].count;
    const roi = truoc ? (truoc - buoc[i].count) / truoc : 0;
    if (roi > 0 && (!buocRoiNhieu || roi > buocRoiNhieu.drop)) {
      buocRoiNhieu = { key: buoc[i].key, label: buoc[i].label, drop: roi };
    }
  }
  const coAI = phienKy.filter(s => s.ai_status);
  const aiThay = coAI.filter(s => s.ai_status === 'detected');
  const daGuiCoGoiY = phienKy.filter(s => s.steps?.submitted && s.ai_label);
  const giuGoiY = daGuiCoGoiY.filter(s => s.kept_ai_suggestion === true).length;
  const submission = {
    started: phienKy.length,
    ...phienTheoTT,
    completion_rate: tiLe(phienTheoTT.submitted, phienKy.length),
    avg_progress: trungBinh(phienKy.map(s => s.progress || 0)),
    steps: buoc,
    abandoned_at: dungO,
    biggest_drop: buocRoiNhieu,
    abandon_minutes: PHUT_BO_DO,
    ai: {
      analyzed: coAI.length,
      detected: aiThay.length,
      no_detection: coAI.filter(s => s.ai_status === 'no_detection').length,
      error: coAI.filter(s => s.ai_status === 'error').length,
      detection_rate: tiLe(aiThay.length, coAI.length),
      avg_confidence: trungBinh(aiThay.filter(s => s.ai_confidence !== null).map(s => s.ai_confidence)),
      suggestion_samples: daGuiCoGoiY.length,
      kept_suggestion: giuGoiY,
      kept_rate: tiLe(giuGoiY, daGuiCoGoiY.length)
    },
    recent: [...phienKy]
      .sort((a, b) => (msCua(b.last_active_at) || 0) - (msCua(a.last_active_at) || 0))
      .slice(0, 8)
      .map(s => {
        const u = nguoiTheoId.get(String(s.user_id)) || {};
        const tiepTheo = BUOC_GUI.find(([k]) => !s.steps?.[k]);
        return {
          name: u.full_name || u.username || '(tài khoản đã xóa)',
          username: u.username || '',
          avatar_url: u.avatar_url || '',
          progress: s.progress || 0,
          status: trangThaiPhien(s),
          next_step: tiepTheo ? tiepTheo[1] : null,
          ai_status: s.ai_status || null,
          ai_label: s.ai_label || null,
          category_code: s.category_code || null,
          started_at: s.started_at,
          last_active_at: s.last_active_at
        };
      })
  };

  // ----- 8. Hiệu năng mô hình AI (chấm sau khi gửi, so với quyết định của quản trị viên) -----
  // Chỉ dùng báo cáo do QUẢN TRỊ VIÊN quyết định (bỏ báo cáo AI tự duyệt, xem mục 8e)
  const daXet = bcKy.filter(r => ['confirmed', 'rejected'].includes(r.status) && nguoiDaXet(r));
  const daDuyet = bcKy.filter(r => r.status === 'confirmed' && nguoiDaXet(r));

  // 8a. Ma trận nhầm lẫn loại sự cố: hàng = loại thật (admin chốt), cột = AI đoán
  const cotDoan = [...LOAI_AI, 'none'];
  const maTran = LOAI_AI.map(() => cotDoan.map(() => 0));
  daDuyet.forEach(r => {
    if (r.ai_confidence_score === null || r.ai_confidence_score === undefined) return;
    const hang = LOAI_AI.indexOf(suCoCua(r)?.category_code);
    if (hang < 0) return;
    const doan = String(r.ai_predicted_category || '').toLowerCase();
    const cot = LOAI_AI.includes(doan) ? LOAI_AI.indexOf(doan) : cotDoan.length - 1;
    maTran[hang][cot]++;
  });
  const tongCot = (c) => maTran.reduce((s, hang) => s + hang[c], 0);
  const theoLop = LOAI_AI.map((l, i) => {
    const support = maTran[i].reduce((a, b) => a + b, 0);
    const precision = tiLe(maTran[i][i], tongCot(i));
    const recall = tiLe(maTran[i][i], support);
    const f1 = precision !== null && recall !== null && precision + recall > 0
      ? (2 * precision * recall) / (precision + recall)
      : (support ? 0 : null);
    return { code: l, support, precision, recall, f1 };
  });
  const lopCoMau = theoLop.filter(c => c.support > 0 && c.f1 !== null);
  const soMauLoai = theoLop.reduce((s, c) => s + c.support, 0);
  const soDungLoai = LOAI_AI.reduce((s, l, i) => s + maTran[i][i], 0);

  // 8b. AI dùng như BỘ LỌC TỰ ĐỘNG: "AI khớp loại" coi là AI nói THẬT, so với quyết định của admin
  const loc = { tp: 0, fp: 0, fn: 0, tn: 0 };
  daXet.forEach(r => {
    const kq = ketQuaAI(r);
    if (!['matched', 'wrong_type', 'no_detection'].includes(kq)) return;
    const aiNoiThat = kq === 'matched';
    const adminDuyet = r.status === 'confirmed';
    if (aiNoiThat && adminDuyet) loc.tp++;
    else if (aiNoiThat) loc.fp++;
    else if (adminDuyet) loc.fn++;
    else loc.tn++;
  });
  const soLoc = loc.tp + loc.fp + loc.fn + loc.tn;

  // 8c. Mức độ: KNN gợi ý so với mức admin chốt (sự cố tạo trong kỳ, có đủ 2 mức).
  // Bỏ sự cố AI tự duyệt: mức của chúng chính là mức KNN, so với chính nó không có ý nghĩa
  const maTranMuc = MUC.map(() => MUC.map(() => 0));
  const lech = { exact: 0, within_one: 0, under: 0, over: 0, samples: 0 };
  scKy.forEach(i => {
    if (i.auto_approved) return;
    const a = MUC.indexOf(i.severity);
    const b = MUC.indexOf(i.ai_severity);
    if (a < 0 || b < 0) return;
    maTranMuc[a][b]++;
    lech.samples++;
    if (a === b) lech.exact++;
    if (Math.abs(a - b) <= 1) lech.within_one++;
    if (b < a) lech.under++; // AI đánh giá NHẸ hơn thực tế (nguy hiểm hơn)
    if (b > a) lech.over++;
  });

  // 8d. Điểm tin cậy AI: báo cáo thật có điểm cao hơn báo cáo bị từ chối không
  const diem = (trangThai) => bcKy
    .filter(r => r.status === trangThai && nguoiDaXet(r) && !['not_scored', 'failed'].includes(ketQuaAI(r)))
    .map(r => r.ai_confidence_score);
  const diemDuyet = diem('confirmed');
  const diemTuChoi = diem('rejected');

  const ai = {
    category: {
      accuracy: tiLe(soDungLoai, soMauLoai),
      samples: soMauLoai,
      macro_f1: lopCoMau.length ? trungBinh(lopCoMau.map(c => c.f1)) : null,
      per_class: theoLop,
      confusion: { actual: LOAI_AI, predicted: cotDoan, matrix: maTran }
    },
    severity: {
      ...lech,
      exact_rate: tiLe(lech.exact, lech.samples),
      within_one_rate: tiLe(lech.within_one, lech.samples),
      under_rate: tiLe(lech.under, lech.samples),
      over_rate: tiLe(lech.over, lech.samples),
      confusion: { levels: MUC, matrix: maTranMuc }
    },
    trust: {
      confirmed_avg: trungBinh(diemDuyet),
      rejected_avg: trungBinh(diemTuChoi),
      confirmed_samples: diemDuyet.length,
      rejected_samples: diemTuChoi.length
    },
    screening: {
      ...loc,
      samples: soLoc,
      accuracy: tiLe(loc.tp + loc.tn, soLoc),
      precision: tiLe(loc.tp, loc.tp + loc.fp),
      recall: tiLe(loc.tp, loc.tp + loc.fn),
      specificity: tiLe(loc.tn, loc.tn + loc.fp),
      auto_share: tiLe(loc.tp + loc.fp, soLoc) // phần khối lượng có thể tự duyệt nếu tin AI
    }
  };

  // 8e. [PHIÊN 14B] AI TỰ DUYỆT: AI nhận ra đúng loại người gửi chọn (tin cậy >= 50%) thì tự duyệt;
  // AI không nhận ra / người gửi đổi loại / tin cậy thấp thì chuyển quản trị viên.
  // "Bị lật lại" = AI đã tự duyệt nhưng quản trị viên kiểm tra sau và từ chối -> đo độ chính xác tự duyệt
  const bcAIXet = bcKy.filter(r => r.auto_decision);
  const bcTuDuyet = bcAIXet.filter(r => r.auto_approved);
  const biLatLai = bcTuDuyet.filter(r => r.status === 'rejected').length;
  const chuyenAdmin = bcAIXet.filter(r => !r.auto_approved);
  const theoLyDo = {};
  LY_DO_KHONG_TU_DUYET.forEach(k => { theoLyDo[k] = 0; });
  chuyenAdmin.forEach(r => {
    if (theoLyDo[r.auto_decision] !== undefined) theoLyDo[r.auto_decision]++;
  });
  const adminDaXuLy = chuyenAdmin.filter(r => ['confirmed', 'rejected'].includes(r.status));
  ai.auto_approval = {
    threshold: 0.5,
    decided: bcAIXet.length,
    auto: bcTuDuyet.length,
    manual: chuyenAdmin.length,
    auto_rate: tiLe(bcTuDuyet.length, bcAIXet.length),
    overturned: biLatLai,
    precision: tiLe(bcTuDuyet.length - biLatLai, bcTuDuyet.length),
    manual_reasons: theoLyDo,
    manual_confirmed: adminDaXuLy.filter(r => r.status === 'confirmed').length,
    manual_rejected: adminDaXuLy.filter(r => r.status === 'rejected').length,
    manual_pending: chuyenAdmin.length - adminDaXuLy.length,
    // Thời gian quản trị viên duyệt (trung vị, giờ) để so với AI duyệt tức thì
    admin_median_review_hours: csKy.median_review_hours
  };

  // 8f. [PHIÊN 14B] Mô hình KNN đánh giá mức độ nguy hiểm (tham số + kiểm định LOOCV)
  ai.knn = knn;

  // ----- 9. Phân bố trong kỳ -----
  const theoMuc = { danger: 0, high: 0, medium: 0, low: 0, none: 0 };
  scKy.forEach(i => { theoMuc[mucCua(i)]++; });
  const theoGio = new Array(24).fill(0);
  const theoThu = new Array(7).fill(0); // 0 = Thứ 2 ... 6 = Chủ nhật
  bcKy.forEach(r => {
    const d = gioVN(msCua(r.created_at));
    theoGio[d.getUTCHours()]++;
    theoThu[(d.getUTCDay() + 6) % 7]++;
  });
  const distribution = { by_severity: theoMuc, by_hour: theoGio, by_weekday: theoThu };

  // ----- 10. Tồn đọng sự cố (ảnh chụp TẠI THỜI ĐIỂM HIỆN TẠI, không theo kỳ) -----
  const dangMo = incidents.filter(i => ['pending_review', 'approved'].includes(i.status));
  const tuoi = { lt_1d: 0, d1_3: 0, d3_7: 0, gt_7d: 0 };
  dangMo.forEach(i => {
    const h = soGio(i.created_at, now);
    if (h < 24) tuoi.lt_1d++;
    else if (h < 72) tuoi.d1_3++;
    else if (h < 168) tuoi.d3_7++;
    else tuoi.gt_7d++;
  });
  const quaHan = dangMo.filter(i => {
    const han = HAN_XU_LY_GIO[i.severity];
    return i.status === 'approved' && han && i.reviewed_at && soGio(i.reviewed_at, now) > han;
  });
  const choDuyet = dangMo.filter(i => i.status === 'pending_review');
  const trangThai = { pending_review: 0, approved: 0, resolved: 0, rejected: 0, expired: 0 };
  incidents.forEach(i => { trangThai[i.status] = (trangThai[i.status] || 0) + 1; });
  const backlog = {
    pending_review: choDuyet.length,
    approved_open: dangMo.length - choDuyet.length,
    danger_open: dangMo.filter(i => i.severity === 'danger').length,
    aging: tuoi,
    oldest_pending_hours: choDuyet.length
      ? Math.max(...choDuyet.map(i => soGio(i.created_at, now)))
      : null,
    overdue: quaHan.length,
    overdue_danger: quaHan.filter(i => i.severity === 'danger').length,
    sla_hours: HAN_XU_LY_GIO,
    status: trangThai
  };

  // ----- 11. Bảng xếp hạng trong kỳ -----
  const diaChiTheoSuCo = new Map();
  reports.forEach(r => {
    const k = String(r.incident_id);
    if (r.address_text && !diaChiTheoSuCo.has(k)) diaChiTheoSuCo.set(k, r.address_text);
  });
  const DIEM_MUC = { none: 0, low: 1, medium: 2, high: 3, danger: 4 };
  const top_incidents = [...scKy]
    .sort((a, b) =>
      (b.report_count || 0) - (a.report_count || 0) ||
      DIEM_MUC[mucCua(b)] - DIEM_MUC[mucCua(a)])
    .slice(0, 5)
    .map(i => ({
      id: i._id,
      category_code: i.category_code,
      severity: i.severity || null, // mức quản trị viên chốt
      ai_severity: i.ai_severity || null, // mức AI gợi ý
      status: i.status,
      report_count: i.report_count || 0,
      address_text: diaChiTheoSuCo.get(String(i._id)) || '',
      created_at: i.created_at
    }));

  const theoNguoi = new Map();
  bcKy.forEach(r => {
    const k = String(r.user_id);
    const t = theoNguoi.get(k) || { total: 0, confirmed: 0, rejected: 0 };
    t.total++;
    if (r.status === 'confirmed') t.confirmed++;
    if (r.status === 'rejected') t.rejected++;
    theoNguoi.set(k, t);
  });
  const top_reporters = [...theoNguoi.entries()]
    .map(([id, t]) => {
      const u = nguoiTheoId.get(id) || {};
      return {
        id,
        name: u.full_name || u.username || '(tài khoản đã xóa)',
        username: u.username || '',
        avatar_url: u.avatar_url || '',
        ...t,
        approval_rate: tiLe(t.confirmed, t.confirmed + t.rejected)
      };
    })
    .sort((a, b) => b.confirmed - a.confirmed || b.total - a.total)
    .slice(0, 5);

  // ----- 12. Điểm nổi bật: câu tóm tắt tự động để đọc nhanh / thuyết trình -----
  const highlights = [];
  const pct = (x) => `${Math.round(Math.abs(x) * 100)}%`;
  const bcDoi = kpis.reports.delta_pct;
  const soVoi = ky.kind === 'month'
    ? (ky.same_period ? `cùng kỳ ${ky.previous_label}` : ky.previous_label)
    : 'kỳ liền trước';
  if (csTruoc.reports === 0 && csKy.reports > 0) {
    highlights.push({ type: 'info', text: `Nhận ${csKy.reports} báo cáo trong ${ky.label} (${soVoi} chưa có dữ liệu)` });
  } else if (csTruoc.reports < 5) {
    // Kỳ trước quá ít thì % thay đổi không có ý nghĩa, chỉ nêu số
    highlights.push({
      type: 'info',
      text: `Nhận ${csKy.reports} báo cáo trong ${ky.label} (${soVoi}: ${csTruoc.reports})`
    });
  } else if (bcDoi !== null && Math.abs(bcDoi) >= 0.05) {
    highlights.push({
      type: 'info',
      text: `Báo cáo nhận ${bcDoi > 0 ? 'tăng' : 'giảm'} ${pct(bcDoi)} so với ${soVoi} (${csTruoc.reports} → ${csKy.reports})`
    });
  } else if (csKy.reports > 0) {
    highlights.push({ type: 'info', text: `Nhận ${csKy.reports} báo cáo trong ${ky.label}, tương đương ${soVoi}` });
  }
  if (open_reports.total > 0) {
    highlights.push({
      type: open_reports.by_severity.danger > 0 ? 'warning' : 'info',
      text: `Đang tồn ${open_reports.total} báo cáo chưa xử lý` +
        (open_reports.by_severity.danger ? `, trong đó ${open_reports.by_severity.danger} thuộc sự cố Nguy hiểm` : '')
    });
  }
  if (submission.started >= 3) {
    highlights.push({
      type: (submission.completion_rate ?? 0) >= 0.7 ? 'good' : 'warning',
      text: `Người dân hoàn tất ${pct(submission.completion_rate ?? 0)} lượt gửi phản ánh` +
        (buocRoiNhieu ? `; hay dừng nhất trước bước "${buocRoiNhieu.label}"` : '')
    });
  }
  if (csKy.ai_accuracy !== null) {
    highlights.push({
      type: csKy.ai_accuracy >= 0.8 ? 'good' : 'warning',
      text: `AI nhận đúng loại sự cố ${pct(csKy.ai_accuracy)} (trên ${csKy.ai_samples} báo cáo quản trị viên đã xác nhận)`
    });
  }
  if (ai.auto_approval.decided >= 3) {
    const tu = ai.auto_approval;
    highlights.push({
      type: tu.overturned > 0 ? 'warning' : 'good',
      text: `AI tự duyệt ${pct(tu.auto_rate ?? 0)} báo cáo (${tu.auto}/${tu.decided}), ` +
        (tu.overturned ? `${tu.overturned} báo cáo bị quản trị viên lật lại` : 'chưa báo cáo nào bị lật lại')
    });
  }
  if (backlog.overdue_danger > 0) {
    highlights.push({
      type: 'critical',
      text: `${backlog.overdue_danger} sự cố Nguy hiểm đã duyệt quá ${HAN_XU_LY_GIO.danger} giờ chưa xử lý`
    });
  } else if (backlog.overdue > 0) {
    highlights.push({ type: 'warning', text: `${backlog.overdue} sự cố đã quá hạn xử lý đề xuất` });
  }
  if (areas.length && areas[0].received >= 3 && areas[0].area !== 'Chưa rõ') {
    highlights.push({
      type: 'info',
      text: `Khu vực nhiều báo cáo nhất: ${areas[0].area} (${areas[0].received} báo cáo)`
    });
  }

  // Các năm có dữ liệu (cho bộ chọn Năm)
  const namDau = reports.reduce((m, r) => {
    const t = msCua(r.created_at);
    return t === null ? m : Math.min(m, gioVN(t).getUTCFullYear());
  }, homNay.getUTCFullYear());
  const available_years = [];
  for (let n = homNay.getUTCFullYear(); n >= namDau; n--) available_years.push(n);

  return {
    generated_at: new Date(now),
    period: {
      kind: ky.kind,
      key: ky.key,
      label: ky.label,
      previous_label: ky.previous_label,
      same_period: ky.same_period,
      year: ky.year,
      month: ky.month,
      from: new Date(tu),
      to: new Date(den - 1),
      previous_from: new Date(tuTruoc),
      previous_to: new Date(denTruoc - 1),
      available_years
    },
    highlights,
    kpis,
    received_breakdown: theoTrangThai,
    open_reports,
    yearly: { year: ky.year, months: cacThang },
    by_category,
    areas,
    compare: { current: csKy, previous: csTruoc },
    submission,
    ai,
    distribution,
    backlog,
    top_incidents,
    top_reporters,
    totals: {
      users: users.length,
      locked_users: users.filter(u => u.is_locked).length,
      reports: reports.length,
      incidents: incidents.length,
      sessions: sessions.length
    }
  };
};
