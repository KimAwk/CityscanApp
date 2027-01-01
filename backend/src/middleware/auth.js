const jwt = require('jsonwebtoken');
const User = require('../models/User');
const { dungChung } = require('../services/boNhoTam');
const {
  laNhanSu, coQuyenDuyet, laHienTruong, laBanQuanLy, coQuyenDieuPhoi, chuanHoaRole
} = require('../config/roles'); // [PHIÊN 21]

// Kiểm tra token đăng nhập. Gắn người dùng (lấy mới từ DB) vào req.user
// Lấy từ DB mỗi lần để khi admin đổi quyền thì có hiệu lực ngay, không phải chờ token hết hạn
exports.verifyToken = async (req, res, next) => {
  try {
    const header = req.headers.authorization || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;

    if (!token) {
      return res.status(401).json({ message: 'Vui lòng đăng nhập' });
    }

    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const layUser = () => User.findById(decoded.id).select('-password').exec();
    // Chỉ xem (GET): dùng lại tối đa 3 giây. Có người ghi (khóa, đổi quyền...) thì bộ nhớ tạm bị xóa ngay.
    // Gửi, duyệt, sửa: luôn lấy mới từ DB
    const user = req.method === 'GET'
      ? await dungChung(`nguoi-dung:${decoded.id}`, layUser, 3000)
      : await layUser();

    if (!user) {
      return res.status(401).json({ message: 'Tài khoản không tồn tại' });
    }

    // [PHIÊN 13D] Bị khóa trong lúc đang dùng: chặn MỌI API ngay lập tức.
    // Vì user được lấy mới từ DB mỗi lần (xem chú thích trên) nên khóa có hiệu lực tức thì,
    // không cần chờ token hết hạn
    if (user.is_locked) {
      return res.status(403).json({
        code: 'ACCOUNT_LOCKED',
        message: `Tài khoản đã bị khóa${user.locked_reason ? `: ${user.locked_reason}` : ''}`
      });
    }

    user.role = chuanHoaRole(user.role); // [PHIÊN 21] dữ liệu cũ (user/admin) chưa kịp đổi tên
    req.user = user;
    next();
  } catch (error) {
    return res.status(401).json({ message: 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn' });
  }
};

// [PHIÊN 21] CỬA THEO VAI TRÒ. Luôn đặt SAU verifyToken
const chiCho = (dieuKien, thongBao) => (req, res, next) => {
  if (!req.user || !dieuKien(req.user.role)) {
    return res.status(403).json({ code: 'FORBIDDEN_ROLE', message: thongBao });
  }
  next();
};

// Mọi nhân sự (Kiểm duyệt viên, Nhân viên hiện trường, Ban quản lý): xem chi tiết sự cố
exports.requireStaff = chiCho(laNhanSu, 'Chỉ nhân sự CityScan mới có quyền truy cập');
// Kiểm duyệt viên (và Ban quản lý): duyệt, từ chối, nghiệm thu
exports.requireModerator = chiCho(coQuyenDuyet, 'Chỉ Kiểm duyệt viên mới có quyền thực hiện');
// Tên cũ, giữ để các route cũ không phải sửa
exports.requireAdmin = exports.requireModerator;
// Nhân viên hiện trường: nhận việc, gửi ảnh sau khi sửa
exports.requireFieldOfficer = chiCho(laHienTruong, 'Chỉ Nhân viên hiện trường mới nhận việc được');
// Kiểm duyệt viên: điều phối (giao / giao lại / thu hồi việc, xem khối lượng việc của nhân viên)
exports.requireCoordinator = chiCho(coQuyenDieuPhoi, 'Chỉ Kiểm duyệt viên mới điều phối được');
// Ban quản lý: Dashboard, tài khoản, vi phạm, mở khóa
exports.requireManager = chiCho(laBanQuanLy, 'Chỉ Ban quản lý mới có quyền truy cập');

// [PHIÊN 21] Bị khóa QUYỀN GỬI BÁO CÁO (đủ 3 vi phạm): chặn gửi báo cáo mới / AI xem trước.
// Các chức năng khác (đăng nhập, bản đồ, cảnh báo nguy hiểm, lịch sử) vẫn dùng bình thường
exports.chanKhoaBaoCao = (req, res, next) => {
  if (req.user?.report_locked) {
    return res.status(403).json({
      code: 'REPORT_LOCKED',
      message: 'Tài khoản của bạn đang bị khóa quyền gửi báo cáo do vi phạm nhiều lần. ' +
        'Bạn vẫn xem bản đồ và nhận cảnh báo bình thường. Liên hệ Ban quản lý để được mở khóa',
      reason: req.user.report_locked_reason || ''
    });
  }
  next();
};

// [PHIÊN 24] Đăng ký bằng email hoặc Google mà chưa bấm link xác minh: chưa cho gửi báo cáo.
// Hỏi lại Firebase ngay lúc gửi, để người vừa bấm link không phải đăng nhập lại
// Tài khoản cũ không có email thì bỏ qua
exports.chanChuaXacMinhEmail = async (req, res, next) => {
  try {
    const fb = require('../services/firebaseAuth');
    if (!fb.phaiXacMinh(req.user)) return next(); // đã xác minh, hoặc đăng ký bằng số điện thoại
    if (await fb.capNhatXacMinh(req.user)) return next();
  } catch (e) {
    console.warn('Không kiểm tra được xác minh email:', e.message);
  }
  return res.status(403).json({
    code: 'EMAIL_UNVERIFIED',
    message: `Bạn cần xác minh email (${req.user.email}) trước khi gửi báo cáo. ` +
      'Mở thư CityScan gửi và bấm vào link xác minh. Không thấy thư thì bấm "Gửi lại email".'
  });
};
