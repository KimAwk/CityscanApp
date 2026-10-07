const express = require('express');
const router = express.Router();
const notificationController = require('../controllers/notificationController');
const { verifyToken } = require('../middleware/auth');

// Mọi route thông báo đều cần đăng nhập, và chỉ thao tác trên dữ liệu của chính mình
router.use(verifyToken);

router.get('/', notificationController.getMyNotifications);
router.get('/unread-count', notificationController.getUnreadCount);
router.post('/read-all', notificationController.markAllRead);
router.put('/location', notificationController.updateMyLocation);
router.put('/fcm-token', notificationController.saveFcmToken); // [PHIÊN 7B]

module.exports = router;