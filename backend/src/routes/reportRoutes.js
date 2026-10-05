const express = require('express');
const router = express.Router();
const reportController = require('../controllers/reportController');
const upload = require('../config/upload');
const { verifyToken, requireAdmin } = require('../middleware/auth');

// Gửi phản ánh: phải đăng nhập. verifyToken đặt TRƯỚC upload để không lưu ảnh của request không hợp lệ
// upload.array('images', 3) = nhận tối đa 3 ảnh, tên trường là 'images'
router.post('/', verifyToken, upload.array('images', 3), reportController.createReport);

// Lấy phản ánh cho bản đồ (công khai: chỉ trả sự cố đã duyệt)
router.get('/map', reportController.getMapReports);

// [PHIÊN 6] Báo cáo của tôi (phải đăng nhập)
router.get('/mine', verifyToken, reportController.getMyReports);

// Admin: phải đăng nhập VÀ có role admin
router.get('/admin/pending', verifyToken, requireAdmin, reportController.getPendingReports);
router.post('/admin/:id/confirm', verifyToken, requireAdmin, reportController.confirmReport);
router.post('/admin/:id/reject', verifyToken, requireAdmin, reportController.rejectReport);

module.exports = router;
