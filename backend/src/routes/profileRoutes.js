const express = require('express');
const fs = require('fs');
const path = require('path');
const multer = require('multer');
const router = express.Router();
const profileController = require('../controllers/profileController');
const { verifyToken } = require('../middleware/auth');

// [PHIÊN 12] Ảnh đại diện lưu ở backend/uploads/avatars (tự tạo thư mục nếu chưa có)
const THU_MUC_AVATAR = path.join(__dirname, '..', '..', 'uploads', 'avatars');
fs.mkdirSync(THU_MUC_AVATAR, { recursive: true });

const upload = multer({
  storage: multer.diskStorage({
    destination: THU_MUC_AVATAR,
    // Tên file = mã người dùng + thời gian: đổi ảnh là tên mới, app không hiện nhầm ảnh cũ
    filename: (req, file, cb) => {
      const duoi = (path.extname(file.originalname) || '.jpg').toLowerCase();
      cb(null, `${req.user._id}_${Date.now()}${duoi}`);
    }
  }),
  limits: { fileSize: 5 * 1024 * 1024 }, // tối đa 5 MB
  fileFilter: (req, file, cb) => cb(null, /^image\/(jpeg|png|webp)$/.test(file.mimetype))
});

// Bọc multer để lỗi (ảnh quá lớn...) trả về JSON dễ hiểu thay vì trang lỗi HTML
const nhanAnh = (req, res, next) =>
  upload.single('avatar')(req, res, (err) => {
    if (!err) return next();
    const message = err.code === 'LIMIT_FILE_SIZE' ? 'Ảnh tối đa 5 MB' : 'Không nhận được ảnh';
    res.status(400).json({ message });
  });

// [PHIÊN 9] Hồ sơ của CHÍNH người đăng nhập (chỉ cần đăng nhập, không cần admin)
// Không có :id trên đường dẫn, server luôn lấy người dùng từ token nên không sửa được tài khoản người khác
router.use(verifyToken);

router.get('/', profileController.getMe);
router.put('/', profileController.updateMe);
router.put('/username', profileController.changeUsername); // [PHIÊN 27] 3 tháng 1 lần
router.put('/password', profileController.changePassword); // [PHIÊN 27]
router.put('/phone', profileController.changePhone);       // [PHIÊN 27]
router.put('/email', profileController.changeEmail);       // [PHIÊN 27]
router.put('/home', profileController.updateHome);
router.delete('/home', profileController.deleteHome);
router.post('/nearby-dangers', profileController.checkNearbyDangers);
router.put('/avatar', nhanAnh, profileController.updateAvatar);   // [PHIÊN 12]
router.delete('/avatar', profileController.deleteAvatar);          // [PHIÊN 12]

module.exports = router;