const User = require('../models/User');
const Violation = require('../models/Violation');
const { laNhanSu } = require('../config/roles');
const { SO_LAN_KHOA, TEN_VI_PHAM } = require('../config/violations');

// [PHIÊN 14B] VI PHẠM KHI GỬI SAI
// [PHIÊN 21] Viết lại theo luật mới (config/violations.js):
//  - Mỗi vi phạm là 1 dòng trong bảng violations (ai ghi, báo cáo nào, lý do gì), không bao giờ xóa
//  - Chỉ lý do cố ý mới tính (ảnh giả, spam, sai vị trí, sai loại dù AI đã cảnh báo)
//  - [PHIÊN 25] Vi phạm tính THEO THÁNG (giờ Việt Nam): đủ SO_LAN_KHOA vi phạm trong cùng 1 tháng ->
//    KHÓA QUYỀN GỬI BÁO CÁO (report_locked), KHÔNG khóa cả tài khoản: vẫn đăng nhập, xem bản đồ, nhận cảnh báo.
//    Chưa đủ thì sang tháng mới số vi phạm đếm lại từ 0 (lịch sử vẫn giữ). Đã bị khóa thì vẫn khóa tới khi
//    Ban quản lý mở khóa
//  - Ban quản lý mở khóa (kèm lý do) = thu hồi mọi vi phạm còn hiệu lực, lịch sử vẫn giữ
//  - user.reject_strikes = số vi phạm còn hiệu lực (để app hiện "lần vi phạm n/3")

// [PHIÊN 25] Mốc đầu tháng hiện tại theo giờ Việt Nam (UTC+7), trả về Date (UTC)
const LECH_VN = 7 * 60 * 60 * 1000;
const dauThangVN = (luc = new Date()) => {
  const vn = new Date(luc.getTime() + LECH_VN);
  return new Date(Date.UTC(vn.getUTCFullYear(), vn.getUTCMonth(), 1) - LECH_VN);
};

// Đếm lại số vi phạm còn hiệu lực TRONG THÁNG NÀY của 1 người và lưu vào user.reject_strikes
const demLai = async (userId) => {
  const so = await Violation.countDocuments({
    user_id: userId,
    revoked: false,
    created_at: { $gte: dauThangVN() }
  });
  await User.updateOne({ _id: userId }, { reject_strikes: so });
  return so;
};

// [PHIÊN 25] Sang tháng mới: ai chưa bị khóa thì số vi phạm về lại số của tháng mới (thường là 0).
// Chạy lúc máy chủ khởi động và mỗi giờ. Người đang bị khóa giữ nguyên tới khi Ban quản lý mở khóa
const lamMoiViPhamThang = async () => {
  const ds = await User.find({ reject_strikes: { $gt: 0 }, report_locked: { $ne: true } }).select('_id').lean();
  let doi = 0;
  for (const u of ds) {
    const truoc = await User.findById(u._id).select('reject_strikes').lean();
    const sau = await demLai(u._id);
    if (truoc && truoc.reject_strikes !== sau) doi++;
  }
  if (doi) console.log(`🔄 Đầu tháng: đặt lại số vi phạm cho ${doi} người dùng`);
  return doi;
};

const khoiDongLamMoiThang = () => {
  const chay = () => lamMoiViPhamThang().catch(e => console.error('Lỗi làm mới vi phạm theo tháng:', e.message));
  setTimeout(chay, 15 * 1000); // chờ kết nối database xong
  setInterval(chay, 60 * 60 * 1000).unref();
};

// Khóa quyền gửi báo cáo (hệ thống tự khóa khi đủ số vi phạm)
const khoaQuyenGui = async (user, so) => {
  const lyDo = `Có ${so} vi phạm trong tháng (ảnh giả, spam, sai vị trí hoặc sai loại sự cố)`;
  await User.updateOne({ _id: user._id }, {
    report_locked: true,
    report_locked_at: new Date(),
    report_locked_reason: lyDo,
    $push: { lock_events: { kind: 'locked', at: new Date(), by: null, reason: lyDo } }
  });
};

