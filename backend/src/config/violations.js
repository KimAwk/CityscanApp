// [PHIÊN 21] LÝ DO TỪ CHỐI BÁO CÁO VÀ LUẬT TÍNH VI PHẠM
// Kiểm duyệt viên chọn 1 lý do có sẵn (kèm ghi chú nếu muốn). Chỉ lỗi CỐ Ý mới tính vi phạm:
//   Tính vi phạm   : ảnh giả / không phải hiện trường, spam, sai vị trí,
//                    sai loại SAU KHI AI đã cảnh báo (người gửi vẫn cố chọn loại khác loại AI thấy)
//   Không tính     : trùng sự cố đã có, sự cố đã được xử lý, thiếu thông tin,
//                    sai loại mà AI không cảnh báo (người dân nhầm, không cố ý)
// AI KHÔNG BAO GIỜ tự ghi vi phạm: chỉ Kiểm duyệt viên (có ghi lại ai từ chối) mới ghi.
// [PHIÊN 25] Vi phạm tính theo tháng: đủ SO_LAN_KHOA lần trong 1 tháng thì bị khóa QUYỀN GỬI BÁO CÁO
// (vẫn đăng nhập, xem bản đồ, nhận cảnh báo nguy hiểm). Chưa đủ thì sang tháng mới đếm lại từ 0.
// Đã khóa thì Ban quản lý mở khóa kèm lý do.

const SO_LAN_KHOA = 3;

const LY_DO_TU_CHOI = {
  fake_image: { ten: 'Ảnh không phải hiện trường / ảnh giả', tinh: true },
  spam: { ten: 'Gửi rác, spam', tinh: true },
  false_location: { ten: 'Sai vị trí sự cố', tinh: true },
  wrong_type: { ten: 'Sai loại sự cố', tinh: 'khi_ai_canh_bao' },
  duplicate: { ten: 'Trùng sự cố đã có', tinh: false },
  already_resolved: { ten: 'Sự cố đã được xử lý', tinh: false },
  insufficient_info: { ten: 'Thiếu thông tin, ảnh không rõ', tinh: false }
};

const MA_LY_DO = Object.keys(LY_DO_TU_CHOI);

// Mã ghi trong bảng vi phạm (sai loại có tính thì ghi rõ là "đã được AI cảnh báo")
const TEN_VI_PHAM = {
  fake_image: LY_DO_TU_CHOI.fake_image.ten,
  spam: LY_DO_TU_CHOI.spam.ten,
  false_location: LY_DO_TU_CHOI.false_location.ten,
  wrong_type_warned: 'Sai loại sự cố dù AI đã cảnh báo',
  legacy: 'Bị từ chối (trước khi có lý do chuẩn)'
};

// Báo cáo này bị từ chối với lý do này thì có tính vi phạm không, và ghi mã gì.
// Báo cáo AI đã tự duyệt thì không tính (người dân làm đúng theo AI, lỗi nằm ở AI)
const maViPham = (maLyDo, report) => {
  const lyDo = LY_DO_TU_CHOI[maLyDo];
  if (!lyDo || !report || report.auto_approved) return null;
  if (lyDo.tinh === true) return maLyDo;
  if (lyDo.tinh === 'khi_ai_canh_bao' && report.auto_decision === 'category_mismatch') return 'wrong_type_warned';
  return null;
};

// Câu lý do lưu vào báo cáo và gửi cho người dân: "Sai vị trí sự cố: ghi chú..."
const cauLyDo = (maLyDo, ghiChu) => {
  const ten = LY_DO_TU_CHOI[maLyDo]?.ten || 'Không hợp lệ';
  const ghi = String(ghiChu || '').trim();
  return ghi ? `${ten}: ${ghi}` : ten;
};

// Danh sách cho app (màn từ chối)
const danhSachLyDo = () => MA_LY_DO.map(code => ({
  code,
  label: LY_DO_TU_CHOI[code].ten,
  counted: LY_DO_TU_CHOI[code].tinh === true ? 'always'
    : LY_DO_TU_CHOI[code].tinh ? 'if_ai_warned' : 'never'
}));

module.exports = { SO_LAN_KHOA, LY_DO_TU_CHOI, MA_LY_DO, TEN_VI_PHAM, maViPham, cauLyDo, danhSachLyDo };
