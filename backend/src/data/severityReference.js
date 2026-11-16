// [PHIÊN 14B] BỘ MẪU THAM CHIẾU BAN ĐẦU CHO KNN ĐÁNH GIÁ MỨC ĐỘ NGUY HIỂM
//
// Vì sao cần: KNN cần dữ liệu đã gán nhãn để so sánh. Lúc mới chạy chưa có sự cố nào được quản trị
// viên chốt mức (bài toán "khởi động lạnh"), nên dùng bộ mẫu do nhóm xây dựng theo tiêu chí bên dưới.
// Khi quản trị viên duyệt và chốt mức cho sự cố thật, các báo cáo đó được thêm vào tập mẫu
// (trọng số cao hơn mẫu tham chiếu) -> mô hình học dần theo quyết định thực tế.
//
// Mỗi mẫu: [câu trả lời của người gửi, số vật thể AI thấy, tỉ lệ diện tích vật thể trong ảnh, mức độ]
// Tổng 76 mẫu (ổ gà 22 · sụt lún 18 · cây đổ 15 · nứt đường 21)
// Tiêu chí gán nhãn (theo mức ảnh hưởng tới an toàn giao thông, nhất là xe máy):
//   - Câu trả lời của người gửi cho biết điều ảnh không đo được (có chắn đường không, có vướng dây
//     điện không, vết nứt có kèm lún không) -> quyết định mức nền
//   - Số vật thể và diện tích AI đo trên ảnh cho biết quy mô -> quy mô lớn thì nâng mức
//   - Ổ gà tối đa mức Cao (không gây nguy hiểm tính mạng tức thời như sụt lún chắn đường, cây vướng điện)

// Thứ tự câu trả lời từ nhẹ đến nặng (mã khớp với app: report_screen.dart)
const THANG_TRA_LOI = {
  pothole: ['le', 'giua_lan'],
  land_subsidence: ['khong_chan', 'mot_phan', 'chan_het'],
  fallen_tree: ['khong_chan', 'chan_duong', 'vuong_dien'],
  road_crack: ['nut_nho', 'nut_rong', 'nut_lun'] // [PHIÊN 14D]
};

const TEN_TRA_LOI = {
  le: 'sát lề',
  giua_lan: 'giữa làn xe chạy',
  khong_chan: 'không chắn đường',
  mot_phan: 'chắn một phần đường',
  chan_het: 'chắn hết đường',
  chan_duong: 'chắn đường',
  vuong_dien: 'vướng dây điện',
  nut_nho: 'nứt nhỏ, chân chim',
  nut_rong: 'nứt dài, rộng',
  nut_lun: 'nứt kèm lún, sụp mặt đường'
};

