const Notification = require('../models/Notification');
const User = require('../models/User');
const { guiDay } = require('./pushService');
const { SO_LAN_KHOA } = require('./strikeService'); // [PHIÊN 14B]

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
// [PHIÊN 14B] boiAI = true: báo cáo do AI tự duyệt
exports.baoDaDuyet = (userIds, suCo, { boiAI = false } = {}) =>
  taoThongBao(userIds, {
    type: 'report_approved',
    title: boiAI ? 'Báo cáo đã được AI xác nhận' : 'Báo cáo đã được duyệt',
    body: `Báo cáo ${TEN_LOAI[suCo.category_code] || 'sự cố'} của bạn đã được ` +
      (boiAI ? 'AI xác nhận tự động' : 'duyệt') +
      (suCo.severity ? ` (mức ${TEN_MUC[suCo.severity]})` : '') +
      ' và đang hiện trên bản đồ. Cảm ơn bạn đã phản ánh!',
    incident_id: suCo._id
  });

// Báo cáo bị từ chối (kèm lý do)
// [PHIÊN 14B] viPham (không bắt buộc): Map userId -> { strikes, locked } để báo thêm số lần vi phạm
exports.baoBiTuChoi = async (userIds, category_code, lyDo, incident_id, viPham = null) => {
  const noiDung = `Báo cáo ${TEN_LOAI[category_code] || 'sự cố'} của bạn bị từ chối. Lý do: ${lyDo}`;
  if (!viPham) {
    return taoThongBao(userIds, { type: 'report_rejected', title: 'Báo cáo bị từ chối', body: noiDung, incident_id });
  }
  // Mỗi người 1 nội dung riêng vì số lần vi phạm khác nhau
  for (const id of [...new Set((userIds || []).map(String))]) {
    const v = viPham.get(id);
    const them = !v ? ''
      : v.locked
        ? ` Bạn đã bị từ chối ${v.strikes}/${SO_LAN_KHOA} lần nên tài khoản đã bị khóa.`
        : ` Cảnh báo: bạn đã bị từ chối ${v.strikes}/${SO_LAN_KHOA} lần. `
          + `Đủ ${SO_LAN_KHOA} lần tài khoản sẽ bị khóa.`;
    const cau = them && !/[.!?]$/.test(noiDung) ? `${noiDung}.` : noiDung;
    await taoThongBao([id], { type: 'report_rejected', title: 'Báo cáo bị từ chối', body: cau + them, incident_id });
  }
};

// Sự cố đã xử lý: báo cho tất cả người đã báo
exports.baoDaXuLy = (suCo) =>
  taoThongBao(suCo.reporter_ids, {
    type: 'incident_resolved',
    title: 'Sự cố đã được xử lý',
    body: `Sự cố ${TEN_LOAI[suCo.category_code] || ''} bạn báo đã được xử lý. Cảm ơn bạn!`,
    incident_id: suCo._id
  });

// [PHIÊN 9] CẢNH BÁO SỰ CỐ GẦN NHÀ + GẦN CHỖ ĐANG ĐI
// - Gần nhà: sự cố mức Cao hoặc Nguy hiểm, trong bán kính người dùng tự chọn (1/2/5 km)
// - Đang di chuyển: chỉ mức Nguy hiểm, trong 2 km quanh vị trí cập nhật trong 24 giờ
// Mỗi người chỉ nhận 1 thông báo cho 1 sự cố (ở gần cả nhà lẫn chỗ đang đứng thì ưu tiên báo "gần nhà")
const HANG_MUC = { low: 1, medium: 2, high: 3, danger: 4 };
const BAN_KINH_NHA_TOI_DA = 5000; // mét, bằng lựa chọn lớn nhất người dùng được chọn

exports.canhBaoSuCoGanDay = async (suCo, mucCu) => {
  try {
    const hangMoi = HANG_MUC[suCo.severity] || 0;
    const hangCu = HANG_MUC[mucCu] || 0;
    // Gần nhà: vừa lên tới mức Cao/Nguy hiểm (hoặc từ Cao lên Nguy hiểm)
    const baoNha = hangMoi >= HANG_MUC.high && hangMoi > hangCu;
    // Đang đi đường: chỉ khi vừa thành Nguy hiểm
    const baoDuong = suCo.severity === 'danger' && mucCu !== 'danger';
    if (!baoNha && !baoDuong) return 0;

    const tam = suCo.location.coordinates; // [kinh độ, vĩ độ]
    const daBao = (suCo.reporter_ids || []).map(String);
    const tenLoai = (TEN_LOAI[suCo.category_code] || 'sự cố').replace(/^./, c => c.toUpperCase());
    const muc = TEN_MUC[suCo.severity];
    const guiCho = new Map(); // userId -> nội dung thông báo

    if (baoNha) {
      // Lấy rộng 5 km, rồi lọc lại theo bán kính riêng mỗi người chọn
      const nhaGan = await User.find({
        _id: { $nin: daBao },
        home_location: {
          $geoWithin: { $centerSphere: [tam, BAN_KINH_NHA_TOI_DA / BAN_KINH_TRAI_DAT] }
        }
      }).select('_id home_location home_alert_radius').lean();

      for (const u of nhaGan) {
        const met = khoangCach(tam, u.home_location.coordinates);
        if (met > (u.home_alert_radius || 1000)) continue;
        guiCho.set(String(u._id), {
          type: 'danger_near_home',
          title: '🏠 Sự cố gần nhà bạn',
          body: `${tenLoai} mức ${muc} cách nhà bạn khoảng ${Math.round(met / 10) * 10} m.`
        });
      }
    }

    if (baoDuong) {
      const dangDi = await User.find({
        _id: { $nin: daBao },
        last_location_at: { $gte: new Date(Date.now() - VI_TRI_CON_HAN) },
        last_location: {
          $geoWithin: { $centerSphere: [tam, BAN_KINH_CANH_BAO / BAN_KINH_TRAI_DAT] }
        }
      }).select('_id last_location').lean();

      for (const u of dangDi) {
        if (guiCho.has(String(u._id))) continue; // đã báo "gần nhà" rồi
        const met = Math.round(khoangCach(tam, u.last_location.coordinates) / 10) * 10;
        guiCho.set(String(u._id), {
          type: 'danger_nearby',
          title: '⚠️ Sự cố nguy hiểm gần bạn',
          body: `${tenLoai} mức Nguy hiểm cách bạn khoảng ${met} m. Hãy tránh khu vực này.`
        });
      }
    }

    for (const [userId, noiDung] of guiCho) {
      await taoThongBao([userId], { ...noiDung, incident_id: suCo._id });
    }
    console.log(`⚠️ Đã cảnh báo ${guiCho.size} người ở gần sự cố ${suCo._id}`);
    return guiCho.size;
  } catch (error) {
    console.error('Lỗi cảnh báo người ở gần:', error.message);
    return 0;
  }
};

exports.khoangCach = khoangCach;
exports.taoThongBao = taoThongBao; // [PHIÊN 7B] dùng cho script gửi thử