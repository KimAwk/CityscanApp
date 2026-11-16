const User = require('../models/User');
const Incident = require('../models/Incident');
const Violation = require('../models/Violation');
const { SO_LAN_KHOA } = require('../config/violations');

// [PHIÊN 21] ĐỔI DỮ LIỆU CŨ SANG LUỒNG 4 VAI TRÒ (chạy khi backend khởi động, chạy lại nhiều lần không sao)
//  1. Tên vai trò: user -> citizen, admin -> moderator
//  2. Tài khoản bị KHÓA CẢ TÀI KHOẢN do đủ 3 lần bị từ chối (luật cũ) -> chỉ khóa QUYỀN GỬI BÁO CÁO
//  3. Số lần bị từ chối cũ (reject_strikes) -> ghi thành vi phạm 'legacy' để vẫn còn lịch sử
//  4. Sự cố đã duyệt chưa có mốc approved_at (để tính hạn xử lý) -> lấy lúc AI duyệt / lúc kiểm duyệt
exports.chuyenDuLieuPhien21 = async () => {
  const kq = { role: 0, chuyen_khoa: 0, vi_pham_cu: 0, moc_duyet: 0 };

  const r1 = await User.updateMany({ role: 'user' }, { $set: { role: 'citizen' } });
  const r2 = await User.updateMany({ role: 'admin' }, { $set: { role: 'moderator' } });
  kq.role = r1.modifiedCount + r2.modifiedCount;

  // Khóa tự động của luật cũ có lý do bắt đầu bằng "Bị từ chối ..." (strikeService cũ)
  const biKhoaTuDong = await User.find({ is_locked: true, locked_reason: /^Bị từ chối \d+ báo cáo/ });
  for (const u of biKhoaTuDong) {
    u.is_locked = false;
    u.report_locked = true;
    u.report_locked_at = u.locked_at || new Date();
    u.report_locked_reason = u.locked_reason;
    u.lock_events.push({ kind: 'locked', at: u.report_locked_at, by: null, reason: u.locked_reason });
    u.locked_reason = '';
    u.locked_at = null;
    await u.save();
    kq.chuyen_khoa++;
  }

  // Số lần bị từ chối cũ -> vi phạm 'legacy' (chỉ với người chưa có dòng vi phạm nào)
  const coDemCu = await User.find({ reject_strikes: { $gt: 0 } }).select('_id reject_strikes report_locked').lean();
  for (const u of coDemCu) {
    if (await Violation.exists({ user_id: u._id })) continue;
    const so = Math.min(u.reject_strikes, SO_LAN_KHOA + 5);
    await Violation.insertMany(Array.from({ length: so }, () => ({
      user_id: u._id,
      reason_code: 'legacy',
      note: 'Chuyển từ số lần bị từ chối trước khi có lý do chuẩn'
    })));
    kq.vi_pham_cu += so;
  }

  const r4 = await Incident.updateMany(
    { status: { $in: ['approved', 'in_progress', 'pending_verification', 'resolved'] }, approved_at: null },
    [{ $set: { approved_at: { $ifNull: ['$auto_approved_at', { $ifNull: ['$reviewed_at', '$created_at'] }] } } }],
    { updatePipeline: true }
  );
  kq.moc_duyet = r4.modifiedCount;
  return kq;
};
