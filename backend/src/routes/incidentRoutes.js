const express = require('express');
const router = express.Router();
const incidentController = require('../controllers/incidentController');
const {
  verifyToken, requireStaff, requireModerator, requireCoordinator
} = require('../middleware/auth');

// [PHIÊN 8] Người dùng xác nhận "Vẫn còn / Đã hết" (chỉ cần đăng nhập)
// Đặt TRƯỚC router.use bên dưới, vì router.use chỉ áp dụng cho các route khai báo SAU nó
router.post('/:id/vote', verifyToken, incidentController.voteIncident);

// [PHIÊN 21] Phân quyền theo vai trò:
//   Kiểm duyệt viên (+ Ban quản lý): danh sách duyệt, duyệt / từ chối, nghiệm thu
//   Mọi nhân sự: xem chi tiết 1 sự cố (nhân viên hiện trường xem trước khi nhận việc)
//   Kiểm duyệt viên: điều phối (thu hồi việc, giao việc cho nhân viên)
router.get('/admin', verifyToken, requireModerator, incidentController.getAdminIncidents);
router.get('/admin/stats', verifyToken, requireModerator, incidentController.getAdminStats); // PHẢI trước /admin/:id
router.get('/admin/:id', verifyToken, requireStaff, incidentController.getIncidentDetail);
router.post('/admin/:id/approve', verifyToken, requireModerator, incidentController.approveIncident);
router.post('/admin/:id/reject', verifyToken, requireModerator, incidentController.rejectIncident);
router.post('/admin/:id/resolve', verifyToken, requireModerator, incidentController.resolveIncident);
router.post('/admin/:id/verify', verifyToken, requireModerator, incidentController.verifyIncident);
router.post('/admin/:id/revoke', verifyToken, requireCoordinator, incidentController.revokeIncident);
router.post('/admin/:id/assign', verifyToken, requireCoordinator, incidentController.assignIncident);

module.exports = router;
