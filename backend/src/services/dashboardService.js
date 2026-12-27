// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH CHO BAN QUẢN LÝ
// [PHIÊN 14B] Lọc theo Tháng/Năm (hoặc 7/30 ngày), thẻ chính có biểu đồ tròn, xu hướng 2 đường theo tháng,
//             báo cáo theo loại và theo khu vực, tiến độ người dân gửi phản ánh (thanh %)
// [PHIÊN 14D] 4 loại sự cố (bỏ Ngập nước, Khác; thêm Nứt đường); lọc thêm: so sánh 2 tháng bất kỳ,
//             khoảng ngày tùy chọn; phần AI chỉ giữ số liệu quản lý cần (bỏ ma trận, KNN...)
//
// File này CHỈ TÍNH TOÁN trên các mảng dữ liệu, KHÔNG gọi database:
//   - dễ kiểm thử (đưa dữ liệu mẫu vào là ra kết quả)
//   - dễ giải thích công thức khi bảo vệ khóa luận
// dashboardController.js lấy dữ liệu từ MongoDB rồi gọi tinhDashboard(...)
//
// Quy ước giờ: mọi mốc ngày/tháng tính theo giờ Việt Nam (UTC+7), không phụ thuộc giờ của máy chủ

const { LOAI, LOAI_AI } = require('../config/categories'); // [PHIÊN 14D] 4 loại, 3 loại AI đã học
const MUC = ['low', 'medium', 'high', 'danger'];

const MOT_PHUT = 60 * 1000;
const MOT_GIO = 60 * MOT_PHUT;
const MOT_NGAY = 24 * MOT_GIO;
const LECH_GIO_VN = 7 * MOT_GIO;

// Hạn xử lý đề xuất (SLA) cho sự cố đã duyệt mà chưa xử lý xong
// [PHIÊN 21] Hạn xử lý theo mức độ dùng chung với luồng xử lý (config/incidentFlow.js)
const {
  HAN_XU_LY_GIO, TRANG_THAI_MO, daQuaHan, hanXuLy, lucDuyet
} = require('../config/incidentFlow');
const { SO_LAN_KHOA, TEN_VI_PHAM } = require('../config/violations');
// [PHIÊN 25] AI nhận đúng loại người dân chọn với độ tin cậy từ mức này mà vẫn bị từ chối -> "AI không đồng ý"
const NGUONG_AI_DONG_Y = 0.6;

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
// Các cách chọn kỳ (tham số query của GET /api/dashboard):
//   month=YYYY-MM                 -> theo tháng, so với tháng liền trước
//   month=YYYY-MM&compare=YYYY-MM -> [PHIÊN 14D] so sánh 2 tháng bất kỳ
//   from=YYYY-MM-DD&to=YYYY-MM-DD -> [PHIÊN 14D] khoảng ngày tùy chọn (có thể qua nhiều tháng),
//                                    so với khoảng dài bằng nhau nằm liền trước
//   range=7d | 30d                -> xem nhanh N ngày qua, so với N ngày liền trước
//   (không có gì)                 -> tháng này
// Tháng đang chạy thì kỳ so sánh chỉ lấy CÙNG SỐ NGÀY đầu tháng (vd hôm nay ngày 15 thì so ngày 1–15)

// 'YYYY-MM-DD' -> mốc 0 giờ (giờ VN) của ngày đó; sai định dạng / ngày không có thật thì null
const ngayVN = (chuoi) => {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(chuoi || ''));
  if (!m) return null;
  const nam = Number(m[1]);
  const thang = Number(m[2]);
  const ngay = Number(m[3]);
  const d = new Date(Date.UTC(nam, thang - 1, ngay));
  if (d.getUTCFullYear() !== nam || d.getUTCMonth() !== thang - 1 || d.getUTCDate() !== ngay) return null;
  return d.getTime() - LECH_GIO_VN;
};

