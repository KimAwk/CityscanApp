const User = require('../models/User');
const { laNhanSu } = require('../config/roles');

// [PHIÊN 14B] VI PHẠM KHI GỬI SAI: mỗi báo cáo bị quản trị viên từ chối = 1 lần vi phạm của người gửi.
// Đủ SO_LAN_KHOA lần thì tài khoản bị khóa tự động (quản trị viên mở khóa thì đếm lại từ 0).
// App đã cảnh báo trước khi người dùng cố gửi ảnh AI không nhận ra, hoặc chọn loại khác AI gợi ý.
const SO_LAN_KHOA = 3;

// Ghi 1 lần vi phạm cho mỗi người trong danh sách (mỗi người 1 báo cáo bị từ chối).
// Trả về Map: userId -> { strikes: số lần vi phạm hiện tại, locked: vừa bị khóa tự động hay không }
const ghiViPham = async (userIds) => {
  const ketQua = new Map();
  for (const id of userIds || []) {
    if (!id) continue;
    const user = await User.findByIdAndUpdate(
      id,
      { $inc: { reject_strikes: 1 } },
      { returnDocument: 'after' }
    );
    if (!user) continue;

    let vuaKhoa = false;
    // Nhân sự quản trị không bị khóa tự động (vẫn đếm để theo dõi)
    if (user.reject_strikes >= SO_LAN_KHOA && !user.is_locked && !laNhanSu(user.role)) {
      user.is_locked = true;
      user.locked_reason = `Bị từ chối ${user.reject_strikes} báo cáo (gửi sai ảnh hoặc sai loại sự cố)`;
      user.locked_at = new Date();
      user.fcm_tokens = [];
      await user.save();
      vuaKhoa = true;
    }
    ketQua.set(String(id), { strikes: user.reject_strikes, locked: vuaKhoa || user.is_locked });
  }
  return ketQua;
};

// Câu báo cho người quản trị sau khi từ chối, vd: " · 1 tài khoản bị khóa tự động (đủ 3 lần bị từ chối)"
const tomTatViPham = (viPham) => {
  const soKhoa = [...viPham.values()].filter(v => v.locked && v.strikes >= SO_LAN_KHOA).length;
  return soKhoa ? ` · ${soKhoa} tài khoản bị khóa tự động (đủ ${SO_LAN_KHOA} lần bị từ chối)` : '';
};

module.exports = { SO_LAN_KHOA, ghiViPham, tomTatViPham };
