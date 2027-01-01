// [PHIÊN 24] TÀI KHOẢN EMAIL + ĐĂNG NHẬP GOOGLE QUA FIREBASE AUTHENTICATION
// - Database của CityScan (MongoDB) vẫn là nơi giữ tài khoản, vai trò, vi phạm...
// - Firebase Authentication chỉ lo phần "danh tính": email có thật không (gửi link xác minh),
//   gửi link đặt lại mật khẩu, kiểm tra tài khoản Google. Firebase tự gửi email, miễn phí,
//   không phải dựng máy chủ gửi mail
// - Gọi Firebase bằng REST API (khóa API công khai của app, giống khóa trong firebase_options.dart)
//   + firebase-admin (khóa dịch vụ, đã dùng cho thông báo đẩy) cho các việc cần quyền quản trị
const { khoiDong: khoiDongFirebase } = require('./pushService');

// Khóa API của Firebase project (công khai, đã nằm trong app). Đổi bằng biến FIREBASE_API_KEY
const API_KEY = process.env.FIREBASE_API_KEY || 'AIzaSyAIJFETNM2CM0Hcfso-BbAQTNb7KEQyCpI';
const GOC = 'https://identitytoolkit.googleapis.com/v1';

// Lỗi Firebase -> câu tiếng Việt cho người dùng
const LOI = {
  EMAIL_EXISTS: 'Email này đã được dùng cho tài khoản khác',
  INVALID_EMAIL: 'Email không hợp lệ',
  WEAK_PASSWORD: 'Mật khẩu phải có ít nhất 6 ký tự',
  TOO_MANY_ATTEMPTS_TRY_LATER: 'Bạn thao tác quá nhiều lần. Vui lòng thử lại sau ít phút',
  OPERATION_NOT_ALLOWED: 'Máy chủ chưa bật đăng nhập bằng email trên Firebase',
  CONFIGURATION_NOT_FOUND: 'Máy chủ chưa bật Firebase Authentication',
  INVALID_IDP_RESPONSE: 'Phiên đăng nhập Google không hợp lệ, vui lòng thử lại',
  USER_DISABLED: 'Tài khoản đã bị vô hiệu hóa'
};

class LoiFirebase extends Error {
  constructor(ma) {
    const goc = String(ma || 'UNKNOWN').split(' ')[0].split(':')[0];
    super(LOI[goc] || `Lỗi xác thực (${goc})`);
    this.ma = goc;
  }
}

