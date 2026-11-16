// ĐÁNH GIÁ MỨC ĐỘ NGUY HIỂM cho 1 report
// [PHIÊN 14B] Dùng thuật toán K-láng giềng gần nhất (KNN) thay cho luật cố định:
//   1. Mỗi báo cáo được mô tả bằng 3 đặc trưng (đã chuẩn hóa về 0..1):
//        x1 = mức câu trả lời của người gửi (vd sụt lún: không chắn 0 · chắn một phần 0,5 · chắn hết 1)
//        x2 = số vật thể AI phát hiện (tối đa 5)   -> min(số, 5) / 5
//        x3 = tỉ lệ diện tích vật thể trong ảnh    -> min(tỉ lệ, Amax) / Amax
//             (Amax theo loại: ổ gà 40% · sụt lún 60% · cây đổ 60% · nứt đường 40%)
//   2. Khoảng cách Euclid có trọng số: d = √(2·Δx1² + Δx2² + Δx3²)
//      (câu trả lời nặng gấp đôi vì chứa thông tin ảnh không đo được: chắn đường, dây điện, lún)
//   3. Lấy k mẫu gần nhất CÙNG LOẠI sự cố, mỗi mẫu bỏ phiếu cho mức của nó với sức nặng
//      = trọng số mẫu / (d + 0,05): mẫu càng gần càng có tiếng nói lớn
//   4. Mức nhiều phiếu nhất là kết quả; độ tin cậy = phiếu của mức đó / tổng phiếu.
//      Hòa phiếu thì chọn mức NẶNG hơn (thà cảnh báo thừa còn hơn bỏ sót)
//   5. k được CHỌN TỰ ĐỘNG trong {3, 5, 7} bằng kiểm định chéo bỏ-một (LOOCV): k nào dự đoán
//      đúng nhiều nhất trên tập mẫu hiện có thì dùng (hòa thì lấy k lớn hơn, ổn định hơn)
// Tập mẫu = bộ mẫu tham chiếu (data/severityReference.js, trọng số 1)
//         + báo cáo thật đã được quản trị viên chốt mức (trọng số 2) -> mô hình học dần

const Report = require('../models/Report');
const Incident = require('../models/Incident');
const { THANG_TRA_LOI, TEN_TRA_LOI, MAU_THAM_CHIEU, DIEN_TICH_TOI_DA } = require('../data/severityReference');

// Thứ tự 4 mức từ nhẹ đến nặng
const MUC = ['low', 'medium', 'high', 'danger'];
const TEN_MUC = { low: 'Thấp', medium: 'Trung bình', high: 'Cao', danger: 'Nguy hiểm' };
const TEN_LOAI = { pothole: 'ổ gà', land_subsidence: 'vùng sụt lún', fallen_tree: 'cây đổ', road_crack: 'vết nứt' };
const { LOAI_AI } = require('../config/categories'); // [PHIÊN 14D] loại AI chưa học thì chỉ dựa câu trả lời

const K_UNG_VIEN = [3, 5, 7];
const K_MAC_DINH = 5;
const TRONG_SO_DAC_TRUNG = [2, 1, 1];
const TRONG_SO_MAU = { reference: 1, admin: 2 };
const SO_VAT_THE_TOI_DA = 5;
const EPSILON = 0.05;
const MUC_MAC_DINH = 'medium'; // loại chưa có tập mẫu
const THOI_GIAN_LUU_DEM = 5 * 60 * 1000; // tập mẫu đọc lại từ database tối đa 5 phút 1 lần

// Loại này có câu hỏi không
exports.coCauHoi = (category_code) => Boolean(THANG_TRA_LOI[category_code]);

// Câu trả lời có đúng mã cho loại này không
exports.cauTraLoiHopLe = (category_code, answer) =>
  Boolean(THANG_TRA_LOI[category_code] && THANG_TRA_LOI[category_code].includes(answer));

