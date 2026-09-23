const express = require('express');
const router = express.Router();
const reportController = require('../controllers/reportController');
const upload = require('../config/upload');

// upload.array('images', 3) = nhận tối đa 3 ảnh, tên trường là 'images'
router.post('/', upload.array('images', 3), reportController.createReport);

// Lấy phản ánh cho bản đồ
router.get('/map', reportController.getMapReports);

// Admin
router.get('/admin/pending', reportController.getPendingReports);
router.post('/admin/:id/confirm', reportController.confirmReport);
router.post('/admin/:id/reject', reportController.rejectReport);

module.exports = router;
