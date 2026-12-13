const express = require('express');
const router = express.Router();
const authController = require('../controllers/authController');
const { verifyToken } = require('../middleware/auth');

router.post('/register', authController.register);
router.post('/login', authController.login);
router.get('/me', verifyToken, authController.me);
// [PHIÊN 24] Đăng nhập Google, quên mật khẩu, gửi lại email xác minh
router.post('/google', authController.loginGoogle);
router.post('/forgot-password', authController.forgotPassword);
router.post('/resend-verification', verifyToken, authController.resendVerification);

module.exports = router;