// Trả về mức nặng hơn trong 2 mức (null coi như nhẹ nhất)
exports.mucCaoHon = (a, b) => (MUC.indexOf(a) >= MUC.indexOf(b) ? a : b);

// ===================== ĐẶC TRƯNG =====================

// Đặc trưng thô của 1 báo cáo (lưu vào report.ai_features để sau này làm mẫu học)
const tinhDacTrung = (category_code, answer, aiResult) => {
  const thang = THANG_TRA_LOI[category_code];
  const viTri = thang ? thang.indexOf(answer) : -1;
  const tongHop = aiResult && aiResult.summary ? aiResult.summary[category_code] : null;
  return {
    answer,
    // Không trả lời thì lấy giữa thang (không thiên về nhẹ hay nặng)
    answer_level: viTri >= 0 ? viTri / (thang.length - 1) : 0.5,
    count: tongHop ? tongHop.count : 0,
    area_ratio: tongHop ? tongHop.area_ratio : 0,
    confidence: tongHop && tongHop.max_confidence !== undefined ? tongHop.max_confidence : null,
    ai_ok: Boolean(aiResult)
  };
};
exports.tinhDacTrung = tinhDacTrung;

// Đặc trưng -> vectơ đã chuẩn hóa 0..1
const vecto = (category_code, f) => {
  const amax = DIEN_TICH_TOI_DA[category_code] || 0.5;
  return [
    f.answer_level,
    Math.min(f.count || 0, SO_VAT_THE_TOI_DA) / SO_VAT_THE_TOI_DA,
    Math.min(f.area_ratio || 0, amax) / amax
  ];
};

const khoangCach = (a, b) =>
  Math.sqrt(a.reduce((tong, v, i) => tong + TRONG_SO_DAC_TRUNG[i] * (v - b[i]) ** 2, 0));

// ===================== TẬP MẪU =====================

const mauThamChieu = () => {
  const theoLoai = {};
  Object.entries(MAU_THAM_CHIEU).forEach(([loai, ds]) => {
    const thang = THANG_TRA_LOI[loai];
    theoLoai[loai] = ds.map(([answer, count, area, label]) => ({
      x: vecto(loai, { answer_level: thang.indexOf(answer) / (thang.length - 1), count, area_ratio: area }),
      label,
      source: 'reference',
      w: TRONG_SO_MAU.reference
    }));
  });
  return theoLoai;
};

let boNhoDem = { luc: 0, theoLoai: null, k: K_MAC_DINH, bangK: [] };

// Tập mẫu theo loại = mẫu tham chiếu + báo cáo đã được QUẢN TRỊ VIÊN chốt mức
// (bỏ sự cố AI tự duyệt, vì mức đó do chính mô hình đưa ra, học lại sẽ tự khẳng định sai lầm)
const layTapMau = async () => {
  if (boNhoDem.theoLoai && Date.now() - boNhoDem.luc < THOI_GIAN_LUU_DEM) return boNhoDem;

  const theoLoai = mauThamChieu();
  const reports = await Report.find({
    status: 'confirmed',
    'ai_features.answer_level': { $ne: null }
  }).select('incident_id category_code ai_features').lean();
  const suCo = await Incident.find({
    _id: { $in: reports.map(r => r.incident_id) },
    severity: { $ne: null },
    auto_approved: { $ne: true }
  }).select('category_code severity').lean();
  const suCoTheoId = new Map(suCo.map(i => [String(i._id), i]));

  reports.forEach(r => {
    const sc = suCoTheoId.get(String(r.incident_id));
    // Quản trị viên đổi loại khi duyệt thì đặc trưng (đo theo loại cũ) không còn đúng -> bỏ
    if (!sc || sc.category_code !== r.category_code || !theoLoai[sc.category_code]) return;
    theoLoai[sc.category_code].push({
      x: vecto(sc.category_code, r.ai_features),
      label: sc.severity,
      source: 'admin',
      w: TRONG_SO_MAU.admin
    });
  });

  // Chọn k bằng LOOCV trên toàn bộ tập mẫu (mọi loại)
  const bangK = K_UNG_VIEN.map(k => ({ k, ...kiemDinh(theoLoai, k) }));
  const tot = bangK.reduce((a, b) => (b.accuracy >= a.accuracy ? b : a));

  boNhoDem = { luc: Date.now(), theoLoai, k: tot.k, bangK };
  return boNhoDem;
};

