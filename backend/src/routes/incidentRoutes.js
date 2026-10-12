const express = require('express');
const router = express.Router();
const incidentController = require('../controllers/incidentController');
const { verifyToken, requireAdmin } = require('../middleware/auth');

// [PHIÊN 8] Người dùng xác nhận "Vẫn còn / Đã hết" (chỉ cần đăng nhập)
// Đặt TRƯỚC router.use bên dưới, vì router.use chỉ áp dụng cho các route khai báo SAU nó
router.post('/:id/vote', verifyToken, incidentController.voteIncident);
// Tất cả route sự cố ở đây đều dành cho admin
router.use(verifyToken, requireAdmin);


router.get('/admin', incidentController.getAdminIncidents);
router.get('/admin/stats', incidentController.getAdminStats); // [PHIÊN 13] PHẢI đặt trước /admin/:id
router.get('/admin/:id', incidentController.getIncidentDetail);
router.post('/admin/:id/approve', incidentController.approveIncident);
router.post('/admin/:id/reject', incidentController.rejectIncident);
router.post('/admin/:id/resolve', incidentController.resolveIncident);

module.exports = router;