require('dotenv').config();
const mongoose = require('mongoose');
const { LOAI, TEN_LOAI } = require('./config/categories');
const { donDuLieuLoaiCu } = require('./services/categoryCleanup');

// [PHIÊN 14D] CHUYỂN DỮ LIỆU SANG DANH MỤC MỚI: npm run migrate:categories [-- --xac-nhan]
// Danh mục chỉ còn: ổ gà, sụt lún, cây đổ, nứt đường (bỏ Ngập nước và Khác)
// [PHIÊN 16] Logic chuyển sang services/categoryCleanup.js; backend cũng tự chạy bước này mỗi lần khởi động
// Không có --xac-nhan thì chỉ ĐẾM và in ra, không đổi gì (để xem trước cho chắc)

const xacNhan = process.argv.includes('--xac-nhan');

const chay = async () => {
  await mongoose.connect(process.env.MONGODB_URI);
  console.log(`Đã kết nối database. Danh mục: ${LOAI.map(l => TEN_LOAI[l]).join(', ')}`);

  const kq = await donDuLieuLoaiCu({ xacNhan });
  console.log('Sự cố thuộc loại đã bỏ:', kq.su_co, JSON.stringify(kq.su_co_theo_loai));
  console.log('Báo cáo sẽ xóa:', kq.bao_cao, JSON.stringify(kq.bao_cao_theo_loai));
  console.log('Sự cố hợp lệ cần đếm lại người báo:', kq.can_dem_lai);
  console.log('Thông báo của sự cố bị xóa:', kq.thong_bao, '| Phiên gửi phản ánh cần bỏ loại cũ:', kq.phien);
  // [PHIÊN 20] Mã cũ được ĐỔI TÊN (giữ dữ liệu): landslide -> land_subsidence, crack -> road_crack
  console.log('Bản ghi đổi mã cũ sang mã mới (giữ nguyên dữ liệu):', kq.doi_ma);

  if (!kq.co_du_lieu_cu) {
    console.log('\n✅ Database không còn dữ liệu của loại đã bỏ.');
  } else if (!xacNhan) {
    console.log('\nChưa đổi gì. Kiểm tra số liệu ở trên rồi chạy lại với: npm run migrate:categories -- --xac-nhan');
  } else {
    console.log(`\n✅ Xong: xóa ${kq.su_co_da_xoa} sự cố, ${kq.bao_cao} báo cáo, ${kq.anh} ảnh; ` +
      `đếm lại ${kq.da_dem_lai} sự cố`);
  }
  await mongoose.disconnect();
};

chay().catch(async (loi) => {
  console.error('Lỗi:', loi.message);
  await mongoose.disconnect();
  process.exit(1);
});
