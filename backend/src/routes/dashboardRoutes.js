const express = require('express');
const router = express.Router();
const dashboardController = require('../controllers/dashboardController');
const { verifyToken, requireManager } = require('../middleware/auth');

// [PHIÊN 14] Dashboard điều hành: phải đăng nhập VÀ là Ban quản lý
router.use(verifyToken, requireManager);

router.get('/', dashboardController.getDashboard);
// [PHIÊN 25] Soát kiểm duyệt viên: nhật ký từ chối / ghi vi phạm, cảnh cáo
router.get('/moderators/:id', require('../controllers/moderatorReviewController').getLog);
router.post('/moderators/:id/warn', require('../controllers/moderatorReviewController').warn);

module.exports = router;
