const Notification = require('../models/Notification');
const User = require('../models/User');
const { guiChung } = require('../services/boNhoTam');

// DANH SÁCH THÔNG BÁO CỦA TÔI (50 cái mới nhất)
exports.getMyNotifications = async (req, res) => {
  try {
    await guiChung(res, `thong-bao:${req.user._id}`, async () => {
      const ds = await Notification.find({ user_id: req.user._id })
        .sort({ created_at: -1 })
        .limit(50)
        .lean();

      return ds.map(n => ({
        id: n._id,
        type: n.type,
        title: n.title,
        body: n.body,
        incident_id: n.incident_id,
        read: n.read,
        created_at: n.created_at
      }));
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// SỐ THÔNG BÁO CHƯA ĐỌC (app hỏi định kỳ để hiện trên chuông)
exports.getUnreadCount = async (req, res) => {
  try {
    const count = await Notification.countDocuments({ user_id: req.user._id, read: false });
    res.json({ count });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐÁNH DẤU ĐÃ ĐỌC HẾT (khi mở màn thông báo)
exports.markAllRead = async (req, res) => {
  try {
    await Notification.updateMany({ user_id: req.user._id, read: false }, { read: true });
    res.json({ message: 'Đã đọc hết' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// CẬP NHẬT VỊ TRÍ GẦN NHẤT của tôi (để nhận cảnh báo sự cố nguy hiểm ở gần)
// Body: { "latitude": 10.77, "longitude": 106.70 }
exports.updateMyLocation = async (req, res) => {
  try {
    const latitude = parseFloat(req.body?.latitude);
    const longitude = parseFloat(req.body?.longitude);
    if (Number.isNaN(latitude) || Number.isNaN(longitude) ||
        Math.abs(latitude) > 90 || Math.abs(longitude) > 180) {
      return res.status(400).json({ message: 'Tọa độ không hợp lệ' });
    }

    await User.updateOne(
      { _id: req.user._id },
      {
        last_location: { type: 'Point', coordinates: [longitude, latitude] },
        last_location_at: new Date()
      }
    );
    res.json({ message: 'Đã cập nhật vị trí' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 7B] ĐĂNG KÝ THIẾT BỊ nhận thông báo đẩy. Body: { "token": "..." }
// 1 thiết bị chỉ thuộc về người đăng nhập gần nhất trên thiết bị đó
exports.saveFcmToken = async (req, res) => {
  try {
    const token = (req.body?.token || '').trim();
    if (!token) return res.status(400).json({ message: 'Thiếu token' });

    // Gỡ token khỏi tài khoản khác (VD: trước đó máy này đăng nhập tài khoản khác)
    await User.updateMany(
      { _id: { $ne: req.user._id }, fcm_tokens: token },
      { $pull: { fcm_tokens: token } }
    );
    // $addToSet: thêm nếu chưa có, không bị trùng
    await User.updateOne({ _id: req.user._id }, { $addToSet: { fcm_tokens: token } });

    res.json({ message: 'Đã đăng ký thiết bị' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
