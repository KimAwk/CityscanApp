require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const User = require('./models/User');
const Report = require('./models/Report');
const Incident = require('./models/Incident');
const Notification = require('./models/Notification');

// DỌN DỮ LIỆU: node src/cleanTestData.js <demo|all> [--xac-nhan]
//   demo : xóa các tài khoản demo_* và p8_* cùng báo cáo, thông báo của họ
//   all  : xóa TOÀN BỘ báo cáo, sự cố, thông báo và ảnh đã upload (GIỮ tài khoản)
// Không có --xac-nhan thì chỉ ĐẾM, không xóa gì (để xem trước cho chắc)

const THU_MUC_UPLOADS = path.join(__dirname, '..', 'uploads');
const TAI_KHOAN_THU = /^(demo_|p8_)/;

const xoaAnh = (reports) => {
  let so = 0;
  for (const r of reports) {
    for (const anh of r.images || []) {
      const file = path.join(__dirname, '..', anh);
      if (fs.existsSync(file)) { fs.unlinkSync(file); so++; }
    }
  }
  return so;
};

const donDemo = async (xacNhan) => {
  const users = await User.find({ username: TAI_KHOAN_THU }).select('_id username').lean();
  const ids = users.map(u => u._id);
  const reports = await Report.find({ user_id: { $in: ids } }).lean();
  const suCoIds = [...new Set(reports.map(r => String(r.incident_id)).filter(x => x !== 'null'))];
  const soThongBao = await Notification.countDocuments({ user_id: { $in: ids } });

  console.log(`Tài khoản thử: ${users.length} | Báo cáo của họ: ${reports.length} | Sự cố liên quan: ${suCoIds.length} | Thông báo: ${soThongBao}`);
  if (!xacNhan) return;

  const soAnh = xoaAnh(reports);
  await Report.deleteMany({ user_id: { $in: ids } });

  // Sự cố còn báo cáo của người thật thì giữ lại và bỏ người thử ra; không còn ai thì xóa
  let soXoa = 0;
  let soGiu = 0;
  for (const id of suCoIds) {
    const conLai = await Report.find({ incident_id: id }).select('user_id').lean();
    if (conLai.length === 0) {
      await Incident.deleteOne({ _id: id });
      await Notification.deleteMany({ incident_id: id });
      soXoa++;
    } else {
      const nguoiBao = [...new Set(conLai.map(r => String(r.user_id)))];
      await Incident.updateOne({ _id: id }, { reporter_ids: nguoiBao, report_count: nguoiBao.length });
      soGiu++;
    }
  }
  await Notification.deleteMany({ user_id: { $in: ids } });
  await User.deleteMany({ _id: { $in: ids } });
  console.log(`🧹 Đã xóa: ${users.length} tài khoản, ${reports.length} báo cáo, ${soAnh} ảnh, ${soXoa} sự cố (giữ ${soGiu} sự cố có người thật báo)`);
};

const donTatCa = async (xacNhan) => {
  const soBaoCao = await Report.countDocuments();
  const soSuCo = await Incident.countDocuments();
  const soThongBao = await Notification.countDocuments();
  const soFile = fs.existsSync(THU_MUC_UPLOADS) ? fs.readdirSync(THU_MUC_UPLOADS).length : 0;

  console.log(`Sẽ xóa: ${soBaoCao} báo cáo, ${soSuCo} sự cố, ${soThongBao} thông báo, ${soFile} file ảnh. Tài khoản được GIỮ NGUYÊN`);
  if (!xacNhan) return;

  await Report.deleteMany({});
  await Incident.deleteMany({});
  await Notification.deleteMany({});
  // Vị trí cũ và phiếu bầu gắn với dữ liệu đã xóa, đặt lại cho sạch
  await User.updateMany({}, { $unset: { last_location: '', last_location_at: '' } });
  if (fs.existsSync(THU_MUC_UPLOADS)) {
    for (const f of fs.readdirSync(THU_MUC_UPLOADS)) {
      const file = path.join(THU_MUC_UPLOADS, f);
      if (fs.statSync(file).isFile()) fs.unlinkSync(file); // [PHIÊN 12] giữ thư mục avatars
    }
  }
  console.log('🧹 Đã xóa toàn bộ dữ liệu báo cáo. Có thể bắt đầu lại từ đầu');
};

const chay = async () => {
  const cheDo = process.argv[2];
  const xacNhan = process.argv.includes('--xac-nhan');
  if (!['demo', 'all'].includes(cheDo)) {
    console.error('Cách dùng: node src/cleanTestData.js <demo|all> [--xac-nhan]');
    process.exit(1);
  }

  await mongoose.connect(process.env.MONGODB_URI);
  if (cheDo === 'demo') await donDemo(xacNhan);
  else await donTatCa(xacNhan);

  if (!xacNhan) {
    console.log('\n(Chỉ xem trước, CHƯA xóa gì. Thêm --xac-nhan vào cuối lệnh để xóa thật)');
  }
  await mongoose.disconnect();
  process.exit(0);
};

chay().catch(e => { console.error('Lỗi:', e.message); process.exit(1); });