// Quản trị viên vừa chốt mức -> đọc lại tập mẫu ở lần dự đoán sau
exports.lamMoiTapMau = () => { boNhoDem = { luc: 0, theoLoai: null, k: K_MAC_DINH, bangK: [] }; };

// ===================== THUẬT TOÁN KNN =====================

const duDoan = (x, tapMau, k) => {
  const ganNhat = tapMau
    .map(m => ({ ...m, d: khoangCach(x, m.x) }))
    .sort((a, b) => a.d - b.d)
    .slice(0, k);
  const phieu = {};
  let tong = 0;
  ganNhat.forEach(m => {
    const w = m.w / (m.d + EPSILON);
    phieu[m.label] = (phieu[m.label] || 0) + w;
    tong += w;
  });
  const nhan = Object.keys(phieu)
    .sort((a, b) => phieu[b] - phieu[a] || MUC.indexOf(b) - MUC.indexOf(a))[0];
  return { severity: nhan, confidence: tong ? phieu[nhan] / tong : null, neighbors: ganNhat };
};

// Kiểm định chéo bỏ-một (LOOCV) 1 loại: lần lượt bỏ 1 mẫu ra, dùng các mẫu còn lại dự đoán nó.
// chiAdmin = true: chỉ chấm trên mẫu quản trị viên chốt (dữ liệu thật), mẫu tham chiếu vẫn làm hàng xóm
const kiemDinhLoai = (tapMau, k, chiAdmin = false) => {
  let xet = 0;
  let dung = 0;
  let lech1 = 0;
  tapMau.forEach((m, i) => {
    if (chiAdmin && m.source !== 'admin') return;
    const conLai = tapMau.filter((_, j) => j !== i);
    if (conLai.length === 0) return;
    const kq = duDoan(m.x, conLai, k);
    xet++;
    if (kq.severity === m.label) dung++;
    if (Math.abs(MUC.indexOf(kq.severity) - MUC.indexOf(m.label)) <= 1) lech1++;
  });
  return { xet, dung, lech1 };
};

// LOOCV gộp mọi loại với 1 giá trị k
const kiemDinh = (theoLoai, k) => {
  let xet = 0;
  let dung = 0;
  let lech1 = 0;
  Object.values(theoLoai).forEach(tapMau => {
    const kq = kiemDinhLoai(tapMau, k);
    xet += kq.xet;
    dung += kq.dung;
    lech1 += kq.lech1;
  });
  return { samples: xet, accuracy: xet ? dung / xet : 0, within_one: xet ? lech1 / xet : 0 };
};

const moTaDacTrung = (category_code, f) => {
  const phan = [];
  if (f.answer) phan.push(`người gửi chọn "${TEN_TRA_LOI[f.answer] || f.answer}"`);
  if (!LOAI_AI.includes(category_code)) {
    // [PHIÊN 14D] Loại AI chưa học (nứt đường): mức chỉ dựa vào câu trả lời của người gửi
    phan.push('AI chưa nhận diện loại này, đánh giá theo câu trả lời');
  } else if (f.ai_ok) {
    phan.push(f.count
      ? `AI thấy ${f.count} ${TEN_LOAI[category_code] || 'vật thể'}, chiếm ${Math.round(f.area_ratio * 100)}% ảnh`
      : `AI không thấy ${TEN_LOAI[category_code] || 'vật thể'} trong ảnh`);
  } else {
    phan.push('AI không đo được ảnh, chỉ dựa vào câu trả lời');
  }
  return phan.join(', ');
};

