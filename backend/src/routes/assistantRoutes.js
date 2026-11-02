const express = require('express');
const router = express.Router();
const assistantController = require('../controllers/assistantController');
const { verifyToken, requireManager } = require('../middleware/auth');

// [PHIÊN 14E] Trợ lý điều hành: phải đăng nhập VÀ là Ban quản lý
router.use(verifyToken, requireManager);

router.get('/insights', assistantController.getInsights);
router.post('/chat', assistantController.chat);

module.exports = router;
