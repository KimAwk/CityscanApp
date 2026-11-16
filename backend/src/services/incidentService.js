const Incident = require('../models/Incident');
const Report = require('../models/Report');
const layBanKinh = require('../config/mergeRadius');
const { mucCaoHon } = require('./severityService');
const { baoDaDuyet, canhBaoSuCoGanDay } = require('./notificationService'); // [PHIÊN 14B]

const MUC = ['low', 'medium', 'high', 'danger'];

// Sự cố còn "mở" thì mới gộp vào. Đã từ chối / đã xử lý / hết hạn thì báo mới sẽ tạo sự cố mới
// [PHIÊN 21] Đang xử lý / chờ nghiệm thu cũng là "mở": báo trùng trong lúc nhân viên đang sửa
// gộp vào đúng pin đó (không tạo pin mới, không giao việc 2 lần)
const { TRANG_THAI_MO, DANG_XU_LY } = require('../config/incidentFlow');
exports.TRANG_THAI_MO = TRANG_THAI_MO;

// Tìm sự cố cùng loại, đang mở, GẦN NHẤT trong bán kính gộp
exports.timSuCoGan = async (category_code, longitude, latitude) => {
  return Incident.findOne({
    category_code,
    status: { $in: TRANG_THAI_MO },
    location: {
      $near: {
        $geometry: { type: 'Point', coordinates: [longitude, latitude] },
        $maxDistance: layBanKinh(category_code) // đơn vị: mét
      }
    }
  });
};

// Gắn 1 người báo vào sự cố có sẵn, hoặc tạo sự cố mới
// Trả về { incident, laMoi }
exports.ganHoacTaoMoi = async ({ category_code, longitude, latitude, user_id }) => {
  const suCo = await exports.timSuCoGan(category_code, longitude, latitude);

  if (!suCo) {
    const moi = await Incident.create({
      category_code,
      location: { type: 'Point', coordinates: [longitude, latitude] },
      reporter_ids: [user_id],
      report_count: 1
    });
    return { incident: moi, laMoi: true };
  }

  // Chỉ cập nhật nếu user CHƯA có trong danh sách
  // Điều kiện $ne nằm ngay trong câu lệnh, nên 2 request cùng lúc của 1 người cũng không cộng 2 lần
  const daCapNhat = await Incident.findOneAndUpdate(
    { _id: suCo._id, reporter_ids: { $ne: user_id } },
    {
      $push: { reporter_ids: user_id },
      $inc: { report_count: 1 },
      $set: { last_reported_at: new Date() }
    },
    { returnDocument: 'after' }
  );

  if (!daCapNhat) {
    const loi = new Error('Bạn đã báo sự cố này rồi');
    loi.code = 'DA_BAO';
    loi.incident_id = suCo._id;
    throw loi;
  }

  return { incident: daCapNhat, laMoi: false };
};

// Gỡ 1 người khỏi sự cố (khi report của họ bị admin từ chối)
// Không còn ai báo thì sự cố coi như bị từ chối, không hiện lên bản đồ
// [PHIÊN 14B] Chuyển từ models/Incident.js sang đây: ở file model hàm này không được export
// (bị module.exports ghi đè) nên nút "Loại báo cáo" của admin bị lỗi
exports.goNguoiBao = async (incident_id, user_id) => {
  const suCo = await Incident.findOneAndUpdate(
    { _id: incident_id, reporter_ids: user_id },
    { $pull: { reporter_ids: user_id }, $inc: { report_count: -1 } },
    { returnDocument: 'after' }
  );

  if (suCo && suCo.report_count <= 0) {
    // [PHIÊN 21] Đang có nhân viên giữ việc mà mọi báo cáo đều bị loại -> báo nhân viên dừng việc
    const nhanVien = DANG_XU_LY.includes(suCo.status) ? suCo.assignee : null;
    suCo.status = 'rejected';
    await suCo.save();
    if (nhanVien) {
      await require('./notificationService')
        .baoThuHoiViec(nhanVien, suCo, 'mọi báo cáo của sự cố này đều không hợp lệ, không cần xử lý nữa');
    }
  }
  return suCo;
};

// [PHIÊN 14B] AI TỰ DUYỆT: báo cáo đã được AI xác nhận khớp loại -> đưa sự cố lên bản đồ ngay
// - Sự cố đang chờ duyệt: duyệt luôn, mức = mức KNN (cao nhất trong các báo cáo), người duyệt = AI
// - Sự cố đã do AI duyệt trước đó: nếu báo cáo mới cho mức cao hơn thì nâng mức
// - Sự cố quản trị viên đã duyệt: giữ nguyên mức quản trị viên chốt
// [PHIÊN 21] Sự cố đang được nhân viên xử lý: giữ nguyên trạng thái, chỉ báo người gửi là đang xử lý
// Sau đó báo cho người gửi và cảnh báo người ở gần nếu vừa thành mức nguy hiểm
exports.tuDuyetSuCo = async (incident_id, user_id) => {
  const suCo = await Incident.findById(incident_id);
  if (!suCo || !TRANG_THAI_MO.includes(suCo.status)) return null;

  const mucCu = suCo.severity;
  if (suCo.status === 'pending_review') {
    suCo.status = 'approved';
    suCo.severity = suCo.ai_severity || 'medium';
    suCo.auto_approved = true;
    suCo.auto_approved_at = new Date();
    suCo.reviewed_by = null;
    suCo.reviewed_at = suCo.auto_approved_at;
    if (!suCo.approved_at) {
      suCo.approved_at = suCo.auto_approved_at; // [PHIÊN 21] mốc tính hạn xử lý
      suCo.history.push({ action: 'approved', by: null, at: suCo.approved_at, note: 'AI tự duyệt' });
    }
    await suCo.save();
  } else if (suCo.auto_approved && MUC.indexOf(suCo.ai_severity) > MUC.indexOf(suCo.severity)) {
    suCo.severity = suCo.ai_severity;
    await suCo.save();
  }

  await baoDaDuyet([user_id], suCo, { boiAI: true, dangXuLy: DANG_XU_LY.includes(suCo.status) });
  await canhBaoSuCoGanDay(suCo, mucCu);
  return suCo;
};

// [PHIÊN 4] Tính lại mức AI gợi ý của sự cố = mức CAO NHẤT trong các report còn hiệu lực
// Gọi sau khi AI chấm xong 1 report, hoặc khi admin từ chối 1 report
exports.tinhLaiMucAI = async (incident_id) => {
  const reports = await Report.find({
    incident_id,
    status: { $ne: 'rejected' },
    ai_severity: { $ne: null }
  }).select('ai_severity').lean();

  const muc = reports.reduce((cao, r) => mucCaoHon(cao, r.ai_severity), null);
  await Incident.updateOne({ _id: incident_id }, { ai_severity: muc });
  return muc;
};