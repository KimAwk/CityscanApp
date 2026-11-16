const User = require('../models/User');
const Violation = require('../models/Violation');
const { laNhanSu } = require('../config/roles');
const { SO_LAN_KHOA, TEN_VI_PHAM } = require('../config/violations');

// [PHIÊN 14B] VI PHẠM KHI GỬI SAI
// [PHIÊN 21] Viết lại theo luật mới (config/violations.js):
//  - Mỗi vi phạm là 1 dòng trong bảng violations (ai ghi, báo cáo nào, lý do gì), không bao giờ xóa
//  - Chỉ lý do cố ý mới tính (ảnh giả, spam, sai vị trí, sai loại dù AI đã cảnh báo)
//  - Vi phạm không tự hết hạn. Đủ SO_LAN_KHOA vi phạm còn hiệu lực -> KHÓA QUYỀN GỬI BÁO CÁO
//    (report_locked), KHÔNG khóa cả tài khoản: vẫn đăng nhập, xem bản đồ, nhận cảnh báo nguy hiểm
//  - Ban quản lý mở khóa (kèm lý do) = thu hồi mọi vi phạm còn hiệu lực, lịch sử vẫn giữ
//  - user.reject_strikes = số vi phạm còn hiệu lực (để app hiện "lần vi phạm n/3")

// Đếm lại số vi phạm còn hiệu lực của 1 người và lưu vào user.reject_strikes
const demLai = async (userId) => {
  const so = await Violation.countDocuments({ user_id: userId, revoked: false });
  await User.updateOne({ _id: userId }, { reject_strikes: so });
  return so;
};

// Khóa quyền gửi báo cáo (hệ thống tự khóa khi đủ số vi phạm)
const khoaQuyenGui = async (user, so) => {
  const lyDo = `Có ${so} báo cáo bị từ chối vì vi phạm (ảnh giả, spam, sai vị trí hoặc sai loại dù đã được cảnh báo)`;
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

// Ban quản lý thu hồi 1 vi phạm (từ chối sai). Còn dưới mức khóa thì tự mở khóa quyền gửi
const thuHoiViPham = async (violation, managerId, lyDo) => {
  violation.revoked = true;
  violation.revoked_by = managerId;
  violation.revoked_at = new Date();
  violation.revoked_reason = lyDo;
  violation.revoked_kind = 'single';
  await violation.save();
  const so = await demLai(violation.user_id);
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
  }
  return { strikes: so, unlocked: moKhoa };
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
  return kq.modifiedCount;
};

const tenViPham = (code) => TEN_VI_PHAM[code] || code;

module.exports = { SO_LAN_KHOA, ghiViPham, tomTatViPham, thuHoiViPham, moKhoaQuyenGui, demLai, tenViPham };