// Ghi vi phạm cho danh sách báo cáo vừa bị từ chối.
// danhSach: [{ user_id, report_id, incident_id, reason_code, note, category_code }]
//   reason_code null = báo cáo bị từ chối nhưng KHÔNG tính vi phạm (vẫn báo số hiện tại cho người đó)
// Trả về Map: userId -> { strikes, locked (đang bị khóa), just_locked (vừa bị khóa), counted (lần này có tính) }
const ghiViPham = async (danhSach, moderatorId) => {
  const ketQua = new Map();
  for (const v of danhSach || []) {
    if (!v?.user_id) continue;
    const id = String(v.user_id);
    if (v.reason_code) {
      await Violation.create({
        user_id: v.user_id,
        report_id: v.report_id || null,
        incident_id: v.incident_id || null,
        reason_code: v.reason_code,
        note: v.note || '',
        category_code: v.category_code || null,
        moderator_id: moderatorId || null
      });
    }
    const user = await User.findById(v.user_id).select('role report_locked').lean();
    if (!user) continue;
    const so = await demLai(v.user_id);

    let vuaKhoa = false;
    // Nhân sự không bị khóa tự động (vẫn ghi để theo dõi)
    if (v.reason_code && so >= SO_LAN_KHOA && !user.report_locked && !laNhanSu(user.role)) {
      await khoaQuyenGui(user, so);
      vuaKhoa = true;
    }
    const cu = ketQua.get(id);
    ketQua.set(id, {
      strikes: so,
      locked: vuaKhoa || user.report_locked || cu?.locked || false,
      just_locked: vuaKhoa || cu?.just_locked || false,
      counted: Boolean(v.reason_code) || cu?.counted || false
    });
  }
  return ketQua;
};

// Câu báo cho Kiểm duyệt viên sau khi từ chối
const tomTatViPham = (viPham) => {
  const ds = [...viPham.values()];
  const soTinh = ds.filter(v => v.counted).length;
  const soKhoa = ds.filter(v => v.just_locked).length;
  if (!soTinh) return ' · không tính vi phạm';
  return ` · ghi ${soTinh} vi phạm` +
    (soKhoa ? ` · ${soKhoa} người bị khóa quyền gửi báo cáo (đủ ${SO_LAN_KHOA} vi phạm)` : '');
};

// [PHIÊN 25] Kiểm duyệt viên có từ 3 vi phạm bị thu hồi trong tháng (ghi sai) -> báo Ban quản lý.
// Báo đúng lúc chạm mốc 3 (và mỗi 3 lần sau đó) để không gửi lặp lại mỗi lần thu hồi
const MOC_BAO_KIEM_DUYET = 3;
const baoKiemDuyetBiThuHoiNhieu = async (moderatorId) => {
  if (!moderatorId) return;
  try {
    const so = await Violation.countDocuments({
      moderator_id: moderatorId, revoked: true, revoked_kind: 'single', revoked_at: { $gte: dauThangVN() }
    });
    if (so < MOC_BAO_KIEM_DUYET || so % MOC_BAO_KIEM_DUYET !== 0) return;
    const kdv = await User.findById(moderatorId).select('username full_name').lean();
    const banQuanLy = await User.find({ role: 'manager', is_locked: { $ne: true } }).select('_id').lean();
    await require('./notificationService').taoThongBao(banQuanLy.map(u => u._id), {
      type: 'moderator_flag',
      title: 'Kiểm duyệt viên bị thu hồi nhiều vi phạm',
      body: `${kdv?.full_name || kdv?.username || 'Một kiểm duyệt viên'} đã có ${so} vi phạm ghi cho người dân ` +
        'bị thu hồi trong tháng này (ghi sai). Xem Dashboard > Kiểm tra chéo kiểm duyệt viên.'
    });
  } catch (e) {
    console.error('Lỗi báo kiểm duyệt viên bị thu hồi nhiều:', e.message);
  }
};

