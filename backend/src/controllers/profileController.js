const User = require('../models/User');
const Report = require('../models/Report');
const Incident = require('../models/Incident');
const { khoangCach } = require('../services/notificationService');
const { LOAI } = require('../config/categories'); // [PHIÊN 16]
const { TRANG_THAI_BAN_DO } = require('../config/incidentFlow'); // [PHIÊN 21]
const { chuanHoaRole } = require('../config/roles');
const { SO_LAN_KHOA } = require('../config/violations');
const khoAnh = require('../services/khoAnh'); // [PHIÊN 23] ảnh lưu cả trong MongoDB
const bcrypt = require('bcryptjs'); // [PHIÊN 27] đổi mật khẩu
const fb = require('../services/firebaseAuth');
const { chuanHoaSdt } = require('../utils/soDienThoai'); // [PHIÊN 27]
const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

// [PHIÊN 27] Mật khẩu hiện tại có đúng không (giống lúc đăng nhập: mật khẩu CityScan hoặc mật khẩu
// mới đặt qua email bên Firebase)
const dungMatKhauHienTai = async (u, matKhau) => {
  if (!matKhau) return false;
  if (await bcrypt.compare(matKhau, u.password)) return true;
  if (u.email && u.firebase_uid) {
    const uid = await fb.kiemTraMatKhau(u.email, matKhau).catch(() => null);
    return Boolean(uid && uid === u.firebase_uid);
  }
  return false;
};

// [PHIÊN 27] Tên đăng nhập: 3-30 ký tự chữ không dấu, số, dấu chấm, gạch dưới (giống lúc đăng ký);
// tự đổi được 3 tháng 1 lần, không trùng tài khoản khác (không phân biệt hoa thường)
const USERNAME_REGEX = /^[a-zA-Z0-9_.]{3,30}$/;
const THANG_GIUA_2_LAN_DOI_TEN = 3;
const thoatRegex = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const ngayDuocDoiTen = (u) => {
  if (!u.username_changed_at) return null; // chưa đổi lần nào: đổi được ngay
  const t = new Date(u.username_changed_at);
  t.setMonth(t.getMonth() + THANG_GIUA_2_LAN_DOI_TEN);
  return t;
};
const ngayVN = (t) => t.toLocaleDateString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' });

// [PHIÊN 9] TÀI KHOẢN NGƯỜI DÙNG: thông tin, địa chỉ nhà, cảnh báo quanh chỗ đang đi
const BAN_KINH_CHO_PHEP = [1000, 2000, 5000]; // mét: người dùng chọn 1, 2 hoặc 5 km cho nhà
const BAN_KINH_DANG_DI = 2000;                // mét: cố định khi đang di chuyển
const BAN_KINH_TRAI_DAT = 6378100;

const docToaDo = (body) => {
  const latitude = parseFloat(body?.latitude);
  const longitude = parseFloat(body?.longitude);
  if (Number.isNaN(latitude) || Number.isNaN(longitude) ||
      Math.abs(latitude) > 90 || Math.abs(longitude) > 180) return null;
  return { latitude, longitude };
};

// Tìm sự cố đang hiện trên bản đồ, ở các mức cho trước, trong bán kính quanh 1 điểm
const timSuCoQuanh = async ([lng, lat], banKinh, cacMuc, gioiHan = 10) => {
  const ds = await Incident.find({
    status: { $in: TRANG_THAI_BAN_DO }, // [PHIÊN 21] đang xử lý vẫn còn nguy hiểm
    category_code: { $in: LOAI }, // [PHIÊN 16] bỏ loại đã ngừng dùng
    severity: { $in: cacMuc },
    location: { $geoWithin: { $centerSphere: [[lng, lat], banKinh / BAN_KINH_TRAI_DAT] } }
  }).select('_id category_code severity location').lean();

  return ds
    .map(i => ({
      id: i._id,
      category_code: i.category_code,
      severity: i.severity,
      latitude: i.location.coordinates[1],
      longitude: i.location.coordinates[0],
      distance_m: Math.round(khoangCach([lng, lat], i.location.coordinates))
    }))
    .sort((a, b) => a.distance_m - b.distance_m)
    .slice(0, gioiHan);
};

