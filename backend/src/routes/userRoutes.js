const express = require('express');
const router = express.Router();
const userController = require('../controllers/userController');
const { verifyToken, requireManager } = require('../middleware/auth');

// [PHIÊN 21] Quản lý tài khoản, vi phạm, nhân viên hiện trường: chỉ Ban quản lý
router.use(verifyToken, requireManager);

router.get('/', userController.getUsers);
router.get('/field-officers', userController.getFieldOfficers); // đặt TRƯỚC /:id
router.post('/violations/:vid/revoke', userController.revokeViolation);
router.patch('/:id/role', userController.setRole);
router.patch('/:id/lock', userController.setLock); // [PHIÊN 13D] khóa / mở khóa CẢ tài khoản (thao tác tay)
router.get('/:id/violations', userController.getViolations);
router.post('/:id/unlock-report', userController.unlockReport);

module.exports = router;
