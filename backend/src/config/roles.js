// [PHIÊN 21] PHÂN QUYỀN 4 VAI TRÒ (thay cho 3 cấp user / admin / manager của Phiên 14)
//   citizen       (Người dân)             : gửi báo cáo, xem bản đồ, xác nhận "Vẫn còn / Đã hết"
//   moderator     (Kiểm duyệt viên)       : duyệt báo cáo AI chưa chắc, từ chối kèm lý do,
//                                           nghiệm thu ảnh sau khi sửa (so trước / sau)
//   field_officer (Nhân viên hiện trường) : nhận việc theo mức nguy hiểm, ra hiện trường sửa,
//                                           chụp ảnh sau khi sửa tại chỗ (GPS) để gửi nghiệm thu
//   manager       (Ban quản lý)           : Dashboard điều hành, điều phối (thu hồi / giao lại việc),
//                                           quản lý tài khoản, mở khóa quyền gửi báo cáo.
//                                           Có mọi quyền của Kiểm duyệt viên
//
// Dữ liệu cũ được đổi tự động khi backend khởi động (services/roleMigration.js):
//   user -> citizen, admin -> moderator, manager giữ nguyên
const ROLES = ['citizen', 'moderator', 'field_officer', 'manager'];

// Thứ bậc để xếp danh sách tài khoản: số càng lớn càng lên đầu
const ROLE_RANK = { citizen: 0, field_officer: 1, moderator: 2, manager: 3 };

const ROLE_NAMES = {
  citizen: 'Người dân',
  moderator: 'Kiểm duyệt viên',
  field_officer: 'Nhân viên hiện trường',
  manager: 'Ban quản lý'
};

// Tên role cũ -> mới (app cũ / dữ liệu cũ còn lưu tên cũ)
const ROLE_CU = { user: 'citizen', admin: 'moderator' };
const chuanHoaRole = (role) => ROLE_CU[role] || role;

// Nhân sự = mọi vai trò trừ người dân (không bị khóa tự động vì vi phạm)
const laNhanSu = (role) => ROLES.includes(chuanHoaRole(role)) && chuanHoaRole(role) !== 'citizen';
// Được duyệt / từ chối / nghiệm thu
const coQuyenDuyet = (role) => ['moderator', 'manager'].includes(chuanHoaRole(role));
const laHienTruong = (role) => chuanHoaRole(role) === 'field_officer';
const laBanQuanLy = (role) => chuanHoaRole(role) === 'manager';

module.exports = {
  ROLES, ROLE_RANK, ROLE_NAMES, ROLE_CU,
  chuanHoaRole, laNhanSu, coQuyenDuyet, laHienTruong, laBanQuanLy
};
