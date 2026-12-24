// [PHIÊN 27] Số điện thoại Việt Nam: chuẩn hóa về dạng 0xxxxxxxxx (10 số)
// Nhận cả "+84 912 345 678", "84912345678", "0912.345.678". Sai định dạng trả về null
exports.chuanHoaSdt = (nhap) => {
  let s = String(nhap || '').replace(/[\s.\-()]/g, '');
  if (s.startsWith('+84')) s = '0' + s.slice(3);
  else if (/^84\d{9}$/.test(s)) s = '0' + s.slice(2);
  return /^0[1-9]\d{8}$/.test(s) ? s : null;
};

// Ô nhập "trông giống số điện thoại" (chỉ có số, dấu +, khoảng trắng, chấm, gạch)
exports.giongSdt = (nhap) => /^[+\d][\d\s.\-()]{8,}$/.test(String(nhap || '').trim());