// [PHIÊN 25] Đã mở khóa thì đóng các yêu cầu kiểm tra lại đang chờ của người đó (không còn gì để xét)
const dongYeuCauDangCho = async (userId, byId, ghiChu) => {
  try {
    await require('../models/Appeal').updateMany(
      { user_id: userId, status: 'pending' },
      { status: 'accepted', handled_by: byId || null, handled_at: new Date(), decision_note: ghiChu }
    );
  } catch (e) {
    console.error('Lỗi đóng yêu cầu kiểm tra lại:', e.message);
  }
};

// Ban quản lý thu hồi 1 vi phạm (từ chối sai). Còn dưới mức khóa thì tự mở khóa quyền gửi
const thuHoiViPham = async (violation, managerId, lyDo) => {
  violation.revoked = true;
  violation.revoked_by = managerId;
  violation.revoked_at = new Date();
  violation.revoked_reason = lyDo;
  violation.revoked_kind = 'single';
  await violation.save();
  const so = await demLai(violation.user_id);
  await baoKiemDuyetBiThuHoiNhieu(violation.moderator_id); // [PHIÊN 25]
  const user = await User.findById(violation.user_id).select('report_locked').lean();
  let moKhoa = false;
  if (user?.report_locked && so < SO_LAN_KHOA) {
    await User.updateOne({ _id: violation.user_id }, {
      report_locked: false,
      report_locked_at: null,
      report_locked_reason: '',
      $push: { lock_events: { kind: 'unlocked', at: new Date(), by: managerId, reason: `Thu hồi vi phạm: ${lyDo}` } }
    });
    moKhoa = true;
    await dongYeuCauDangCho(violation.user_id, managerId, `Đã mở khóa: ${lyDo}`); // [PHIÊN 25]
  }
  return { strikes: so, unlocked: moKhoa };
};

// [DF_11] Yêu cầu kiểm tra lại được chấp nhận (thu hồi từ 1 vi phạm): mở khóa quyền gửi.
// Các vi phạm còn lại vẫn giữ hiệu lực, nên vi phạm thêm trong tháng thì bị khóa lại
const moKhoaSauKiemTraLai = async (userId, byId, lyDo) => {
  const kq = await User.updateOne({ _id: userId, report_locked: true }, {
    report_locked: false,
    report_locked_at: null,
    report_locked_reason: '',
    $push: { lock_events: { kind: 'unlocked', at: new Date(), by: byId, reason: `Kiểm tra lại: ${lyDo}` } }
  });
  return kq.modifiedCount > 0;
};

// Ban quản lý mở khóa quyền gửi báo cáo: thu hồi mọi vi phạm còn hiệu lực (đếm về 0), giữ lịch sử
const moKhoaQuyenGui = async (userId, managerId, lyDo) => {
  const kq = await Violation.updateMany(
    { user_id: userId, revoked: false },
    { revoked: true, revoked_by: managerId, revoked_at: new Date(), revoked_reason: lyDo, revoked_kind: 'unlock' }
  );
  await User.updateOne({ _id: userId }, {
    report_locked: false,
    report_locked_at: null,
    report_locked_reason: '',
    reject_strikes: 0,
    $push: { lock_events: { kind: 'unlocked', at: new Date(), by: managerId, reason: lyDo } }
  });
  await dongYeuCauDangCho(userId, managerId, `Ban quản lý đã mở khóa: ${lyDo}`); // [PHIÊN 25]
  return kq.modifiedCount;
};

const tenViPham = (code) => TEN_VI_PHAM[code] || code;

module.exports = {
  SO_LAN_KHOA, ghiViPham, tomTatViPham, thuHoiViPham, moKhoaSauKiemTraLai, moKhoaQuyenGui, demLai, tenViPham,
  dauThangVN, lamMoiViPhamThang, khoiDongLamMoiThang // [PHIÊN 25]
};
