const Notification = require('../models/Notification');
const User = require('../models/User');
const { guiDay } = require('./pushService');
const { xoaHet } = require('./boNhoTam');
const { SO_LAN_KHOA } = require('./strikeService'); // [PHIÊN 14B]

const { TEN_LOAI_THUONG: TEN_LOAI } = require('../config/categories'); // [PHIÊN 14D]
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
    xoaHet(); // người nhận mở danh sách là thấy ngay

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
// [PHIÊN 21] dangXuLy = true: sự cố đã có nhân viên đang xử lý (báo trùng được gộp vào)
exports.baoDaDuyet = (userIds, suCo, { boiAI = false, dangXuLy = false } = {}) =>
  taoThongBao(userIds, {
    type: 'report_approved',
    title: boiAI ? 'Báo cáo đã được AI xác nhận' : 'Báo cáo đã được duyệt',
    body: `Báo cáo ${TEN_LOAI[suCo.category_code] || 'sự cố'} của bạn đã được ` +
      (boiAI ? 'AI xác nhận tự động' : 'duyệt') +
      (suCo.severity ? ` (mức ${TEN_MUC[suCo.severity]})` : '') +
      (dangXuLy
        ? '. Sự cố này đã có nhân viên hiện trường đang xử lý, bạn sẽ được báo khi xong. Cảm ơn bạn!'
        : ' và đang hiện trên bản đồ. Cảm ơn bạn đã phản ánh!'),
    incident_id: suCo._id
  });

// Báo cáo bị từ chối (kèm lý do)
// [PHIÊN 14B] viPham (không bắt buộc): Map userId -> { strikes, locked } để báo thêm số lần vi phạm
// [PHIÊN 21] viPham từ strikeService.ghiViPham: { strikes, counted, just_locked, locked }
//   - có tính vi phạm: báo "vi phạm n/3"; vừa đủ 3 thì báo đã khóa QUYỀN GỬI BÁO CÁO (không khóa tài khoản)
//   - không tính (trùng, đã xử lý, thiếu thông tin...): nói rõ để người dân yên tâm
exports.baoBiTuChoi = async (userIds, category_code, lyDo, incident_id, viPham = null) => {
  const noiDung = `Báo cáo ${TEN_LOAI[category_code] || 'sự cố'} của bạn bị từ chối. Lý do: ${lyDo}`;
  if (!viPham) {
    return taoThongBao(userIds, { type: 'report_rejected', title: 'Báo cáo bị từ chối', body: noiDung, incident_id });
  }
  // Mỗi người 1 nội dung riêng vì số lần vi phạm khác nhau
  for (const id of [...new Set((userIds || []).map(String))]) {
    const v = viPham.get(id);
    let them = '';
    if (v?.just_locked) {
      them = ` Đây là lần vi phạm thứ ${v.strikes}/${SO_LAN_KHOA} trong tháng nên bạn bị khóa QUYỀN GỬI BÁO CÁO. ` +
        'Bạn vẫn đăng nhập, xem bản đồ và nhận cảnh báo nguy hiểm bình thường. Liên hệ Ban quản lý để được mở khóa.';
    } else if (v?.counted) {
      them = ` Báo cáo này bị tính vi phạm (${v.strikes}/${SO_LAN_KHOA} trong tháng này). ` +
        `Đủ ${SO_LAN_KHOA} vi phạm trong 1 tháng sẽ bị khóa quyền gửi báo cáo; ` +
        'chưa đủ thì sang tháng mới được đếm lại từ 0.';
    } else if (v) {
      them = ' Lỗi này không tính vi phạm.';
    }
    const cau = them && !/[.!?]$/.test(noiDung) ? `${noiDung}.` : noiDung;
    await taoThongBao([id], {
      type: v?.just_locked ? 'report_locked' : 'report_rejected',
      title: v?.just_locked ? 'Đã khóa quyền gửi báo cáo' : 'Báo cáo bị từ chối',
      body: cau + them,
      incident_id
    });
  }
};

