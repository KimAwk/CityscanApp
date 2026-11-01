// [PHIÊN 14] PHÂN QUYỀN 3 CẤP
//   user    (Người dùng)    : gửi báo cáo, xem bản đồ, xác nhận "Vẫn còn / Đã hết"
//   admin   (Quản trị viên) : + duyệt sự cố, quản lý tài khoản thường
//   manager (Ban quản lý)   : + mọi quyền của admin, xem Dashboard điều hành,
//                             cấp / bỏ quyền Ban quản lý
const ROLES = ['user', 'admin', 'manager'];

// Thứ bậc để so sánh: số càng lớn quyền càng cao
const ROLE_RANK = { user: 0, admin: 1, manager: 2 };

const ROLE_NAMES = {
  user: 'Người dùng',
  admin: 'Quản trị viên',
  manager: 'Ban quản lý'
};

// Nhân sự quản trị = được vào màn quản trị (admin hoặc Ban quản lý)
const laNhanSu = (role) => (ROLE_RANK[role] || 0) >= ROLE_RANK.admin;

module.exports = { ROLES, ROLE_RANK, ROLE_NAMES, laNhanSu };