// Gọi 1 hàm REST của Firebase Auth. Lỗi thì ném LoiFirebase có mã (vd EMAIL_EXISTS)
const goi = async (ham, body, { ngonNgu = false } = {}) => {
  const headers = { 'Content-Type': 'application/json' };
  if (ngonNgu) headers['X-Firebase-Locale'] = 'vi'; // email xác minh / đặt lại mật khẩu bằng tiếng Việt
  const res = await fetch(`${GOC}/${ham}?key=${API_KEY}`, {
    method: 'POST',
    headers,
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(15000)
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new LoiFirebase(data?.error?.message);
  return data;
};

// firebase-admin (dùng chung app đã khởi động cho thông báo đẩy). null nếu máy chủ chưa có khóa dịch vụ
const layAdmin = () => {
  if (!khoiDongFirebase()) return null;
  return require('firebase-admin/auth').getAuth();
};

// Gửi email xác minh cho người đang có idToken
const guiEmailXacMinh = (idToken) =>
  goi('accounts:sendOobCode', { requestType: 'VERIFY_EMAIL', idToken }, { ngonNgu: true });

// ĐĂNG KÝ BẰNG EMAIL: tạo tài khoản Firebase rồi gửi link xác minh. Trả về uid Firebase
// Email đã có trên Firebase nhưng chưa có trong CityScan (lần đăng ký trước bị lỗi giữa chừng)
// thì dùng lại nếu đúng mật khẩu
exports.taoTaiKhoanEmail = async (email, matKhau, tenHienThi) => {
  let kq;
  try {
    kq = await goi('accounts:signUp', { email, password: matKhau, displayName: tenHienThi, returnSecureToken: true });
  } catch (e) {
    if (e.ma !== 'EMAIL_EXISTS') throw e;
    try {
      kq = await goi('accounts:signInWithPassword', { email, password: matKhau, returnSecureToken: true });
    } catch {
      throw e; // email của người khác
    }
  }
  try {
    await guiEmailXacMinh(kq.idToken);
  } catch (e) {
    console.warn('Không gửi được email xác minh:', e.message); // vẫn tạo tài khoản, gửi lại sau được
  }
  return kq.localId;
};

// Kiểm tra mật khẩu với Firebase (dùng khi người dùng vừa đặt lại mật khẩu qua email)
// Trả về uid nếu đúng, null nếu sai
exports.kiemTraMatKhau = async (email, matKhau) => {
  try {
    const kq = await goi('accounts:signInWithPassword', { email, password: matKhau, returnSecureToken: true });
    return kq.localId;
  } catch {
    return null;
  }
};

// [DF_18] Mật khẩu này còn hiệu lực bên Firebase không, sau khi người dùng đã xin link đặt lại mật khẩu
//   'con'       : Firebase vẫn nhận (chưa đặt mật khẩu mới)
//   'da_doi'    : Firebase không nhận nữa (đã đặt mật khẩu mới)
//   'khong_ro'  : mất kết nối, bị giới hạn lượt thử... chưa kết luận được
const MA_SAI_MAT_KHAU = ['INVALID_LOGIN_CREDENTIALS', 'INVALID_PASSWORD'];
exports.tinhTrangMatKhau = async (user, matKhau) => {
  try {
    const kq = await goi('accounts:signInWithPassword', {
      email: user.email, password: matKhau, returnSecureToken: true
    });
    return kq.localId === user.firebase_uid ? 'con' : 'da_doi';
  } catch (e) {
    if (!MA_SAI_MAT_KHAU.includes(e.ma)) return 'khong_ro';
  }
  // Firebase báo sai: tài khoản chỉ có Google, chưa từng đặt mật khẩu bên Firebase, thì chưa phải là
  // đã đổi mật khẩu
  try {
    const u = await layAdmin().getUser(user.firebase_uid);
    return (u.providerData || []).some(p => p.providerId === 'password') ? 'da_doi' : 'con';
  } catch {
    return 'khong_ro';
  }
};

// GỬI LINK ĐẶT LẠI MẬT KHẨU (Firebase tự gửi email, trang đổi mật khẩu cũng do Firebase lo)
exports.guiDatLaiMatKhau = (email) =>
  goi('accounts:sendOobCode', { requestType: 'PASSWORD_RESET', email }, { ngonNgu: true });

// GỬI LẠI EMAIL XÁC MINH (không cần mật khẩu: tạo phiên tạm bằng quyền quản trị)
exports.guiLaiXacMinh = async (uid) => {
  const admin = layAdmin();
  if (!admin) throw new Error('Máy chủ chưa cấu hình Firebase');
  const maTam = await admin.createCustomToken(uid);
  const kq = await goi('accounts:signInWithCustomToken', { token: maTam, returnSecureToken: true });
  await guiEmailXacMinh(kq.idToken);
};

// Email đã được xác minh chưa (hỏi thẳng Firebase). Lỗi / chưa cấu hình thì trả null
exports.daXacMinh = async (uid) => {
  const admin = layAdmin();
  if (!admin || !uid) return null;
  try {
    return (await admin.getUser(uid)).emailVerified === true;
  } catch (e) {
    console.warn('Không kiểm tra được xác minh email:', e.message);
    return null;
  }
};

// [PHIÊN 27] Đổi mật khẩu bên Firebase cho khớp (đăng nhập dự phòng bằng mật khẩu Firebase không
// còn nhận mật khẩu cũ). Trả về true nếu đổi được / không cần đổi
exports.doiMatKhau = async (uid, matKhau) => {
  const admin = layAdmin();
  if (!admin || !uid) return false;
  try {
    await admin.updateUser(uid, { password: matKhau });
    return true;
  } catch (e) {
    console.warn('Không đổi được mật khẩu Firebase:', e.message);
    return false;
  }
};

// [PHIÊN 27] ĐỔI EMAIL của tài khoản Firebase đã có, rồi gửi link xác minh tới email mới
exports.doiEmail = async (uid, email) => {
  const admin = layAdmin();
  if (!admin) throw new Error('Máy chủ chưa cấu hình Firebase nên chưa đổi được email');
  try {
    await admin.updateUser(uid, { email, emailVerified: false });
  } catch (e) {
    if (e.code === 'auth/email-already-exists') throw new Error(LOI.EMAIL_EXISTS);
    if (e.code === 'auth/invalid-email') throw new Error(LOI.INVALID_EMAIL);
    throw new Error('Không đổi được email, vui lòng thử lại sau');
  }
  try {
    await exports.guiLaiXacMinh(uid);
  } catch (e) {
    console.warn('Không gửi được email xác minh:', e.message); // gửi lại sau ở màn Cá nhân
  }
};

// Xóa tài khoản Firebase (dọn khi tạo tài khoản CityScan bị lỗi giữa chừng)
exports.xoaTaiKhoan = async (uid) => {
  try {
    await layAdmin()?.deleteUser(uid);
  } catch {}
};

// ĐĂNG NHẬP GOOGLE: app gửi mã idToken của Google, Firebase kiểm tra mã là thật
// Trả về { uid, email, emailVerified, ten }
exports.xacThucGoogle = async (googleIdToken) => {
  const kq = await goi('accounts:signInWithIdp', {
    postBody: `id_token=${encodeURIComponent(googleIdToken)}&providerId=google.com`,
    requestUri: 'http://localhost',
    returnSecureToken: true,
    returnIdpCredential: true
  });
  if (kq.needConfirmation) {
    throw Object.assign(new Error('Email này đã đăng ký bằng mật khẩu. Hãy đăng nhập bằng email và mật khẩu'), { ma: 'NEED_CONFIRMATION' });
  }
  return {
    uid: kq.localId,
    email: (kq.email || '').toLowerCase(),
    emailVerified: kq.emailVerified === true,
    ten: kq.displayName || kq.fullName || ''
  };
};

// TÀI KHOẢN NÀO PHẢI XÁC MINH EMAIL MỚI ĐƯỢC GỬI BÁO CÁO
// - Tạo bằng Google: luôn phải bấm link xác minh trong Gmail (kể cả khi đã thêm số điện thoại)
// - Tạo bằng email: phải xác minh nếu chưa có số điện thoại
// - Tạo bằng số điện thoại, tài khoản cũ không có email: không phải xác minh
exports.phaiXacMinh = (user) => Boolean(
  user?.email && !user.email_verified && (user.auth_provider === 'google' || !user.phone)
);

// Đọc email trong mã Google KHÔNG kiểm tra chữ ký: chỉ dùng để tìm trước tài khoản cần hỏi lại Firebase,
// không dùng để cho đăng nhập (đăng nhập vẫn do xacThucGoogle kiểm tra mã là thật)
exports.emailTrongMaGoogle = (googleIdToken) => {
  try {
    const phan = JSON.parse(Buffer.from(String(googleIdToken).split('.')[1], 'base64url').toString());
    return String(phan.email || '').trim().toLowerCase();
  } catch {
    return '';
  }
};

// Đăng nhập Google xong Firebase tự đánh dấu email "đã xác minh". CityScan vẫn cần người dùng bấm link
// trong Gmail, nên đặt lại thành "chưa xác minh"; bấm link xong Firebase sẽ tự đổi lại thành đã xác minh
// Trả về false nếu không đặt được (máy chủ chưa có khóa dịch vụ, Firebase lỗi)
exports.batXacMinhLai = async (uid) => {
  try {
    const admin = layAdmin();
    if (!admin || !uid) return false;
    await admin.updateUser(uid, { emailVerified: false });
    return true;
  } catch (e) {
    console.warn('Không đặt lại được trạng thái xác minh email:', e.message);
    return false;
  }
};

// Cập nhật cờ email_verified của 1 tài khoản CityScan theo Firebase (chỉ hỏi khi đang chưa xác minh)
// Trả về true nếu đã xác minh
exports.capNhatXacMinh = async (user) => {
  if (!user?.email) return true; // tài khoản cũ không có email: không bắt xác minh
  if (user.email_verified) return true;
  const ok = await exports.daXacMinh(user.firebase_uid);
  if (ok) {
    user.email_verified = true;
    await require('../models/User').updateOne({ _id: user._id }, { email_verified: true });
  }
  return ok === true;
};

exports.LoiFirebase = LoiFirebase;