// [PHIÊN 25] Báo cáo được DUYỆT (sự cố có thật) nhưng người gửi chọn sai loại,
// Kiểm duyệt viên sửa lại đúng loại khi duyệt -> vẫn tính 1 vi phạm. v: { strikes, just_locked }
exports.baoDuyetNhungViPham = (userId, loaiDaChon, suCo, v) => {
  const loaiDung = TEN_LOAI[suCo.category_code] || 'loại khác';
  const loaiSai = TEN_LOAI[loaiDaChon] || 'loại khác';
  const dau = `Kiểm duyệt viên đã duyệt báo cáo của bạn nhưng sửa loại sự cố từ ${loaiSai} thành ${loaiDung}. ` +
    `Chọn sai loại sự cố bị tính 1 vi phạm (${v.strikes}/${SO_LAN_KHOA} trong tháng này).`;
  const sau = v.just_locked
    ? ' Đủ số vi phạm trong tháng nên bạn bị khóa QUYỀN GỬI BÁO CÁO. Bạn vẫn đăng nhập, xem bản đồ và nhận cảnh báo nguy hiểm bình thường.'
    : ` Đủ ${SO_LAN_KHOA} vi phạm trong 1 tháng sẽ bị khóa quyền gửi báo cáo; chưa đủ thì sang tháng mới được đếm lại từ 0.`;
  return taoThongBao([userId], {
    type: v.just_locked ? 'report_locked' : 'report_approved',
    title: v.just_locked ? 'Đã khóa quyền gửi báo cáo' : 'Đã sửa loại sự cố, tính 1 vi phạm',
    body: dau + sau,
    incident_id: suCo._id
  });
};

// Sự cố đã xử lý: báo cho tất cả người đã báo
// [PHIÊN 21] Đóng qua nghiệm thu thì nói rõ đã được nhân viên sửa và kiểm tra ảnh sau sửa
exports.baoDaXuLy = (suCo) =>
  taoThongBao(suCo.reporter_ids, {
    type: 'incident_resolved',
    title: 'Sự cố đã được xử lý',
    body: suCo.resolved_via === 'verification'
      ? `Sự cố ${TEN_LOAI[suCo.category_code] || ''} bạn báo đã được nhân viên hiện trường sửa xong ` +
        'và nghiệm thu đạt. Cảm ơn bạn đã phản ánh!'
      : `Sự cố ${TEN_LOAI[suCo.category_code] || ''} bạn báo đã được xử lý. Cảm ơn bạn!`,
    incident_id: suCo._id
  });

// ===== [PHIÊN 21] THÔNG BÁO CỦA LUỒNG XỬ LÝ + NGHIỆM THU =====
const tenHoa = (code) => (TEN_LOAI[code] || 'sự cố').replace(/^./, c => c.toUpperCase());
const diaChiNgan = (s) => (s ? ` tại ${String(s).split(',').slice(0, 2).join(',')}` : '');

// Danh sách id theo vai trò (Kiểm duyệt viên, Ban quản lý) để báo việc cần làm
const idTheoVaiTro = async (roles) =>
  (await User.find({ role: { $in: roles }, is_locked: { $ne: true } }).select('_id').lean()).map(u => u._id);

// Kiểm duyệt viên giao việc cho nhân viên
exports.baoGiaoViec = (officerId, suCo, diaChi = '') =>
  taoThongBao([officerId], {
    type: 'task_assigned',
    title: 'Bạn được giao 1 việc mới',
    body: `${tenHoa(suCo.category_code)}${suCo.severity ? ` mức ${TEN_MUC[suCo.severity]}` : ''}${diaChiNgan(diaChi)}. ` +
      'Mở "Việc của tôi" để xem chi tiết và chỉ đường.',
    incident_id: suCo._id
  });

// Kiểm duyệt viên thu hồi việc (quá hạn, nhân viên bận...)
exports.baoThuHoiViec = (officerId, suCo, lyDo) =>
  taoThongBao([officerId], {
    type: 'task_revoked',
    title: 'Việc đã được thu hồi',
    body: `Kiểm duyệt viên đã thu hồi việc ${TEN_LOAI[suCo.category_code] || 'sự cố'} bạn đang làm. Lý do: ${lyDo}`,
    incident_id: suCo._id
  });

