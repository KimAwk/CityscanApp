const express = require('express');
const router = express.Router();
const dashboardController = require('../controllers/dashboardController');
const { verifyToken, requireManager } = require('../middleware/auth');

// [PHIÊN 14] Dashboard điều hành: phải đăng nhập VÀ là Ban quản lý
router.use(verifyToken, requireManager);

router.get('/', dashboardController.getDashboard);

module.exports = router;
