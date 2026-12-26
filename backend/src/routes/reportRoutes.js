const express = require('express');
const router = express.Router();
const reportController = require('../controllers/reportController');
const upload = require('../config/upload');
const { verifyToken, requireAdmin, chanKhoaBaoCao, chanChuaXacMinhEmail } = require('../middleware/auth');

// Gửi phản ánh: phải đăng nhập. verifyToken đặt TRƯỚC upload để không lưu ảnh của request không hợp lệ
// [PHIÊN 27] upload.array('images', 1) = nhận đúng 1 ảnh (khớp app: AI và KNN chỉ xử lý 1 ảnh), tên trường 'images'
// [PHIÊN 21] chanKhoaBaoCao: người bị khóa quyền gửi báo cáo (đủ 3 vi phạm) nhận lỗi 403 REPORT_LOCKED
// [PHIÊN 24] chanChuaXacMinhEmail: đăng ký bằng email mà chưa xác minh thì nhận lỗi 403 EMAIL_UNVERIFIED
router.post('/', verifyToken, chanKhoaBaoCao, chanChuaXacMinhEmail, upload.array('images', 1), reportController.createReport);

// [PHIÊN 28] Tải ảnh lên trước (ngay khi vừa chọn ảnh), trả về image_id. Lúc gửi chỉ gửi chữ + image_id
router.post('/image', verifyToken, chanKhoaBaoCao, chanChuaXacMinhEmail, upload.single('image'), reportController.nhanAnhTruoc);

// [PHIÊN 22] Đã bỏ POST /ai-preview: AI xem trước ảnh chạy ngay trên điện thoại.
// Kết quả AI gửi kèm báo cáo trong trường ai_result (chuỗi JSON)
// [PHIÊN 21] Danh sách lý do từ chối chuẩn (màn từ chối của Kiểm duyệt viên)
router.get('/reject-reasons', verifyToken, requireAdmin, reportController.getRejectReasons);

// Lấy phản ánh cho bản đồ (công khai: chỉ trả sự cố đã duyệt)
router.get('/map', reportController.getMapReports);

// [PHIÊN 6] Báo cáo của tôi (phải đăng nhập)
router.get('/mine', verifyToken, reportController.getMyReports);

// Kiểm duyệt viên (và Ban quản lý). requireAdmin = requireModerator (tên cũ)
router.get('/admin/pending', verifyToken, requireAdmin, reportController.getPendingReports);
router.post('/admin/:id/confirm', verifyToken, requireAdmin, reportController.confirmReport);
router.post('/admin/:id/reject', verifyToken, requireAdmin, reportController.rejectReport);

module.exports = router;
