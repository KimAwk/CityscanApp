const Notification = require('../models/Notification');
const User = require('../models/User');
const { guiDay } = require('./pushService');

const TEN_LOAI = {
  pothole: 'ổ gà',
  flood: 'ngập nước',
  landslide: 'sụt lở',
  fallen_tree: 'cây đổ',
  other: 'sự cố'
};
const TEN_MUC = { low: 'Thấp', medium: 'Trung bình', high: 'Cao', danger: 'Nguy hiểm' };

const BAN_KINH_CANH_BAO = 2000; // mét: người ở trong 2 km mới nhận cảnh báo nguy hiểm
const VI_TRI_CON_HAN = 24 * 60 * 60 * 1000; // chỉ tin vị trí cập nhật trong 24 giờ gần đây
const BAN_KINH_TRAI_DAT = 6378100; // mét

// Khoảng cách giữa 2 điểm [kinh độ, vĩ độ] trên mặt đất (mét), công thức haversine
const khoangCach = ([lng1, lat1], [lng2, lat2]) => {
  const rad = (d) => (d * Math.PI) / 180;
  const a =
    Math.sin(rad(lat2 - lat1) / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lng2 - lng1) / 2) ** 2;
  return 2 * BAN_KINH_TRAI_DAT * Math.asin(Math.sqrt(a));
};

// Tạo cùng 1 thông báo cho nhiều người (bỏ trùng)
// Lỗi ở đây chỉ ghi log, KHÔNG làm hỏng thao tác chính (duyệt, từ chối...)
const taoThongBao = async (userIds, { type, title, body, incident_id }) => {
  try {
    const ids = [...new Set((userIds || []).filter(Boolean).map(String))];
    if (ids.length === 0) return 0;
    await Notification.insertMany(
      ids.map(user_id => ({ user_id, type, title, body, incident_id: incident_id || null }))
    );

    // [PHIÊN 7B] Đẩy ra màn hình khóa cho những người có đăng ký thiết bị
    const users = await User.find({ _id: { $in: ids } }).select('fcm_tokens').lean();
    const tokens = users.flatMap(u => u.fcm_tokens || []);
    await guiDay(tokens, {
      title,
      body,
      data: { type, incident_id: incident_id ? String(incident_id) : '' }
    });

    return ids.length;
  } catch (error) {
    console.error('Lỗi tạo thông báo:', error.message);
    return 0;
  }
};

// Báo cáo được duyệt
exports.baoDaDuyet = (userIds, suCo) =>
  taoThongBao(userIds, {
    type: 'report_approved',
    title: 'Báo cáo đã được duyệt',
    body: `Báo cáo ${TEN_LOAI[suCo.category_code] || 'sự cố'} của bạn đã được duyệt` +
      (suCo.severity ? ` (mức ${TEN_MUC[suCo.severity]})` : '') +
      '. Cảm ơn bạn đã phản ánh!',
    incident_id: suCo._id
  });

// Báo cáo bị từ chối (kèm lý do)
exports.baoBiTuChoi = (userIds, category_code, lyDo, incident_id) =>
  taoThongBao(userIds, {
    type: 'report_rejected',
    title: 'Báo cáo bị từ chối',
    body: `Báo cáo ${TEN_LOAI[category_code] || 'sự cố'} của bạn bị từ chối. Lý do: ${lyDo}`,
    incident_id
  });

// Sự cố đã xử lý: báo cho tất cả người đã báo
exports.baoDaXuLy = (suCo) =>
  taoThongBao(suCo.reporter_ids, {
    type: 'incident_resolved',
    title: 'Sự cố đã được xử lý',
    body: `Sự cố ${TEN_LOAI[suCo.category_code] || ''} bạn báo đã được xử lý. Cảm ơn bạn!`,
    incident_id: suCo._id
  });

// Cảnh báo người ở gần khi sự cố mức Nguy hiểm được duyệt
// Không gửi cho người đã báo sự cố này (họ đã biết rồi)
exports.canhBaoNguyHiemGanDay = async (suCo) => {
  try {
    const tam = suCo.location.coordinates; // [kinh độ, vĩ độ]
    const nguoiGan = await User.find({
      _id: { $nin: suCo.reporter_ids },
      last_location_at: { $gte: new Date(Date.now() - VI_TRI_CON_HAN) },
      last_location: {
        $geoWithin: { $centerSphere: [tam, BAN_KINH_CANH_BAO / BAN_KINH_TRAI_DAT] }
      }
    })
      .select('_id last_location')
      .lean();

    // Mỗi người cách sự cố 1 khoảng khác nhau nên nội dung riêng từng người
    for (const u of nguoiGan) {
      const met = Math.round(khoangCach(tam, u.last_location.coordinates) / 10) * 10;
      await taoThongBao([u._id], {
        type: 'danger_nearby',
        title: '⚠️ Sự cố nguy hiểm gần bạn',
        body: `${(TEN_LOAI[suCo.category_code] || 'Sự cố').replace(/^./, c => c.toUpperCase())} ` +
          `mức Nguy hiểm cách bạn khoảng ${met} m. Hãy tránh khu vực này.`,
        incident_id: suCo._id
      });
    }
    console.log(`⚠️ Đã cảnh báo ${nguoiGan.length} người ở gần sự cố ${suCo._id}`);
    return nguoiGan.length;
  } catch (error) {
    console.error('Lỗi cảnh báo người ở gần:', error.message);
    return 0;
  }
};

exports.khoangCach = khoangCach;
exports.taoThongBao = taoThongBao; // [PHIÊN 7B] dùng cho script gửi thử