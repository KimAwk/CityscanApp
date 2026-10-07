const express = require('express');
const router = express.Router();
const profileController = require('../controllers/profileController');
const { verifyToken } = require('../middleware/auth');

// [PHIÊN 9] Hồ sơ của CHÍNH người đăng nhập (chỉ cần đăng nhập, không cần admin)
// Không có :id trên đường dẫn, server luôn lấy người dùng từ token nên không sửa được tài khoản người khác
router.use(verifyToken);

router.get('/', profileController.getMe);
router.put('/', profileController.updateMe);
router.put('/home', profileController.updateHome);
router.delete('/home', profileController.deleteHome);
router.post('/nearby-dangers', profileController.checkNearbyDangers);

module.exports = router;