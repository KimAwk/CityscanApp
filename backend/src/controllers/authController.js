const User = require('../models/User');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const fb = require('../services/firebaseAuth'); // [PHIÊN 24] email + Google qua Firebase Authentication
const { chuanHoaSdt, giongSdt } = require('../utils/soDienThoai'); // [PHIÊN 27]

// Hàm tạo token từ id người dùng
const taoToken = (userId) => {
  return jwt.sign({ id: userId }, process.env.JWT_SECRET, {
    expiresIn: '30d'
  });
};

// Thông tin người dùng trả về cho app (không bao giờ trả mật khẩu)
// [PHIÊN 21] role luôn là tên mới (citizen / moderator / field_officer / manager)
//            + trạng thái khóa quyền gửi báo cáo để app hiện thông báo ngay khi mở
const { chuanHoaRole } = require('../config/roles');
const { SO_LAN_KHOA } = require('../config/violations');
const thongTinUser = (user) => ({
  id: user._id,
  username: user.username,
  full_name: user.full_name,
  role: chuanHoaRole(user.role),
  report_locked: user.report_locked === true,
  report_locked_reason: user.report_locked_reason || '',
  strikes: user.reject_strikes || 0,
  strike_limit: SO_LAN_KHOA,
  // [PHIÊN 24] email_verified: tài khoản cũ không có email coi như đã xác minh (không bị chặn gửi báo cáo)
  // Tạo bằng Google thì phải bấm link xác minh; đăng ký bằng số điện thoại thì không bị chặn; email_confirmed = email đã bấm link xác minh thật chưa
  email: user.email || '',
  email_verified: !fb.phaiXacMinh(user),
  email_confirmed: user.email_verified === true,
  phone: user.phone || '',
  auth_provider: user.auth_provider || 'password'
});

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const USERNAME_REGEX = /^[a-zA-Z0-9_.]{3,30}$/;
const thoatRegex = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const maHoa = async (matKhau) => bcrypt.hash(matKhau, await bcrypt.genSalt(10));

// Che bớt email khi báo cho người chưa đăng nhập: nguyenvana@gmail.com -> ng******@gmail.com
const cheEmail = (email) => {
  const [ten, mien] = String(email).split('@');
  return `${ten.slice(0, 2)}${'*'.repeat(Math.max(ten.length - 2, 3))}@${mien}`;
};

// Tài khoản bị khóa: không cho đăng nhập (kiểm tra SAU khi đúng mật khẩu / đúng Google,
// để người lạ đoán tên đăng nhập không biết được tài khoản nào bị khóa)
const traLoiBiKhoa = (res, user) => res.status(403).json({
  code: 'ACCOUNT_LOCKED',
  message: `Tài khoản đã bị khóa${user.locked_reason ? `: ${user.locked_reason}` : ''}`
});

