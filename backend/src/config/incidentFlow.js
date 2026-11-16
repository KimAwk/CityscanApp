// [PHIÊN 21] LUỒNG XỬ LÝ SỰ CỐ: TIẾP NHẬN -> XỬ LÝ -> NGHIỆM THU
//
//   (báo cáo) pending_ai = AI đang phân tích ảnh
//   pending_review        Chờ duyệt       AI chưa chắc -> Kiểm duyệt viên xem
//   approved              Chờ nhận việc   đã lên bản đồ, chưa có nhân viên nhận
//   in_progress           Đang xử lý      1 nhân viên hiện trường đã nhận (chỉ 1 người, xem taskController)
//   pending_verification  Chờ nghiệm thu  nhân viên đã gửi ảnh sau khi sửa, AI kiểm lại, chờ Kiểm duyệt viên
//   resolved              Đã xử lý        nghiệm thu đạt (hoặc người dân xác nhận đã hết)
//   rejected              Bị từ chối
//   Nghiệm thu không đạt -> quay lại in_progress (kèm lý do) cho đúng nhân viên đó làm lại

// Sự cố còn "mở": báo cáo mới cùng loại ở gần sẽ GỘP vào (kể cả khi đang xử lý)
const TRANG_THAI_MO = ['pending_review', 'approved', 'in_progress', 'pending_verification'];
// Sự cố đang hiện trên bản đồ cho người dân (đã duyệt, chưa xử lý xong)
const TRANG_THAI_BAN_DO = ['approved', 'in_progress', 'pending_verification'];
// Đã có nhân viên nhận
const DANG_XU_LY = ['in_progress', 'pending_verification'];

const TEN_TRANG_THAI = {
  pending_review: 'Chờ duyệt',
  approved: 'Chờ nhận việc',
  in_progress: 'Đang xử lý',
  pending_verification: 'Chờ nghiệm thu',
  resolved: 'Đã xử lý',
  rejected: 'Bị từ chối',
  expired: 'Hết hạn'
};

// Hạn xử lý theo mức độ (giờ), tính từ lúc sự cố được duyệt lần đầu
//   Nguy hiểm 24 giờ · Cao 3 ngày · Trung bình 5 ngày · Thấp 7 ngày
const HAN_XU_LY_GIO = { danger: 24, high: 72, medium: 120, low: 168 };

// Bán kính cho phép giữa chỗ chụp ảnh nghiệm thu và vị trí sự cố (mét)
const BAN_KINH_NGHIEM_THU = 50;
// Mỗi nhân viên giữ tối đa bao nhiêu việc đang làm cùng lúc
const SO_VIEC_TOI_DA = 5;

const MOT_GIO = 60 * 60 * 1000;
const ms = (d) => (d ? new Date(d).getTime() : null);

// Lúc sự cố được duyệt lần đầu (sự cố cũ chưa có approved_at: lấy lúc AI duyệt / lúc kiểm duyệt)
const lucDuyet = (suCo) => ms(suCo.approved_at) ?? ms(suCo.auto_approved_at) ?? ms(suCo.reviewed_at);

// Hạn xử lý (ms) của 1 sự cố đã duyệt. null = chưa duyệt / chưa có mức độ
const hanXuLy = (suCo) => {
  const goc = lucDuyet(suCo);
  const gio = HAN_XU_LY_GIO[suCo.severity || suCo.ai_severity];
  if (!goc || !gio) return null;
  return goc + gio * MOT_GIO;
};

// Còn đang chờ xử lý mà đã quá hạn chưa (chờ nghiệm thu thì việc ngoài hiện trường đã xong: không tính)
const daQuaHan = (suCo, now = Date.now()) => {
  if (!['approved', 'in_progress'].includes(suCo.status)) return false;
  const han = hanXuLy(suCo);
  return han !== null && now > han;
};

module.exports = {
  TRANG_THAI_MO, TRANG_THAI_BAN_DO, DANG_XU_LY, TEN_TRANG_THAI,
  HAN_XU_LY_GIO, BAN_KINH_NGHIEM_THU, SO_VIEC_TOI_DA,
  lucDuyet, hanXuLy, daQuaHan
};