// 'YYYY-MM' -> { nam, thang } hợp lệ và không ở tương lai, sai thì null
const docThang = (chuoi, now) => {
  const m = /^(\d{4})-(\d{2})$/.exec(String(chuoi || ''));
  if (!m) return null;
  const nam = Number(m[1]);
  const thang = Number(m[2]);
  if (thang < 1 || thang > 12 || dauThang(nam, thang) > now) return null;
  return { nam, thang };
};

const ngayNgan = (ms) => {
  const d = gioVN(ms);
  return `${hai(d.getUTCDate())}/${hai(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
};

// Kỳ liền trước của khoảng [tu, den): lùi đúng số NGÀY TRÒN của khoảng, lấy cùng độ dài thời gian
// (khoảng có hôm nay thì kỳ trước cũng chỉ tính tới cùng giờ, so sánh công bằng)
const kyLienTruoc = (tu, den) => {
  const soNgay = Math.ceil((den - tu) / MOT_NGAY);
  const tuTruoc = tu - soNgay * MOT_NGAY;
  return { tuTruoc, denTruoc: Math.min(tuTruoc + (den - tu), tu) };
};

const xacDinhKy = (now, { range, month, compare, from, to } = {}) => {
  const homNay = gioVN(now);
  const namNay = homNay.getUTCFullYear();
  const thangNay = homNay.getUTCMonth() + 1;

  // ----- Khoảng ngày tùy chọn -----
  const a = ngayVN(from);
  const b = ngayVN(to);
  if (a !== null && b !== null && !month) {
    const tu = Math.min(a, b);
    const den = Math.min(Math.max(a, b) + MOT_NGAY, now + 1);
    if (tu < den) {
      const { tuTruoc, denTruoc } = kyLienTruoc(tu, den);
      const cuoi = den - 1;
      return {
        kind: 'custom', key: `${ngayNgan(tu)}-${ngayNgan(cuoi)}`,
        label: `${ngayNgan(tu)} – ${ngayNgan(cuoi)}`,
        previous_label: `kỳ liền trước (${ngayNgan(tuTruoc)} – ${ngayNgan(denTruoc - 1)})`,
        year: gioVN(cuoi).getUTCFullYear(), month: null, same_period: false,
        tu, den, tuTruoc, denTruoc
      };
    }
  }

  // ----- Xem nhanh N ngày qua -----
  if (KHOANG[range] && !month) {
    const c = KHOANG[range];
    const tu = c.soThang
      ? dauThang(namNay, thangNay - (c.soThang - 1))
      : dauNgayVN(now) - (c.soNgay - 1) * MOT_NGAY;
    const den = now + 1;
    const { tuTruoc, denTruoc } = kyLienTruoc(tu, den);
    return {
      kind: 'range', key: range, label: c.ten, previous_label: 'kỳ liền trước',
      year: namNay, month: null, same_period: false,
      tu, den, tuTruoc, denTruoc
    };
  }

  // ----- Theo tháng (có thể kèm tháng so sánh) -----
  const chon = docThang(month, now) || { nam: namNay, thang: thangNay };
  const { nam, thang } = chon;
  const tu = dauThang(nam, thang);
  const cuoiThang = dauThang(nam, thang + 1);
  const dangChay = cuoiThang > now;
  const den = Math.min(cuoiThang, now + 1);

  const ss = docThang(compare, now);
  const laSoSanh = ss && !(ss.nam === nam && ss.thang === thang);
  const tuTruoc = laSoSanh ? dauThang(ss.nam, ss.thang) : dauThang(nam, thang - 1);
  const cuoiTruoc = laSoSanh ? Math.min(dauThang(ss.nam, ss.thang + 1), now + 1) : tu;
  const denTruoc = dangChay ? Math.min(tuTruoc + (den - tu), cuoiTruoc) : cuoiTruoc;
  const t = gioVN(tuTruoc);
  return {
    kind: laSoSanh ? 'compare' : 'month',
    key: laSoSanh ? `${nam}-${hai(thang)}_${t.getUTCFullYear()}-${hai(t.getUTCMonth() + 1)}` : `${nam}-${hai(thang)}`,
    label: `tháng ${thang}/${nam}`,
    previous_label: `tháng ${t.getUTCMonth() + 1}/${t.getUTCFullYear()}`,
    year: nam, month: thang, same_period: dangChay,
    compare_month: laSoSanh ? `${t.getUTCFullYear()}-${hai(t.getUTCMonth() + 1)}` : null,
    tu, den, tuTruoc, denTruoc
  };
};

// ===================== TÍNH TOÁN CHÍNH =====================

exports.KHOANG = KHOANG;
exports.xacDinhKy = xacDinhKy; // [PHIÊN 25] nhật ký kiểm duyệt viên dùng chung cách tính kỳ
exports.ketQuaAI = ketQuaAI;
exports.khuVuc = khuVuc;
exports.HAN_XU_LY_GIO = HAN_XU_LY_GIO; // [PHIÊN 14E] trợ lý điều hành dùng chung hạn xử lý

// Lý do AI KHÔNG tự duyệt (report.auto_decision, ghi ở reportController.xetTuDuyet)
const LY_DO_KHONG_TU_DUYET = ['no_detection', 'category_mismatch', 'low_confidence', 'severity_uncertain', 'unsupported', 'ai_error'];

// Sự cố đã được kiểm duyệt viên xác nhận (duyệt tay, hoặc mở sự cố AI đã duyệt ra xác nhận lại)
const daCoNguoiXacNhan = (suCo) => Boolean(suCo && !suCo.auto_approved && suCo.reviewed_by);

exports.tinhDashboard = ({
  reports, incidents, users, sessions = [], violations = [], now = Date.now(), range, month, compare, from, to
}) => {
  const ky = xacDinhKy(now, { range, month, compare, from, to });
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
  // Sự cố AI tự duyệt mà kiểm duyệt viên mở ra xác nhận lại thì sự cố hết cờ auto_approved, nhưng các
  // báo cáo đã duyệt bên trong vẫn giữ cờ cũ -> trước đây bị loại mãi, tỉ lệ AI nhận đúng đứng yên ở "—".
  // Nay coi báo cáo đó là đã có người xét nếu sự cố đã được kiểm duyệt viên xác nhận.
  const nguoiDaXet = (r) => !r.auto_approved || daCoNguoiXacNhan(suCoCua(r));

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
    // [PHIÊN 26] Xử lý đúng hạn: sự cố đóng qua nghiệm thu trong kỳ, đóng trước hạn theo mức độ
    const coHanKy = scXuLy.filter(i => i.resolved_via === 'verification' && hanXuLy(i) !== null);
    const dungHanKy = coHanKy.filter(i => msCua(i.resolved_at) <= hanXuLy(i)).length;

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
      auto_rate: tiLe(tuDuyet, daXetDuyet.length),
      on_time_rate: tiLe(dungHanKy, coHanKy.length), // [PHIÊN 26]
      on_time_samples: coHanKy.length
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

  // ----- 4. Xu hướng theo tháng trong năm: báo cáo nhận và sự cố đã xử lý (2 đường) -----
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
      resolved: cs.incidents_resolved, // [DF_14] số SỰ CỐ đã xử lý (nhiều báo cáo có thể chung 1 sự cố)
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

  // ----- 8. AI (chỉ các số liệu quản lý cần) -----
  // 8a. AI nhận đúng loại: chỉ xét báo cáo QUẢN TRỊ VIÊN đã duyệt (biết loại thật), bỏ báo cáo AI tự duyệt
  // 8b. Mức độ AI đánh giá khớp mức quản trị viên chốt (bỏ sự cố AI tự duyệt: mức đó do chính AI chốt)
  const maTranMuc = { exact: 0, within_one: 0, under: 0, over: 0, samples: 0 };
  scKy.forEach(i => {
    if (i.auto_approved) return;
    const a = MUC.indexOf(i.severity);
    const b = MUC.indexOf(i.ai_severity);
    if (a < 0 || b < 0) return;
    maTranMuc.samples++;
    if (a === b) maTranMuc.exact++;
    if (Math.abs(a - b) <= 1) maTranMuc.within_one++;
    if (b < a) maTranMuc.under++; // AI đánh giá NHẸ hơn thực tế
    if (b > a) maTranMuc.over++;
  });

  const ai = {
    category: { accuracy: csKy.ai_accuracy, samples: csKy.ai_samples },
    severity: {
      samples: maTranMuc.samples,
      exact_rate: tiLe(maTranMuc.exact, maTranMuc.samples),
      within_one_rate: tiLe(maTranMuc.within_one, maTranMuc.samples),
      under_rate: tiLe(maTranMuc.under, maTranMuc.samples),
      over_rate: tiLe(maTranMuc.over, maTranMuc.samples)
    }
  };

  // 8c. AI TỰ DUYỆT: AI nhận ra đúng loại người gửi chọn (tin cậy >= 50%) thì tự duyệt;
  // AI không nhận ra / người gửi đổi loại / tin cậy thấp / loại AI chưa học thì chuyển quản trị viên.
  // "Bị lật lại" = AI đã tự duyệt nhưng quản trị viên kiểm tra sau và từ chối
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
    threshold: 0.5, // khớp NGUONG_TU_DUYET ở controllers/reportController.js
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
  const dangMo = incidents.filter(i => TRANG_THAI_MO.includes(i.status)); // [PHIÊN 21] gồm cả đang xử lý
  const tuoi = { lt_1d: 0, d1_3: 0, d3_7: 0, gt_7d: 0 };
  dangMo.forEach(i => {
    const h = soGio(i.created_at, now);
    if (h < 24) tuoi.lt_1d++;
    else if (h < 72) tuoi.d1_3++;
    else if (h < 168) tuoi.d3_7++;
    else tuoi.gt_7d++;
  });
  // [PHIÊN 21] Quá hạn = chờ nhận việc / đang xử lý mà quá hạn theo mức độ (tính từ lúc duyệt lần đầu)
  const quaHan = dangMo.filter(i => daQuaHan(i, now));
  const choDuyet = dangMo.filter(i => i.status === 'pending_review');
  const trangThai = {
    pending_review: 0, approved: 0, in_progress: 0, pending_verification: 0, resolved: 0, rejected: 0, expired: 0
  };
  incidents.forEach(i => { trangThai[i.status] = (trangThai[i.status] || 0) + 1; });
  const backlog = {
    pending_review: choDuyet.length,
    approved_open: dangMo.length - choDuyet.length,
    unassigned: dangMo.filter(i => i.status === 'approved').length, // [PHIÊN 21]
    in_progress: dangMo.filter(i => i.status === 'in_progress').length,
    pending_verification: dangMo.filter(i => i.status === 'pending_verification').length,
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

  // [PHIÊN 27] Bản đồ sự cố đang mở (ảnh chụp hiện tại): vị trí, mức độ, quá hạn chưa.
  const THU_TU_MUC = { none: 0, low: 1, medium: 2, high: 3, danger: 4 };
  // Nguy hiểm / quá hạn lên trước; tối đa 400 điểm cho nhẹ
  const open_map = dangMo
    .filter(i => Array.isArray(i.location?.coordinates) && i.location.coordinates.length === 2)
    .map(i => ({
      id: i._id,
      lat: i.location.coordinates[1],
      lng: i.location.coordinates[0],
      severity: mucCua(i) || null,
      status: i.status,
      category_code: i.category_code,
      report_count: i.report_count || 0,
      overdue: daQuaHan(i, now)
    }))
    .sort((a, b) => (THU_TU_MUC[b.severity] || 0) - (THU_TU_MUC[a.severity] || 0) ||
      Number(b.overdue) - Number(a.overdue))
    .slice(0, 400);

  // ----- [PHIÊN 21] 10b. ĐIỀU PHỐI XỬ LÝ: tiếp nhận -> xử lý -> nghiệm thu -----
  // Ảnh chụp hiện tại (đang chờ nhận / đang làm / chờ nghiệm thu / quá hạn) + số liệu trong kỳ
  const daDongKy = incidents.filter(i => i.status === 'resolved' && trong(i.resolved_at, tu, den));
  const quaNghiemThu = daDongKy.filter(i => i.resolved_via === 'verification');
  // Các lần gửi nghiệm thu / đạt / không đạt trong kỳ (lấy từ nhật ký từng sự cố)
  const suKien = (action) => incidents.flatMap(i => (i.history || [])
    .filter(h => h.action === action && trong(h.at, tu, den))
    .map(h => ({ ...h, incident: i })));
  const guiKy = suKien('submitted');
  const datKy = suKien('verified_pass');
  const truotKy = suKien('verified_fail');
  // Thời gian: duyệt -> có người nhận; nhận -> đóng (nghiệm thu đạt)
  const gioNhan = incidents
    .filter(i => i.assigned_at && trong(i.assigned_at, tu, den) && lucDuyet(i))
    .map(i => (msCua(i.assigned_at) - lucDuyet(i)) / MOT_GIO)
    .filter(h => h >= 0);
  const gioLam = quaNghiemThu
    .filter(i => i.assigned_at)
    .map(i => soGio(i.assigned_at, i.resolved_at))
    .filter(h => h >= 0);
  const gioTongXuLy = quaNghiemThu
    .filter(i => lucDuyet(i))
    .map(i => (msCua(i.resolved_at) - lucDuyet(i)) / MOT_GIO)
    .filter(h => h >= 0);
  const dungHan = quaNghiemThu.filter(i => hanXuLy(i) !== null && msCua(i.resolved_at) <= hanXuLy(i)).length;
  const coHan = quaNghiemThu.filter(i => hanXuLy(i) !== null).length;
  const quaHanTheoMuc = { danger: 0, high: 0, medium: 0, low: 0 };
  quaHan.forEach(i => { const m = i.severity || i.ai_severity; if (quaHanTheoMuc[m] !== undefined) quaHanTheoMuc[m]++; });

  // Bảng nhân viên hiện trường
  const nhanVien = users.filter(u => u.role === 'field_officer');
  const officers = nhanVien.map(u => {
    const id = String(u._id);
    const dangGiu = dangMo.filter(i => String(i.assignee) === id);
    const xong = quaNghiemThu.filter(i => String(i.completion?.by) === id);
    const gio = xong.filter(i => i.assigned_at).map(i => soGio(i.assigned_at, i.resolved_at)).filter(h => h >= 0);
    return {
      id,
      name: u.full_name || u.username,
      username: u.username,
      avatar_url: u.avatar_url || '',
      in_progress: dangGiu.filter(i => i.status === 'in_progress').length,
      pending_verification: dangGiu.filter(i => i.status === 'pending_verification').length,
      overdue: dangGiu.filter(i => daQuaHan(i, now)).length,
      completed: xong.length,
      first_pass_rate: tiLe(xong.filter(i => !i.return_count).length, xong.length),
      avg_hours: trungBinh(gio),
      returned: truotKy.filter(e => String(e.incident.completion?.by || e.incident.assignee) === id).length
    };
  }).sort((a, b) => b.completed - a.completed || b.in_progress - a.in_progress);

  const operations = {
    sla_hours: HAN_XU_LY_GIO,
    pipeline: {
      pending_review: choDuyet.length,
      unassigned: dangMo.filter(i => i.status === 'approved').length,
      in_progress: dangMo.filter(i => i.status === 'in_progress').length,
      pending_verification: dangMo.filter(i => i.status === 'pending_verification').length,
      resolved_in_period: daDongKy.length
    },
    overdue: {
      total: quaHan.length,
      unassigned: quaHan.filter(i => i.status === 'approved').length,
      in_progress: quaHan.filter(i => i.status === 'in_progress').length,
      by_severity: quaHanTheoMuc
    },
    resolved_via: {
      verification: quaNghiemThu.length,
      citizens: daDongKy.filter(i => i.resolved_via === 'citizens' || (!i.resolved_via && !i.resolved_by)).length,
      moderator: daDongKy.filter(i => i.resolved_via === 'moderator' || (!i.resolved_via && i.resolved_by)).length
    },
    median_claim_hours: trungVi(gioNhan),
    median_work_hours: trungVi(gioLam),
    avg_work_hours: trungBinh(gioLam),
    median_total_hours: trungVi(gioTongXuLy),
    on_time_rate: tiLe(dungHan, coHan),
    on_time_samples: coHan,
    verification: {
      submitted: guiKy.length,
      passed: datKy.length,
      failed: truotKy.length,
      pass_rate: tiLe(datKy.length, datKy.length + truotKy.length),
      first_pass_rate: tiLe(quaNghiemThu.filter(i => !i.return_count).length, quaNghiemThu.length),
      // Số lần AI vẫn thấy sự cố trong ảnh sau sửa (của các việc có gửi nghiệm thu trong kỳ)
      ai_flagged: [...new Set(guiKy.map(e => e.incident))].reduce((t, i) => t + (i.ai_flag_count || 0), 0)
    },
    officers,
    officer_count: nhanVien.length
  };

  // ----- [PHIÊN 21] 10c. KIỂM DUYỆT + VI PHẠM: ai duyệt / từ chối bao nhiêu, vi phạm, tài khoản bị khóa -----
  const vpKy = violations.filter(v => trong(v.created_at, tu, den) && v.reason_code !== 'legacy');
  const theoLyDoVP = {};
  Object.keys(TEN_VI_PHAM).filter(k => k !== 'legacy').forEach(k => { theoLyDoVP[k] = 0; });
  vpKy.forEach(v => { if (theoLyDoVP[v.reason_code] !== undefined) theoLyDoVP[v.reason_code]++; });
  const thuHoiKy = violations.filter(v => v.revoked && v.revoked_kind === 'single' && trong(v.revoked_at, tu, den));
  const nhanSuDuyet = users.filter(u => ['moderator', 'manager'].includes(u.role));
  const moderators = nhanSuDuyet.map(u => {
    const id = String(u._id);
    // [DF_13] Tính theo NGÀY KIỂM DUYỆT trong kỳ (không phải ngày gửi báo cáo), khớp với nhật ký kiểm duyệt
    const bcXet = reports.filter(r => String(r.reviewed_by) === id && trong(r.reviewed_at, tu, den));
    const vpCua = vpKy.filter(v => String(v.moderator_id) === id);
    return {
      id,
      name: u.full_name || u.username,
      role: u.role,
      avatar_url: u.avatar_url || '',
      approved: bcXet.filter(r => r.status === 'confirmed').length,
      rejected: bcXet.filter(r => r.status === 'rejected').length,
      violations: vpCua.length,
      // [PHIÊN 25] "AI không đồng ý": từ chối vì ảnh giả / sai loại / spam trong khi AI nhận đúng loại
      // người dân chọn với độ tin cậy cao -> dấu hiệu từ chối sai
      ai_disagree: bcXet.filter(r => r.status === 'rejected' &&
        ['fake_image', 'wrong_type', 'spam'].includes(r.reject_code) &&
        r.ai_predicted_category && r.ai_predicted_category === r.category_code &&
        (r.ai_confidence_score || 0) >= NGUONG_AI_DONG_Y).length,
      // [PHIÊN 25] số lần bị Ban quản lý cảnh cáo trong kỳ
      warnings: (u.moderator_warnings || []).filter(w => trong(w.at, tu, den)).length,
      // Vi phạm người này ghi mà Ban quản lý thu hồi (từ chối sai): chỉ số kiểm tra chéo
      overturned: violations.filter(v => String(v.moderator_id) === id && v.revoked && v.revoked_kind === 'single' &&
        trong(v.created_at, tu, den)).length,
      verified_pass: datKy.filter(e => String(e.by) === id).length,
      verified_fail: truotKy.filter(e => String(e.by) === id).length
    };
  })
    .filter(m => m.approved + m.rejected + m.verified_pass + m.verified_fail > 0 || m.role === 'moderator')
    .map(m => ({
      ...m,
      reject_rate: tiLe(m.rejected, m.approved + m.rejected),
      overturn_rate: tiLe(m.overturned, m.violations) // [PHIÊN 25] tỉ lệ vi phạm ghi ra bị thu hồi
    }));
  // [PHIÊN 25] CẢNH BÁO KIỂM DUYỆT VIÊN có dấu hiệu từ chối sai (so với trung bình cả nhóm trong kỳ)
  const coMau = moderators.filter(m => m.approved + m.rejected >= 5);
  const tongXet = coMau.reduce((t, m) => t + m.approved + m.rejected, 0);
  const tbTuChoi = tongXet ? coMau.reduce((t, m) => t + m.rejected, 0) / tongXet : null;
  moderators.forEach(m => {
    const co = [];
    if (m.overturned >= 2 && (m.overturn_rate || 0) >= 0.3) {
      co.push(`${Math.round(m.overturn_rate * 100)}% vi phạm đã ghi bị thu hồi`);
    }
    if (tbTuChoi !== null && m.approved + m.rejected >= 10 && m.reject_rate !== null &&
        m.reject_rate >= Math.max(tbTuChoi * 2, tbTuChoi + 0.2)) {
      co.push(`Từ chối ${Math.round(m.reject_rate * 100)}%, trung bình nhóm ${Math.round(tbTuChoi * 100)}%`);
    }
    if (m.ai_disagree >= 3) co.push(`${m.ai_disagree} lần từ chối dù AI nhận đúng loại`);
    m.flags = co;
  });
  moderators.sort((a, b) => (b.flags.length - a.flags.length) ||
    ((b.approved + b.rejected + b.verified_pass + b.verified_fail) -
      (a.approved + a.rejected + a.verified_pass + a.verified_fail)));
  const biKhoaGui = users.filter(u => u.report_locked);
  const theoLyDoTuChoi = {};
  bcKy.filter(r => r.status === 'rejected').forEach(r => {
    const k = r.reject_code || 'other';
    theoLyDoTuChoi[k] = (theoLyDoTuChoi[k] || 0) + 1;
  });
  const moderation = {
    strike_limit: SO_LAN_KHOA,
    violations: vpKy.length,
    violations_by_reason: theoLyDoVP,
    rejected_by_reason: theoLyDoTuChoi,
    rejected_not_counted: bcKy.filter(r => r.status === 'rejected' && !r.violation_counted).length,
    revoked: thuHoiKy.length,
    active_violations: violations.filter(v => !v.revoked).length,
    locked_accounts: biKhoaGui.length,
    newly_locked: biKhoaGui.filter(u => trong(u.report_locked_at, tu, den)).length,
    // [PHIÊN 25] vi phạm tính theo tháng: dùng số vi phạm tháng này đã lưu trên tài khoản
    near_lock: users.filter(u => !u.report_locked && u.role === 'citizen' &&
      (u.reject_strikes || 0) === SO_LAN_KHOA - 1).length,
    average_reject_rate: tbTuChoi, // [PHIÊN 25]
    flagged_moderators: moderators.filter(m => m.flags.length).length,
    moderators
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
      severity: i.severity || null, // mức kiểm duyệt viên chốt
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
  const soVoi = ['month', 'compare'].includes(ky.kind)
    ? (ky.same_period ? `cùng kỳ ${ky.previous_label}` : ky.previous_label)
    : ky.previous_label;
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
  // [PHIÊN 27] Chỉ nêu khi người dân bỏ dở nhiều (dưới 70%): đó mới là việc Ban quản lý cần biết
  if (submission.started >= 3 && (submission.completion_rate ?? 0) < 0.7) {
    highlights.push({
      type: 'warning',
      text: `Chỉ ${pct(submission.completion_rate ?? 0)} lượt người dân bắt đầu gửi báo cáo là gửi xong` +
        (buocRoiNhieu ? ` (hay dừng ở bước "${buocRoiNhieu.label}")` : '')
    });
  }
  if (csKy.ai_accuracy !== null) {
    highlights.push({
      type: csKy.ai_accuracy >= 0.8 ? 'good' : 'warning',
      text: `AI nhận đúng loại sự cố ${pct(csKy.ai_accuracy)} (trên ${csKy.ai_samples} báo cáo kiểm duyệt viên đã xác nhận)`
    });
  }
  if (ai.auto_approval.decided >= 3) {
    const tu = ai.auto_approval;
    highlights.push({
      type: tu.overturned > 0 ? 'warning' : 'good',
      text: `AI tự duyệt ${pct(tu.auto_rate ?? 0)} báo cáo (${tu.auto}/${tu.decided}), ` +
        (tu.overturned ? `${tu.overturned} báo cáo bị kiểm duyệt viên lật lại` : 'chưa báo cáo nào bị lật lại')
    });
  }
  if (backlog.overdue_danger > 0) {
    highlights.push({
      type: 'critical',
      action: true, // [PHIÊN 26] việc gấp: app hiện ở thẻ "Cần xử lý ngay", không lặp ở "Điểm nổi bật"
      text: `${backlog.overdue_danger} sự cố Nguy hiểm đã duyệt quá ${HAN_XU_LY_GIO.danger} giờ chưa xử lý`
    });
  } else if (backlog.overdue > 0) {
    highlights.push({ type: 'warning', action: true, text: `${backlog.overdue} sự cố đã quá hạn xử lý đề xuất` });
  }
  // [PHIÊN 21] Điều phối xử lý
  if (operations.pipeline.pending_verification > 0) {
    highlights.push({
      type: 'info',
      action: true,
      text: `${operations.pipeline.pending_verification} việc nhân viên đã báo sửa xong đang chờ nghiệm thu`
    });
  }
  if (operations.overdue.unassigned > 0) {
    highlights.push({
      type: 'warning',
      action: true,
      text: `${operations.overdue.unassigned} sự cố quá hạn mà chưa có nhân viên nhận: nên giao trực tiếp`
    });
  }
  if (operations.verification.first_pass_rate !== null && quaNghiemThu.length >= 3) {
    highlights.push({
      type: operations.verification.first_pass_rate >= 0.8 ? 'good' : 'warning',
      text: `${pct(operations.verification.first_pass_rate)} việc nghiệm thu đạt ngay lần đầu ` +
        `(${quaNghiemThu.length} việc đóng qua nghiệm thu trong ${ky.label})`
    });
  }
  // [PHIÊN 25] Kiểm duyệt viên có dấu hiệu từ chối sai
  if (moderation.flagged_moderators > 0) {
    highlights.push({
      type: 'warning',
      action: true,
      text: `${moderation.flagged_moderators} kiểm duyệt viên có dấu hiệu từ chối / ghi vi phạm sai, ` +
        'xem mục Kiểm tra chéo kiểm duyệt viên'
    });
  }
  if (moderation.locked_accounts > 0) {
    highlights.push({
      type: 'info',
      text: `${moderation.locked_accounts} tài khoản đang bị khóa quyền gửi báo cáo (đủ ${SO_LAN_KHOA} vi phạm)`
    });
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
      compare_month: ky.compare_month || null, // [PHIÊN 14D]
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
    operations, // [PHIÊN 21]
    moderation, // [PHIÊN 21]
    top_incidents,
    open_map, // [PHIÊN 27]
    top_reporters,
    totals: {
      users: users.length,
      locked_users: users.filter(u => u.is_locked).length,
      report_locked_users: users.filter(u => u.report_locked).length, // [PHIÊN 21]
      by_role: ['citizen', 'moderator', 'field_officer', 'manager'].reduce((m, r) => {
        m[r] = users.filter(u => (u.role === 'user' ? 'citizen' : u.role === 'admin' ? 'moderator' : u.role) === r).length;
        return m;
      }, {}),
      reports: reports.length,
      incidents: incidents.length,
      sessions: sessions.length
    }
  };
};
