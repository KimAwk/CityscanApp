// GỢI Ý MỨC ĐỘ NGUY HIỂM cho 1 report
// Mức gốc lấy từ câu trả lời của người gửi, kết quả AI có thể nâng thêm 1 mức

// Thứ tự 4 mức từ nhẹ đến nặng
const MUC = ['low', 'medium', 'high', 'danger'];

// Câu trả lời (mã) -> mức gốc. Mã phải khớp với câu hỏi trong app (report_screen.dart)
const MUC_GOC = {
  pothole: { le: 'low', giua_lan: 'medium' },
  flood: { mat_ca: 'low', nua_banh: 'high', yen_xe: 'danger' },
  landslide: { khong_chan: 'medium', mot_phan: 'high', chan_het: 'danger' },
  fallen_tree: { khong_chan: 'low', chan_duong: 'high', vuong_dien: 'danger' }
};

// Không có câu trả lời (loại "Khác", hoặc report cũ) thì dùng mức này
const MUC_MAC_DINH = 'medium';

// Ngưỡng để AI nâng 1 mức. Số chọn theo kinh nghiệm, sẽ hiệu chỉnh qua thực nghiệm
const NGUONG_AI = {
  pothole: { count: 3, area_ratio: 0.15, mucToiDa: 'high' }, // ổ gà tối đa mức Cao
  flood: { area_ratio: 0.5 },
  landslide: { area_ratio: 0.3 },
  fallen_tree: { area_ratio: 0.3 }
};

// Loại này có câu hỏi không
exports.coCauHoi = (category_code) => Boolean(MUC_GOC[category_code]);

// Câu trả lời có đúng mã cho loại này không
exports.cauTraLoiHopLe = (category_code, answer) =>
  Boolean(MUC_GOC[category_code] && MUC_GOC[category_code][answer]);

// Trả về mức nặng hơn trong 2 mức (null coi như nhẹ nhất)
exports.mucCaoHon = (a, b) => (MUC.indexOf(a) >= MUC.indexOf(b) ? a : b);

// Gợi ý mức độ. aiResult có thể null (AI lỗi hoặc không có ảnh)
// Trả về { severity, reason }
exports.goiYMucDo = (category_code, answer, aiResult) => {
  const bangGoc = MUC_GOC[category_code] || {};
  let muc = bangGoc[answer] || MUC_MAC_DINH;
  const lyDo = [
    bangGoc[answer]
      ? `Người gửi chọn "${answer}" → ${muc}`
      : `Không có câu trả lời → mặc định ${muc}`
  ];

  // Chỉ xét vật thể ĐÚNG loại người gửi khai (summary do AI service tổng hợp theo loại)
  const nguong = NGUONG_AI[category_code];
  const tongHop = aiResult && aiResult.summary ? aiResult.summary[category_code] : null;

  if (nguong && tongHop) {
    const duSoLuong = nguong.count !== undefined && tongHop.count >= nguong.count;
    const duDienTich = tongHop.area_ratio >= nguong.area_ratio;

    if (duSoLuong || duDienTich) {
      const viTriMoi = Math.min(
        MUC.indexOf(muc) + 1,
        MUC.indexOf(nguong.mucToiDa || 'danger')
      );
      const mucMoi = MUC[viTriMoi];
      if (mucMoi !== muc) {
        lyDo.push(
          `AI thấy ${tongHop.count} vật thể, chiếm ${Math.round(tongHop.area_ratio * 100)}% ảnh → nâng lên ${mucMoi}`
        );
        muc = mucMoi;
      }
    }
  }

  return { severity: muc, reason: lyDo.join('; ') };
};