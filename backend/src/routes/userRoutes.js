const express = require('express');
const router = express.Router();
const userController = require('../controllers/userController');
const { verifyToken, requireManager, requireCoordinator } = require('../middleware/auth');

// Danh sách Nhân viên hiện trường + khối lượng việc: Kiểm duyệt viên dùng khi điều phối.
// Đặt TRƯỚC router.use bên dưới (router.use chỉ áp dụng cho route khai báo sau nó) và trước /:id
router.get('/field-officers', verifyToken, requireCoordinator, userController.getFieldOfficers);

// [PHIÊN 21] Quản lý tài khoản, vi phạm: chỉ Ban quản lý
router.use(verifyToken, requireManager);

router.get('/', userController.getUsers);
router.post('/violations/:vid/revoke', userController.revokeViolation);
router.patch('/:id/role', userController.setRole);
router.patch('/:id/lock', userController.setLock); // [PHIÊN 13D] khóa / mở khóa CẢ tài khoản (thao tác tay)
router.get('/:id/violations', userController.getViolations);
router.post('/:id/unlock-report', userController.unlockReport);

module.exports = router;
