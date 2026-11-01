const express = require('express');
const router = express.Router();
const reportSessionController = require('../controllers/reportSessionController');
const { verifyToken } = require('../middleware/auth');

// [PHIÊN 14B] App báo tiến độ điền phản ánh (phải đăng nhập, chỉ sửa phiên của chính mình)
router.put('/:key', verifyToken, reportSessionController.capNhatPhien);

module.exports = router;
