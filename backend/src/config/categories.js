// [PHIÊN 14D] DANH MỤC SỰ CỐ DÙNG CHUNG CHO TOÀN BACKEND
// Chỉ còn 4 loại: ổ gà, sụt lở, cây đổ, nứt đường (đã bỏ "Ngập nước" và "Khác").
// Đổi danh mục thì sửa ở đây + mobile/lib/app_constants.dart, rồi chạy: npm run migrate:categories

// Mã loại -> tên hiển thị
const TEN_LOAI = {
  pothole: 'Ổ gà',
  landslide: 'Sụt lở',
  fallen_tree: 'Cây đổ',
  crack: 'Nứt đường'
};

// Tên viết thường để ghép vào câu ("Báo cáo ổ gà của bạn...")
const TEN_LOAI_THUONG = {
  pothole: 'ổ gà',
  landslide: 'sụt lở',
  fallen_tree: 'cây đổ',
  crack: 'nứt đường'
};

// Danh sách mã loại hợp lệ
const LOAI = Object.keys(TEN_LOAI);

// Các loại model AI (YOLO) đang nhận diện được.
// Model hiện tại chưa được huấn luyện lớp "nứt đường": báo cáo nứt đường luôn chuyển quản trị viên duyệt.
// Khi train thêm lớp 'crack' cho model thì thêm 'crack' vào đây (và kAiCategories ở app) là AI tự duyệt được.
// Model cũ còn lớp 'flood' nhưng kết quả lớp đó bị bỏ qua (aiService lọc theo danh sách này)
const LOAI_AI = ['pothole', 'landslide', 'fallen_tree'];

// Mức ưu tiên mặc định của từng loại (bảng categories)
const UU_TIEN_MAC_DINH = { pothole: 3, landslide: 5, fallen_tree: 4, crack: 2 };

const laLoaiHopLe = (code) => LOAI.includes(code);

module.exports = { TEN_LOAI, TEN_LOAI_THUONG, LOAI, LOAI_AI, UU_TIEN_MAC_DINH, laLoaiHopLe };
