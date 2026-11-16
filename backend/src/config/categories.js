// [PHIÊN 14D] DANH MỤC SỰ CỐ DÙNG CHUNG CHO TOÀN BACKEND
// 4 loại: ổ gà, sụt lún, cây đổ, nứt đường (đã bỏ "Ngập nước" và "Khác").
// Đổi danh mục thì sửa ở đây + mobile/lib/app_constants.dart (+ NHAN_MODEL ở ai-service/app.py)
//
// [PHIÊN 20] MÃ LOẠI = NHÃN TRONG FILE TRAIN (sau khi chuẩn hóa)
// Nhãn trong data.yaml:  pothole | road_crack | fallen_tree | Land-Subsidence
// Chuẩn hóa nhãn: viết thường, dấu '-' và khoảng trắng đổi thành '_'
//   -> pothole | road_crack | fallen_tree | land_subsidence  = đúng 4 mã loại bên dưới
// Nhờ vậy nhãn model trả về khớp thẳng mã loại, không cần bảng tra riêng cho từng nhãn.
// Đổi mã cũ: landslide -> land_subsidence (Sụt lở -> Sụt lún), crack -> road_crack
// (dữ liệu cũ trong database được đổi tự động khi backend khởi động: services/categoryCleanup.js)

// Mã loại -> tên hiển thị
const TEN_LOAI = {
  pothole: 'Ổ gà',
  land_subsidence: 'Sụt lún',
  fallen_tree: 'Cây đổ',
  road_crack: 'Nứt đường'
};

// Tên viết thường để ghép vào câu ("Báo cáo ổ gà của bạn...")
const TEN_LOAI_THUONG = {
  pothole: 'ổ gà',
  land_subsidence: 'sụt lún',
  fallen_tree: 'cây đổ',
  road_crack: 'nứt đường'
};

// Danh sách mã loại hợp lệ
const LOAI = Object.keys(TEN_LOAI);

// [PHIÊN 20] Mã cũ -> mã mới. Dùng để đổi dữ liệu cũ trong database, và để đọc được model cũ
// (model cũ có lớp 'landslide', 'fallen-tree'). Lớp 'flood' của model cũ không có ở đây -> bị bỏ qua
const MA_CU = {
  landslide: 'land_subsidence',
  crack: 'road_crack'
};

// Một vài cách đặt nhãn khác hay gặp khi gán nhãn trên Roboflow, cũng nhận luôn
const BIET_DANH_NHAN = {
  ...MA_CU,
  subsidence: 'land_subsidence',
  sinkhole: 'land_subsidence',
  crack_road: 'road_crack',
  road_cracks: 'road_crack',
  potholes: 'pothole',
  tree: 'fallen_tree',
  fallen_trees: 'fallen_tree'
};

// [PHIÊN 20] Nhãn model -> mã loại. Không thuộc 4 loại (vd 'flood') thì trả về null
const chuanHoaNhan = (nhan) => {
  if (nhan === null || nhan === undefined) return null;
  const ma = String(nhan).trim().toLowerCase().replace(/[\s-]+/g, '_');
  if (LOAI.includes(ma)) return ma;
  return BIET_DANH_NHAN[ma] || null;
};

// Các loại model AI (YOLO) đang nhận diện được.
// [PHIÊN 20] Không còn phải sửa tay: backend hỏi AI service danh sách lớp của model đang chạy
// (services/aiService.js -> capNhatLoaiAI) rồi ghi đè vào mảng này. Train model mới có thêm
// lớp road_crack, thay file .pt là hệ thống tự biết AI duyệt được nứt đường.
// Mặc định (chưa hỏi được AI service): coi như model biết cả 4 loại.
// LƯU Ý: luôn sửa TẠI CHỖ (splice), vì các file khác giữ chung tham chiếu tới mảng này
const LOAI_AI = [...LOAI];
const datLoaiAI = (ds) => {
  const hopLe = [...new Set(ds.map(chuanHoaNhan).filter(Boolean))];
  if (hopLe.length === 0) return false;
  LOAI_AI.splice(0, LOAI_AI.length, ...LOAI.filter(l => hopLe.includes(l)));
  return true;
};

// Mức ưu tiên mặc định của từng loại (bảng categories)
const UU_TIEN_MAC_DINH = { pothole: 3, land_subsidence: 5, fallen_tree: 4, road_crack: 2 };

const laLoaiHopLe = (code) => LOAI.includes(code);

module.exports = {
  TEN_LOAI, TEN_LOAI_THUONG, LOAI, LOAI_AI, UU_TIEN_MAC_DINH, MA_CU,
  laLoaiHopLe, chuanHoaNhan, datLoaiAI
};