// Nhân viên gửi ảnh sau khi sửa: báo Kiểm duyệt viên (chưa có ai thì báo Ban quản lý)
exports.baoCanNghiemThu = async (suCo, tenNhanVien) => {
  let ids = await idTheoVaiTro(['moderator']);
  if (ids.length === 0) ids = await idTheoVaiTro(['manager']);
  return taoThongBao(ids, {
    type: 'verification_needed',
    title: 'Có việc chờ nghiệm thu',
    body: `${tenNhanVien || 'Nhân viên hiện trường'} đã báo sửa xong ${TEN_LOAI[suCo.category_code] || 'sự cố'}. ` +
      'Hãy so ảnh trước / sau để nghiệm thu.',
    incident_id: suCo._id
  });
};

// Nghiệm thu đạt: báo nhân viên
exports.baoNghiemThuDat = (officerId, suCo) =>
  taoThongBao([officerId], {
    type: 'task_verified',
    title: 'Nghiệm thu đạt',
    body: `Việc ${TEN_LOAI[suCo.category_code] || 'sự cố'} của bạn đã được nghiệm thu đạt. Cảm ơn bạn!`,
    incident_id: suCo._id
  });

// Nghiệm thu không đạt: trả lại đúng nhân viên đó, kèm lý do
exports.baoTraLaiViec = (officerId, suCo, lyDo) =>
  taoThongBao([officerId], {
    type: 'task_returned',
    title: 'Nghiệm thu chưa đạt, cần làm lại',
    body: `Việc ${TEN_LOAI[suCo.category_code] || 'sự cố'} chưa đạt. Lý do: ${lyDo}`,
    incident_id: suCo._id
  });

// Quá hạn xử lý: báo Kiểm duyệt viên để điều phối (chưa có ai thì báo Ban quản lý),
// và nhân viên đang giữ việc nếu có
exports.baoQuaHan = async (suCo, soGioQua) => {
  let dieuPhoi = await idTheoVaiTro(['moderator']);
  if (dieuPhoi.length === 0) dieuPhoi = await idTheoVaiTro(['manager']);
  const gio = Math.max(1, Math.round(soGioQua));
  await taoThongBao(dieuPhoi, {
    type: 'task_overdue',
    title: '⏰ Sự cố quá hạn xử lý',
    body: `${tenHoa(suCo.category_code)}${suCo.severity ? ` mức ${TEN_MUC[suCo.severity]}` : ''} đã quá hạn ${gio} giờ, ` +
      (suCo.assignee ? 'nhân viên vẫn đang xử lý. Có thể thu hồi để giao người khác.' : 'chưa có nhân viên nhận.'),
    incident_id: suCo._id
  });
  if (suCo.assignee) {
    await taoThongBao([suCo.assignee], {
      type: 'task_overdue',
      title: '⏰ Việc của bạn đã quá hạn',
      body: `Việc ${TEN_LOAI[suCo.category_code] || 'sự cố'} đã quá hạn xử lý. Hãy hoàn thành sớm hoặc báo Kiểm duyệt viên.`,
      incident_id: suCo._id
    });
  }
};

// Ban quản lý mở khóa quyền gửi báo cáo
exports.baoMoKhoa = (userId, lyDo) =>
  taoThongBao([userId], {
    type: 'report_unlocked',
    title: 'Đã mở khóa quyền gửi báo cáo',
    body: `Ban quản lý đã mở khóa cho bạn. Lý do: ${lyDo}. Số vi phạm được đếm lại từ 0.`
  });

// Ban quản lý thu hồi 1 vi phạm (từ chối sai)
exports.baoThuHoiViPham = (userId, strikes, moKhoa) =>
  taoThongBao([userId], {
    type: moKhoa ? 'report_unlocked' : 'violation_revoked',
    title: moKhoa ? 'Đã mở khóa quyền gửi báo cáo' : 'Một vi phạm đã được thu hồi',
    body: `Ban quản lý đã xem lại và thu hồi 1 vi phạm của bạn. Hiện còn ${strikes}/${SO_LAN_KHOA} vi phạm.` +
      (moKhoa ? ' Bạn đã gửi báo cáo lại được.' : '')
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