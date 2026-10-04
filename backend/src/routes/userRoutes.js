const express = require('express');
const router = express.Router();
const userController = require('../controllers/userController');
const { verifyToken, requireAdmin } = require('../middleware/auth');

// Toàn bộ route quản lý tài khoản chỉ dành cho admin
router.use(verifyToken, requireAdmin);

router.get('/', userController.getUsers);
router.patch('/:id/role', userController.setRole);

module.exports = router;