// ĐĂNG KÝ
// [PHIÊN 27] Đăng ký bằng SỐ ĐIỆN THOẠI (app mới) hoặc email (app cũ). Có số điện thoại thì không cần email
// [PHIÊN 24] Bắt buộc email. Firebase gửi link xác minh; chưa xác minh thì đăng nhập, xem bản đồ được
// nhưng chưa gửi được báo cáo (chống tạo tài khoản rác để lách khóa vi phạm)
exports.register = async (req, res) => {
  try {
    const username = (req.body.username || '').trim();
    const password = req.body.password || '';
    const full_name = (req.body.full_name || '').trim();
    const email = (req.body.email || '').trim().toLowerCase();
    const sdtNhap = (req.body.phone || '').trim();

    // Kiểm tra đủ thông tin
    if (!username || !password || !full_name || (!email && !sdtNhap)) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin, kể cả số điện thoại' });
    }
    if (!USERNAME_REGEX.test(username)) {
      return res.status(400).json({
        message: 'Tên đăng nhập 3-30 ký tự, chỉ gồm chữ không dấu, số, dấu _ hoặc .'
      });
    }

    // [PHIÊN 27] Đăng ký bằng số điện thoại: không tạo tài khoản Firebase, không cần xác minh email
    if (sdtNhap) {
      const phone = chuanHoaSdt(sdtNhap);
      if (!phone) return res.status(400).json({ message: 'Số điện thoại không hợp lệ (VD: 0912345678)' });
      if (password.length < 6) return res.status(400).json({ message: 'Mật khẩu phải có ít nhất 6 ký tự' });
      if (await User.exists({ username: new RegExp(`^${thoatRegex(username)}$`, 'i') })) {
        return res.status(400).json({ message: 'Tên đăng nhập đã tồn tại' });
      }
      if (await User.exists({ phone })) {
        return res.status(400).json({ message: 'Số điện thoại này đã được dùng cho tài khoản khác' });
      }
      const user = await User.create({
        username,
        password: await maHoa(password),
        full_name,
        phone,
        auth_provider: 'password',
        role: 'citizen'
      });
      return res.status(201).json({
        token: taoToken(user._id),
        user: thongTinUser(user),
        message: 'Đăng ký thành công'
      });
    }

    if (!EMAIL_REGEX.test(email)) {
      return res.status(400).json({ message: 'Email không hợp lệ' });
    }
    if (password.length < 6) {
      return res.status(400).json({ message: 'Mật khẩu phải có ít nhất 6 ký tự' });
    }

    // Kiểm tra username / email đã tồn tại chưa
    if (await User.exists({ username: new RegExp(`^${thoatRegex(username)}$`, 'i') })) {
      return res.status(400).json({ message: 'Tên đăng nhập đã tồn tại' });
    }
    const daCoEmail = await User.findOne({ email }).select('auth_provider');
    if (daCoEmail) {
      return res.status(400).json({
        message: daCoEmail.auth_provider === 'google'
          ? 'Email này đã dùng để đăng nhập bằng Google. Hãy bấm "Đăng nhập bằng Google"'
          : 'Email này đã được dùng cho tài khoản khác'
      });
    }

    // Tạo tài khoản bên Firebase + gửi email xác minh
    let uid;
    try {
      uid = await fb.taoTaiKhoanEmail(email, password, full_name);
    } catch (e) {
      return res.status(400).json({ message: e.message });
    }

    // Tạo người dùng mới. Role luôn là 'citizen' (Người dân), KHÔNG lấy role từ request
    let user;
    try {
      user = await User.create({
        username,
        password: await maHoa(password),
        full_name,
        email,
        email_verified: false,
        firebase_uid: uid,
        auth_provider: 'password',
        role: 'citizen'
      });
    } catch (e) {
      await fb.xoaTaiKhoan(uid); // tạo bên CityScan lỗi thì dọn tài khoản Firebase vừa tạo
      throw e;
    }

    res.status(201).json({
      token: taoToken(user._id),
      user: thongTinUser(user),
      message: `Đã gửi email xác minh tới ${email}. Mở thư và bấm vào link để kích hoạt việc gửi báo cáo.`
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 27] Tìm tài khoản theo tên đăng nhập, email hoặc số điện thoại
const timTaiKhoan = async (nhap) => {
  if (nhap.includes('@')) return User.findOne({ email: nhap.toLowerCase() });
  const sdt = giongSdt(nhap) ? chuanHoaSdt(nhap) : null;
  if (sdt) {
    const theoSdt = await User.findOne({ phone: sdt });
    if (theoSdt) return theoSdt;
  }
  return User.findOne({ username: nhap });
};

// ĐĂNG NHẬP bằng tên đăng nhập, email HOẶC số điện thoại
exports.login = async (req, res) => {
  try {
    const tenDangNhap = (req.body.username || '').trim();
    const password = req.body.password || '';

    if (!tenDangNhap || !password) {
      return res.status(400).json({ message: 'Vui lòng nhập đủ thông tin' });
    }

    const user = await timTaiKhoan(tenDangNhap);
    if (!user) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    let dungMatKhau = await bcrypt.compare(password, user.password);
    // [PHIÊN 24] Vừa đặt lại mật khẩu qua email (Firebase giữ mật khẩu mới): hỏi Firebase,
    // đúng thì cập nhật luôn mật khẩu bên CityScan
    if (!dungMatKhau && user.email && user.firebase_uid) {
      const uid = await fb.kiemTraMatKhau(user.email, password);
      if (uid && uid === user.firebase_uid) {
        dungMatKhau = true;
        user.password = await maHoa(password);
        user.password_reset_at = null; // [DF_18] mật khẩu mới đã được nhận
        await user.save();
      }
    } else if (dungMatKhau && user.password_reset_at && user.email && user.firebase_uid) {
      // [DF_18] Đã xin link đặt lại mật khẩu: mật khẩu cũ chỉ dùng được khi CHƯA đặt mật khẩu mới.
      // Trước đây không hỏi Firebase nên mật khẩu cũ vẫn đăng nhập được
      const tt = await fb.tinhTrangMatKhau(user, password);
      if (tt === 'khong_ro') {
        return res.status(503).json({
          message: 'Chưa kiểm tra được mật khẩu bạn vừa đặt lại. Vui lòng thử lại sau ít phút'
        });
      }
      if (tt === 'da_doi') dungMatKhau = false;
    }
    if (!dungMatKhau) {
      return res.status(400).json({ message: 'Sai tên đăng nhập hoặc mật khẩu' });
    }

    // [PHIÊN 13D] Tài khoản bị khóa thì không cho đăng nhập
    if (user.is_locked) return traLoiBiKhoa(res, user);

    await fb.capNhatXacMinh(user); // [PHIÊN 24] vừa bấm link xác minh thì cập nhật luôn

    res.json({
      token: taoToken(user._id),
      user: thongTinUser(user)
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 24] Tạo tên đăng nhập từ email Google: nguyen.van.a@gmail.com -> nguyen.van.a (trùng thì thêm số)
const taoTenDangNhap = async (email) => {
  let goc = String(email).split('@')[0].toLowerCase().replace(/[^a-z0-9_.]/g, '').slice(0, 24);
  if (goc.length < 3) goc = `user${goc}`;
  for (let i = 0; i < 20; i++) {
    const ten = i === 0 ? goc : `${goc}${crypto.randomInt(100, 10000)}`;
    if (!(await User.exists({ username: new RegExp(`^${thoatRegex(ten)}$`, 'i') }))) return ten;
  }
  return `${goc}${Date.now().toString(36)}`;
};

// [PHIÊN 24] ĐĂNG NHẬP BẰNG GOOGLE. Lần đầu thì tự tạo tài khoản Người dân.
// Mỗi tài khoản Google chỉ gắn với 1 tài khoản CityScan (theo mã Firebase và email)
exports.loginGoogle = async (req, res) => {
  try {
    const idToken = req.body.id_token;
    if (!idToken) return res.status(400).json({ message: 'Thiếu thông tin đăng nhập Google' });

    // Người dùng vừa bấm link trong Gmail rồi đăng nhập lại: ghi nhận đã xác minh TRƯỚC khi đăng nhập Google,
    // vì đăng nhập Google sẽ làm đổi trạng thái xác minh bên Firebase
    const emailMa = fb.emailTrongMaGoogle(idToken);
    const daCo = emailMa ? await User.findOne({ email: emailMa }) : null;
    if (daCo && fb.phaiXacMinh(daCo)) await fb.capNhatXacMinh(daCo);

    let g;
    try {
      g = await fb.xacThucGoogle(idToken);
    } catch (e) {
      return res.status(400).json({ message: e.message });
    }
    if (!g.email) return res.status(400).json({ message: 'Tài khoản Google không có email' });

    let user = await User.findOne({ firebase_uid: g.uid }) || await User.findOne({ email: g.email });
    if (user) {
      if (user.is_locked) return traLoiBiKhoa(res, user);
      // Tài khoản đăng ký bằng email trước đó: gắn thêm Google
      let doi = false;
      if (!user.firebase_uid) { user.firebase_uid = g.uid; doi = true; }
      if (!user.email) { user.email = g.email; doi = true; }
      // Chưa bấm link xác minh thì vẫn phải xác minh, không vì đăng nhập Google mà được bỏ qua.
      // Không đặt lại được bên Firebase thì coi như đã xác minh, để người dùng không bị kẹt
      const conPhaiXacMinh = fb.phaiXacMinh(user) && await fb.batXacMinhLai(g.uid);
      if (!conPhaiXacMinh && g.emailVerified && !user.email_verified) { user.email_verified = true; doi = true; }
      if (doi) await user.save();
    } else {
      // Lần đầu đăng nhập Google: đăng nhập được ngay, nhưng phải bấm link xác minh trong Gmail mới gửi báo cáo được
      const phaiBamLink = await fb.batXacMinhLai(g.uid);
      user = await User.create({
        username: await taoTenDangNhap(g.email),
        // Mật khẩu ngẫu nhiên: tài khoản Google không dùng mật khẩu CityScan.
        // Muốn đăng nhập bằng mật khẩu thì dùng "Quên mật khẩu" để đặt mật khẩu mới
        password: await maHoa(crypto.randomBytes(24).toString('hex')),
        full_name: g.ten || g.email.split('@')[0],
        email: g.email,
        email_verified: phaiBamLink ? false : g.emailVerified,
        firebase_uid: g.uid,
        auth_provider: 'google',
        role: 'citizen'
      });
      // Gửi thư xác minh, không bắt người dùng chờ. Gửi lỗi thì bấm "Gửi lại email" trong ứng dụng
      if (phaiBamLink) {
        fb.guiLaiXacMinh(g.uid).catch((e) => console.warn('Chưa gửi được email xác minh:', e.message));
      }
    }

    res.json({ token: taoToken(user._id), user: thongTinUser(user) });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 24] QUÊN MẬT KHẨU: nhập tên đăng nhập hoặc email -> Firebase gửi link đặt mật khẩu mới
exports.forgotPassword = async (req, res) => {
  try {
    const nhap = (req.body.identifier || '').trim();
    if (!nhap) return res.status(400).json({ message: 'Nhập tên đăng nhập, email hoặc số điện thoại' });

    const user = await timTaiKhoan(nhap); // [PHIÊN 27]

    // Nhập email mà không có tài khoản: báo chung chung, không để lộ email nào đã đăng ký
    if (!user && nhap.includes('@')) {
      return res.json({ message: 'Nếu email này đã đăng ký CityScan, bạn sẽ nhận được link đặt lại mật khẩu trong vài phút.' });
    }
    if (!user) return res.status(400).json({ message: 'Không tìm thấy tài khoản' });
    if (!user.email || !user.firebase_uid) {
      return res.status(400).json({
        message: 'Tài khoản này chưa có email nên chưa tự đặt lại mật khẩu được. ' +
          'Liên hệ Ban quản lý để được hỗ trợ (đăng nhập được rồi thì vào Cá nhân để thêm email)'
      });
    }

    try {
      await fb.guiDatLaiMatKhau(user.email);
    } catch (e) {
      return res.status(400).json({ message: e.message });
    }
    await User.updateOne({ _id: user._id }, { password_reset_at: new Date() }); // [DF_18]
    res.json({
      message: `Đã gửi link đặt lại mật khẩu tới ${cheEmail(user.email)}. ` +
        'Mở thư, bấm link để đặt mật khẩu mới rồi đăng nhập lại. Không thấy thư thì xem mục Spam.'
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// [PHIÊN 24] GỬI LẠI EMAIL XÁC MINH (đang đăng nhập)
exports.resendVerification = async (req, res) => {
  try {
    const user = req.user;
    if (!user.email) return res.status(400).json({ message: 'Tài khoản chưa có email' });
    if (await fb.capNhatXacMinh(user)) {
      return res.json({ verified: true, message: 'Email đã được xác minh. Bạn đã gửi báo cáo được' });
    }
    try {
      await fb.guiLaiXacMinh(user.firebase_uid);
    } catch (e) {
      return res.status(400).json({ message: e.message });
    }
    res.json({ verified: false, message: `Đã gửi lại email xác minh tới ${user.email}. Không thấy thư thì xem mục Spam.` });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LẤY THÔNG TIN TÀI KHOẢN ĐANG ĐĂNG NHẬP
// App gọi khi mở lại để kiểm tra token còn hạn và lấy role mới nhất
exports.me = async (req, res) => {
  await fb.capNhatXacMinh(req.user).catch(() => {}); // [PHIÊN 24]
  // [PHIÊN 25] Sang tháng mới thì số vi phạm (chưa bị khóa) đếm lại theo tháng mới
  if (req.user.reject_strikes > 0 && !req.user.report_locked) {
    req.user.reject_strikes = await require('../services/strikeService').demLai(req.user._id).catch(() => req.user.reject_strikes);
  }
  res.json({ user: thongTinUser(req.user) });
};