// Mỗi loại chia theo (câu trả lời × quy mô nhỏ / vừa / lớn), mỗi ô 3-4 mẫu dao động quanh tâm ô
// để mỗi vùng của không gian đặc trưng có đủ "hàng xóm" cùng nhãn (KNN cần mật độ mẫu đều)
const MAU_THAM_CHIEU = {
  pothole: [
    // Sát lề: nhỏ -> Thấp · vừa -> Trung bình · lớn (nhiều ổ, chiếm nhiều mặt đường) -> Cao
    ['le', 1, 0.02, 'low'], ['le', 1, 0.05, 'low'], ['le', 2, 0.06, 'low'], ['le', 1, 0.08, 'low'],
    ['le', 2, 0.15, 'medium'], ['le', 3, 0.12, 'medium'], ['le', 2, 0.22, 'medium'], ['le', 3, 0.20, 'medium'],
    ['le', 4, 0.30, 'high'], ['le', 5, 0.35, 'high'], ['le', 4, 0.38, 'high'],
    // Giữa làn xe chạy: nặng hơn 1 bậc (xe máy dễ sụp bánh), tối đa Cao
    ['giua_lan', 1, 0.02, 'medium'], ['giua_lan', 1, 0.05, 'medium'], ['giua_lan', 2, 0.06, 'medium'], ['giua_lan', 1, 0.08, 'medium'],
    ['giua_lan', 2, 0.15, 'high'], ['giua_lan', 3, 0.12, 'high'], ['giua_lan', 2, 0.22, 'high'], ['giua_lan', 3, 0.20, 'high'],
    ['giua_lan', 4, 0.30, 'high'], ['giua_lan', 5, 0.35, 'high'], ['giua_lan', 4, 0.38, 'high']
  ],
  land_subsidence: [
    // Không chắn đường: nhỏ -> Thấp · vừa -> Trung bình · lớn (có thể lan ra đường) -> Cao
    ['khong_chan', 1, 0.05, 'low'], ['khong_chan', 1, 0.08, 'low'], ['khong_chan', 1, 0.12, 'low'],
    ['khong_chan', 1, 0.20, 'medium'], ['khong_chan', 1, 0.30, 'medium'], ['khong_chan', 2, 0.25, 'medium'],
    ['khong_chan', 2, 0.45, 'high'], ['khong_chan', 1, 0.50, 'high'], ['khong_chan', 2, 0.55, 'high'],
    // Chắn một phần: nhỏ -> Cao · lớn -> Nguy hiểm
    ['mot_phan', 1, 0.08, 'high'], ['mot_phan', 1, 0.15, 'high'], ['mot_phan', 1, 0.25, 'high'],
    ['mot_phan', 1, 0.40, 'danger'], ['mot_phan', 2, 0.45, 'danger'], ['mot_phan', 2, 0.55, 'danger'],
    // Chắn hết đường: luôn Nguy hiểm
    ['chan_het', 1, 0.10, 'danger'], ['chan_het', 1, 0.30, 'danger'], ['chan_het', 2, 0.50, 'danger']
  ],
  fallen_tree: [
    // Không chắn đường: cây nhỏ -> Thấp · cây lớn (nguy cơ đổ tiếp) -> Trung bình
    ['khong_chan', 1, 0.05, 'low'], ['khong_chan', 1, 0.12, 'low'], ['khong_chan', 1, 0.20, 'low'],
    ['khong_chan', 1, 0.35, 'medium'], ['khong_chan', 2, 0.40, 'medium'], ['khong_chan', 2, 0.50, 'medium'],
    // Chắn đường: cây nhỏ -> Cao · cây lớn -> Nguy hiểm
    ['chan_duong', 1, 0.10, 'high'], ['chan_duong', 1, 0.20, 'high'], ['chan_duong', 1, 0.28, 'high'],
    ['chan_duong', 1, 0.40, 'danger'], ['chan_duong', 2, 0.45, 'danger'], ['chan_duong', 2, 0.55, 'danger'],
    // Vướng dây điện: luôn Nguy hiểm (nguy cơ điện giật, cháy)
    ['vuong_dien', 1, 0.05, 'danger'], ['vuong_dien', 1, 0.25, 'danger'], ['vuong_dien', 1, 0.50, 'danger']
  ],
  // [PHIÊN 14D] Nứt đường. 3 mẫu đầu (số vật thể, diện tích = 0) dùng khi model chưa học lớp nứt:
  // mức chỉ dựa vào câu trả lời. [PHIÊN 20] Train với nhãn road_crack thì các mẫu có số đo được dùng
  road_crack: [
    ['nut_nho', 0, 0, 'low'], ['nut_rong', 0, 0, 'medium'], ['nut_lun', 0, 0, 'high'],
    // Nứt nhỏ, chân chim: ngắn -> Thấp · lan rộng -> Trung bình
    ['nut_nho', 1, 0.03, 'low'], ['nut_nho', 1, 0.06, 'low'], ['nut_nho', 2, 0.08, 'low'],
    ['nut_nho', 3, 0.20, 'medium'], ['nut_nho', 2, 0.30, 'medium'], ['nut_nho', 4, 0.35, 'medium'],
    // Nứt dài, rộng: bánh xe máy dễ lọt -> Trung bình · nhiều đường nứt -> Cao
    ['nut_rong', 1, 0.05, 'medium'], ['nut_rong', 1, 0.10, 'medium'], ['nut_rong', 2, 0.12, 'medium'],
    ['nut_rong', 2, 0.25, 'high'], ['nut_rong', 3, 0.30, 'high'], ['nut_rong', 4, 0.38, 'high'],
    // Nứt kèm lún, sụp: nền đường đã yếu -> Cao · diện rộng -> Nguy hiểm (sắp sụt)
    ['nut_lun', 1, 0.05, 'high'], ['nut_lun', 1, 0.10, 'high'], ['nut_lun', 2, 0.15, 'high'],
    ['nut_lun', 2, 0.25, 'danger'], ['nut_lun', 3, 0.30, 'danger'], ['nut_lun', 2, 0.38, 'danger']
  ]
};

// Diện tích tối đa dùng để chuẩn hóa theo loại (sụt lún, cây đổ thường lớn trong khung hình, ổ gà thì nhỏ)
const DIEN_TICH_TOI_DA = { pothole: 0.4, land_subsidence: 0.6, fallen_tree: 0.6, road_crack: 0.4 };

module.exports = { THANG_TRA_LOI, TEN_TRA_LOI, MAU_THAM_CHIEU, DIEN_TICH_TOI_DA };
