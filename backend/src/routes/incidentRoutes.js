const express = require('express');
const router = express.Router();
const incidentController = require('../controllers/incidentController');
const { verifyToken, requireAdmin } = require('../middleware/auth');

// Tất cả route sự cố ở đây đều dành cho admin
router.use(verifyToken, requireAdmin);

router.get('/admin', incidentController.getAdminIncidents);
router.get('/admin/:id', incidentController.getIncidentDetail);
router.post('/admin/:id/approve', incidentController.approveIncident);
router.post('/admin/:id/reject', incidentController.rejectIncident);
router.post('/admin/:id/resolve', incidentController.resolveIncident);

module.exports = router;