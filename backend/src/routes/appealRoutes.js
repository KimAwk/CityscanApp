const express = require('express');
const router = express.Router();
const { verifyToken, requireModerator } = require('../middleware/auth');
const appealController = require('../controllers/appealController');

// [PHIÊN 25] Yêu cầu kiểm tra lại khi bị khóa quyền gửi báo cáo
router.get('/mine', verifyToken, appealController.getMine);
router.post('/', verifyToken, appealController.create);
router.get('/', verifyToken, requireModerator, appealController.list);
router.post('/:id/decide', verifyToken, requireModerator, appealController.decide);

module.exports = router;
