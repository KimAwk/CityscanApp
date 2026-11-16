const express = require('express');
const router = express.Router();
const taskController = require('../controllers/taskController');
const upload = require('../config/upload');
const { verifyToken, requireFieldOfficer } = require('../middleware/auth');

// [PHIÊN 21] Việc của Nhân viên hiện trường: phải đăng nhập VÀ là Nhân viên hiện trường
router.use(verifyToken, requireFieldOfficer);

router.get('/', taskController.getTasks);
router.get('/me/stats', taskController.getMyStats); // đặt TRƯỚC /:id
router.get('/:id', taskController.getTask);
router.post('/:id/claim', taskController.claimTask);
router.post('/:id/complete', upload.array('images', 3), taskController.completeTask);

module.exports = router;