// ĐÁNH GIÁ MỨC ĐỘ 1 báo cáo. aiResult có thể null (AI lỗi hoặc không có ảnh)
// Trả về { severity, confidence, features, reason }
exports.danhGiaMucDo = async (category_code, answer, aiResult) => {
  const f = tinhDacTrung(category_code, answer, aiResult);
  const { theoLoai, k } = await layTapMau();
  const tapMau = theoLoai[category_code];
  if (!tapMau || tapMau.length === 0) {
    return {
      severity: MUC_MAC_DINH,
      confidence: null,
      features: f,
      reason: `Loại này chưa có tập mẫu: mặc định ${TEN_MUC[MUC_MAC_DINH]}, chờ kiểm duyệt viên đánh giá`
    };
  }

  const kq = duDoan(vecto(category_code, f), tapMau, k);
  const cungMuc = kq.neighbors.filter(n => n.label === kq.severity);
  const tuAdmin = kq.neighbors.filter(n => n.source === 'admin').length;
  const reason =
    `KNN (k=${k}, ${tapMau.length} mẫu): ${cungMuc.length}/${kq.neighbors.length} ca gần nhất ở mức ` +
    `${TEN_MUC[kq.severity]}, độ tin cậy ${Math.round(kq.confidence * 100)}%` +
    `${tuAdmin ? `, ${tuAdmin} ca do kiểm duyệt viên chốt` : ''}. Căn cứ: ${moTaDacTrung(category_code, f)}`;

  return { severity: kq.severity, confidence: kq.confidence, features: f, reason };
};

// ===================== ĐÁNH GIÁ MÔ HÌNH (cho Dashboard) =====================
// Độ chính xác LOOCV từng loại với k đang dùng. Loại có từ 5 mẫu quản trị viên chốt trở lên thì
// chấm trên mẫu thật đó (khách quan hơn); chưa đủ thì chấm trên cả tập (gồm mẫu tham chiếu)
exports.thongTinMoHinh = async () => {
  const { theoLoai, k, bangK } = await layTapMau();
  const cacLoai = Object.entries(theoLoai).map(([code, tapMau]) => {
    const mauThat = tapMau.filter(m => m.source === 'admin');
    const doTren = mauThat.length >= 5 ? 'admin' : 'all';
    const kq = kiemDinhLoai(tapMau, k, doTren === 'admin');
    return {
      code,
      reference_samples: tapMau.length - mauThat.length,
      admin_samples: mauThat.length,
      evaluated_on: doTren,
      loocv_samples: kq.xet,
      loocv_accuracy: kq.xet ? kq.dung / kq.xet : null,
      loocv_within_one: kq.xet ? kq.lech1 / kq.xet : null
    };
  });
  const tong = (key) => cacLoai.reduce((s, c) => s + c[key], 0);
  const tongXet = tong('loocv_samples');
  const tongDung = cacLoai.reduce((s, c) => s + (c.loocv_accuracy || 0) * c.loocv_samples, 0);
  const tongLech1 = cacLoai.reduce((s, c) => s + (c.loocv_within_one || 0) * c.loocv_samples, 0);
  return {
    k,
    k_candidates: bangK.map(b => ({ k: b.k, accuracy: b.accuracy, within_one: b.within_one })),
    feature_weights: { answer: TRONG_SO_DAC_TRUNG[0], count: TRONG_SO_DAC_TRUNG[1], area: TRONG_SO_DAC_TRUNG[2] },
    sample_weights: TRONG_SO_MAU,
    categories: cacLoai,
    reference_samples: tong('reference_samples'),
    admin_samples: tong('admin_samples'),
    loocv_samples: tongXet,
    loocv_accuracy: tongXet ? tongDung / tongXet : null,
    loocv_within_one: tongXet ? tongLech1 / tongXet : null
  };
};