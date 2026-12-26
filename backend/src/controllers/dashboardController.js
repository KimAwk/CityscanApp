const { tinhDashboard, KHOANG } = require('../services/dashboardService');
const { dungChung, guiChung } = require('../services/boNhoTam');
const { layDuLieu, docKy } = require('../services/dashboardData'); // [PHIÊN 14E] dùng chung với trợ lý

// [PHIÊN 14] DASHBOARD ĐIỀU HÀNH (chỉ Ban quản lý)
// [PHIÊN 14B] GET /api/dashboard?month=2026-11      -> theo tháng (mặc định: tháng này)
//             GET /api/dashboard?range=7d | 30d     -> xem nhanh 7 / 30 ngày qua
// [PHIÊN 14D] GET /api/dashboard?month=2026-11&compare=2026-08     -> so sánh 2 tháng
//             GET /api/dashboard?from=2026-09-15&to=2026-10-20     -> khoảng ngày tùy chọn
// Lấy dữ liệu cần thiết (chỉ các trường dùng tới) rồi giao cho dashboardService tính.
exports.getDashboard = async (req, res) => {
  try {
    const ky = docKy(req.query, KHOANG);
    const khoa = 'dashboard:' + JSON.stringify(ky);
    await guiChung(res, `${khoa}:${req.user._id}`, async () => {
      // Nhiều người cùng xem một kỳ thì chỉ tính 1 lần
      const chung = await dungChung(khoa, async () =>
        tinhDashboard({ ...(await layDuLieu()), now: Date.now(), ...ky }));
      const kq = { ...chung, moderation: { ...chung.moderation } }; // bản riêng cho từng người
      // [PHIÊN 26] Yêu cầu kiểm tra lại đang chờ (cho thẻ "Cần xử lý ngay")
      kq.moderation.appeals_pending = await require('./appealController')
        .demChoXem(req.user).catch(() => 0);
      return kq;
    });
  } catch (error) {
    console.error('Lỗi getDashboard:', error.message);
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