// THÔNG TIN TÀI KHOẢN CỦA TÔI + thống kê + sự cố quanh nhà
exports.getMe = async (req, res) => {
  try {
    const u = await User.findById(req.user._id).lean();
    if (!u) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    // [PHIÊN 24] Chưa xác minh email thì hỏi lại Firebase (người dùng vừa bấm link xong)
    if (u.email && !u.email_verified) {
      await require('../services/firebaseAuth').capNhatXacMinh(u).catch(() => {});
    }

    const [tongBaoCao, daDuyet] = await Promise.all([
      Report.countDocuments({ user_id: u._id }),
      Report.countDocuments({ user_id: u._id, status: 'confirmed' })
    ]);

    const coNha = Boolean(u.home_location?.coordinates?.length);
    const banKinhNha = u.home_alert_radius || 1000;

    // Chỉ trả về trường cần hiện, KHÔNG trả mật khẩu hay token thiết bị
    res.json({
      id: u._id,
      username: u.username,
      full_name: u.full_name || '',
      avatar_url: u.avatar_url || '', // [PHIÊN 12]
      // [PHIÊN 24] email + đã xác minh chưa (tài khoản cũ không có email coi như đã xác minh)
      email: u.email || '',
      email_verified: !u.email || u.email_verified === true || Boolean(u.phone),
      email_confirmed: u.email_verified === true, // [PHIÊN 27] email đã bấm link xác minh thật chưa
      phone: u.phone || '', // [PHIÊN 27]
      auth_provider: u.auth_provider || 'password',
      role: chuanHoaRole(u.role),
      created_at: u.created_at,
      // [PHIÊN 27] Thông tin cá nhân
      birth_date: u.birth_date || null,
      username_changed_at: u.username_changed_at || null,
      username_next_change_at: (() => {
        const t = ngayDuocDoiTen(u);
        return t && t > new Date() ? t : null; // null = đổi được ngay
      })(),
      // [PHIÊN 21] vi phạm + khóa quyền gửi báo cáo (người dân xem ở Tài khoản)
      strikes: u.reject_strikes || 0,
      strike_limit: SO_LAN_KHOA,
      report_locked: u.report_locked === true,
      report_locked_reason: u.report_locked_reason || '',
      report_locked_at: u.report_locked_at || null,
      stats: { total_reports: tongBaoCao, confirmed_reports: daDuyet },
      home: coNha
        ? {
            latitude: u.home_location.coordinates[1],
            longitude: u.home_location.coordinates[0],
            address_text: u.home_address_text || '',
            alert_radius: banKinhNha
          }
        : null,
      dangers_near_home: coNha
        ? await timSuCoQuanh(u.home_location.coordinates, banKinhNha, ['high', 'danger'], 5)
        : []
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// SỬA HỌ TÊN / NGÀY SINH. Body: { "full_name": "Huỳnh Minh Cường", "birth_date": "2004-12-08" | null }
// [PHIÊN 27] Gửi trường nào thì sửa trường đó
exports.updateMe = async (req, res) => {
  try {
    const sua = {};
    if (req.body?.full_name !== undefined) {
      const fullName = String(req.body.full_name || '').trim();
      if (fullName.length < 2 || fullName.length > 60) {
        return res.status(400).json({ message: 'Họ tên phải từ 2 đến 60 ký tự' });
      }
      sua.full_name = fullName;
    }
    if (req.body?.birth_date !== undefined) {
      if (req.body.birth_date === null || req.body.birth_date === '') {
        sua.birth_date = null;
      } else {
        const ngay = new Date(`${String(req.body.birth_date).slice(0, 10)}T00:00:00Z`);
        const nam = ngay.getUTCFullYear();
        if (Number.isNaN(ngay.getTime()) || nam < 1900 || ngay > new Date()) {
          return res.status(400).json({ message: 'Ngày sinh không hợp lệ' });
        }
        sua.birth_date = ngay;
      }
    }
    if (!Object.keys(sua).length) return res.status(400).json({ message: 'Không có thông tin nào để sửa' });
    await User.updateOne({ _id: req.user._id }, sua);
    res.json({ message: 'Đã cập nhật thông tin' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 27] ĐỔI TÊN ĐĂNG NHẬP. Body: { "username": "cuong.huynh" }
// 3 tháng 1 lần, không trùng tài khoản khác
exports.changeUsername = async (req, res) => {
  try {
    const moi = String(req.body?.username || '').trim();
    if (!USERNAME_REGEX.test(moi)) {
      return res.status(400).json({
        message: 'Tên đăng nhập 3-30 ký tự, chỉ gồm chữ không dấu, số, dấu chấm hoặc gạch dưới'
      });
    }
    const u = await User.findById(req.user._id);
    if (!u) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    if (u.username === moi) return res.status(400).json({ message: 'Tên đăng nhập mới giống tên hiện tại' });

    const duocDoi = ngayDuocDoiTen(u);
    if (duocDoi && duocDoi > new Date()) {
      return res.status(400).json({
        message: `Tên đăng nhập chỉ đổi được 3 tháng 1 lần. Bạn đổi lại được từ ngày ${ngayVN(duocDoi)}`
      });
    }
    // Chỉ đổi hoa / thường của chính tên mình thì không tính là trùng
    const trung = await User.exists({
      _id: { $ne: u._id },
      username: new RegExp(`^${thoatRegex(moi)}$`, 'i')
    });
    if (trung) return res.status(400).json({ message: 'Tên đăng nhập này đã có người dùng' });

    u.username = moi;
    u.username_changed_at = new Date();
    await u.save();
    const tiep = ngayDuocDoiTen(u);
    res.json({
      message: `Đã đổi tên đăng nhập thành ${moi}. Lần đổi tiếp theo từ ngày ${ngayVN(tiep)}`,
      username: moi,
      username_next_change_at: tiep
    });
  } catch (error) {
    if (error.code === 11000) return res.status(400).json({ message: 'Tên đăng nhập này đã có người dùng' });
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 27] ĐỔI MẬT KHẨU. Body: { "current_password": "...", "new_password": "..." }
// Tài khoản đăng ký bằng Google chưa có mật khẩu: không cần mật khẩu hiện tại (đặt mật khẩu lần đầu)
exports.changePassword = async (req, res) => {
  try {
    const cu = String(req.body?.current_password || '');
    const moi = String(req.body?.new_password || '');
    if (moi.length < 6) return res.status(400).json({ message: 'Mật khẩu mới phải có ít nhất 6 ký tự' });
    if (moi.length > 100) return res.status(400).json({ message: 'Mật khẩu mới quá dài' });

    const u = await User.findById(req.user._id);
    if (!u) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    const laGoogle = (u.auth_provider || 'password') === 'google';

    if (!laGoogle) {
      if (!cu) return res.status(400).json({ message: 'Nhập mật khẩu hiện tại' });
      if (!(await dungMatKhauHienTai(u, cu))) return res.status(400).json({ message: 'Mật khẩu hiện tại không đúng' });
      if (cu === moi) return res.status(400).json({ message: 'Mật khẩu mới phải khác mật khẩu hiện tại' });
    }

    u.password = await bcrypt.hash(moi, await bcrypt.genSalt(10));
    await u.save();
    // Đổi luôn bên Firebase để mật khẩu cũ không còn đăng nhập được
    if (!laGoogle && u.firebase_uid) await fb.doiMatKhau(u.firebase_uid, moi);
    res.json({ message: laGoogle ? 'Đã đặt mật khẩu. Bạn đăng nhập được bằng tên đăng nhập + mật khẩu' : 'Đã đổi mật khẩu' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 27] SỐ ĐIỆN THOẠI. Body: { "phone": "0912345678" } — rỗng để xóa
// Không trùng tài khoản khác. Tài khoản đăng ký bằng số điện thoại mà chưa có email thì không xóa được
exports.changePhone = async (req, res) => {
  try {
    const nhap = String(req.body?.phone || '').trim();
    const u = await User.findById(req.user._id);
    if (!u) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });

    if (!nhap) {
      if (!u.phone) return res.status(400).json({ message: 'Tài khoản chưa có số điện thoại' });
      if (!u.email) {
        return res.status(400).json({ message: 'Tài khoản chưa có email nên không xóa được số điện thoại' });
      }
      await User.updateOne({ _id: u._id }, { $unset: { phone: 1 } });
      return res.json({ message: 'Đã xóa số điện thoại', phone: '' });
    }

    const phone = chuanHoaSdt(nhap);
    if (!phone) return res.status(400).json({ message: 'Số điện thoại không hợp lệ (VD: 0912345678)' });
    if (phone === u.phone) return res.status(400).json({ message: 'Số điện thoại mới giống số hiện tại' });
    if (await User.exists({ _id: { $ne: u._id }, phone })) {
      return res.status(400).json({ message: 'Số điện thoại này đã được dùng cho tài khoản khác' });
    }
    u.phone = phone;
    await u.save();
    res.json({ message: 'Đã lưu số điện thoại', phone });
  } catch (error) {
    if (error.code === 11000) return res.status(400).json({ message: 'Số điện thoại này đã được dùng cho tài khoản khác' });
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 27] ĐỔI / THÊM EMAIL. Body: { "email": "...", "current_password": "..." }
// Cần mật khẩu hiện tại. Email mới phải bấm link xác minh. Tài khoản Google: email gắn với Google, không đổi
exports.changeEmail = async (req, res) => {
  try {
    const email = String(req.body?.email || '').trim().toLowerCase();
    const cu = String(req.body?.current_password || '');
    if (!EMAIL_REGEX.test(email)) return res.status(400).json({ message: 'Email không hợp lệ' });

    const u = await User.findById(req.user._id);
    if (!u) return res.status(404).json({ message: 'Không tìm thấy tài khoản' });
    if ((u.auth_provider || 'password') === 'google') {
      return res.status(400).json({ message: 'Email đang gắn với tài khoản Google nên không đổi được' });
    }
    if (email === u.email) return res.status(400).json({ message: 'Email mới giống email hiện tại' });
    if (!cu) return res.status(400).json({ message: 'Nhập mật khẩu hiện tại để đổi email' });
    if (!(await dungMatKhauHienTai(u, cu))) return res.status(400).json({ message: 'Mật khẩu hiện tại không đúng' });
    if (await User.exists({ _id: { $ne: u._id }, email })) {
      return res.status(400).json({ message: 'Email này đã được dùng cho tài khoản khác' });
    }

    try {
      if (u.firebase_uid) {
        await fb.doiEmail(u.firebase_uid, email);
      } else {
        // Tài khoản chưa có bên Firebase (tạo bằng số điện thoại / tài khoản cũ): tạo mới để xác minh email
        // và dùng được "Quên mật khẩu"
        u.firebase_uid = await fb.taoTaiKhoanEmail(email, cu, u.full_name);
      }
    } catch (e) {
      return res.status(400).json({ message: e.message });
    }
    u.email = email;
    u.email_verified = false;
    await u.save();
    res.json({
      message: `Đã lưu email ${email}. Mở thư CityScan gửi và bấm link để xác minh email. Không thấy thư thì xem mục Spam.`,
      email
    });
  } catch (error) {
    if (error.code === 11000) return res.status(400).json({ message: 'Email này đã được dùng cho tài khoản khác' });
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LƯU ĐỊA CHỈ NHÀ MẶC ĐỊNH
// Body: { "latitude": 10.77, "longitude": 106.70, "address_text": "...", "alert_radius": 1000 }
exports.updateHome = async (req, res) => {
  try {
    const toaDo = docToaDo(req.body);
    if (!toaDo) return res.status(400).json({ message: 'Tọa độ không hợp lệ' });

    const banKinh = Number(req.body?.alert_radius || 1000);
    if (!BAN_KINH_CHO_PHEP.includes(banKinh)) {
      return res.status(400).json({ message: 'Bán kính chỉ được chọn 1, 2 hoặc 5 km' });
    }

    await User.updateOne(
      { _id: req.user._id },
      {
        home_location: { type: 'Point', coordinates: [toaDo.longitude, toaDo.latitude] },
        home_address_text: (req.body?.address_text || '').trim().slice(0, 200),
        home_alert_radius: banKinh
      }
    );
    res.json({ message: 'Đã lưu địa chỉ nhà' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// XÓA ĐỊA CHỈ NHÀ (không nhận cảnh báo quanh nhà nữa)
exports.deleteHome = async (req, res) => {
  try {
    await User.updateOne(
      { _id: req.user._id },
      { $unset: { home_location: '', home_address_text: '', home_alert_radius: '' } }
    );
    res.json({ message: 'Đã xóa địa chỉ nhà' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ĐANG DI CHUYỂN: app gửi vị trí hiện tại, server vừa lưu vị trí (để nhận thông báo đẩy sau này)
// vừa trả về các sự cố NGUY HIỂM trong 2 km để app hiện cảnh báo ngay
// Body: { "latitude": 10.77, "longitude": 106.70 }
exports.checkNearbyDangers = async (req, res) => {
  try {
    const toaDo = docToaDo(req.body);
    if (!toaDo) return res.status(400).json({ message: 'Tọa độ không hợp lệ' });
    const diem = [toaDo.longitude, toaDo.latitude];

    await User.updateOne(
      { _id: req.user._id },
      { last_location: { type: 'Point', coordinates: diem }, last_location_at: new Date() }
    );

    res.json({
      radius: BAN_KINH_DANG_DI,
      dangers: await timSuCoQuanh(diem, BAN_KINH_DANG_DI, ['danger'])
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// ===== [PHIÊN 12] ẢNH ĐẠI DIỆN =====

// Xóa ảnh đại diện cũ (chỉ xóa trong thư mục avatars cho an toàn)
// [PHIÊN 23] xóa cả bản trên ổ đĩa lẫn bản trong MongoDB
const xoaAnhCu = (url) => {
  if (!url || !url.startsWith('/uploads/avatars/')) return;
  khoAnh.xoaAnh(url);
};

// ĐỔI ẢNH ĐẠI DIỆN (multipart, field tên "avatar")
exports.updateAvatar = async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ message: 'Vui lòng chọn ảnh JPG hoặc PNG' });
    }
    const u = await User.findById(req.user._id).select('avatar_url').lean();
    xoaAnhCu(u?.avatar_url); // ảnh mới thay ảnh cũ, không để rác trên server

    const avatarUrl = `/uploads/avatars/${req.file.filename}`;
    await khoAnh.luuCacAnh([req.file], [avatarUrl]); // [PHIÊN 23] chép ảnh vào MongoDB
    await User.updateOne({ _id: req.user._id }, { avatar_url: avatarUrl });
    res.json({ message: 'Đã đổi ảnh đại diện', avatar_url: avatarUrl });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// XÓA ẢNH ĐẠI DIỆN (quay về chữ cái đầu của tên)
exports.deleteAvatar = async (req, res) => {
  try {
    const u = await User.findById(req.user._id).select('avatar_url').lean();
    xoaAnhCu(u?.avatar_url);
    await User.updateOne({ _id: req.user._id }, { avatar_url: '' });
    res.json({ message: 'Đã xóa ảnh đại diện' });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};