const { KHOANG } = require('../services/dashboardService');
const { layDuLieu, docKy } = require('../services/dashboardData');
const tl = require('../services/assistantService');

// [PHIÊN 14E] TRỢ LÝ ĐIỀU HÀNH (chỉ Ban quản lý)
// GET  /api/assistant/insights?<kỳ như dashboard>  -> việc cần chú ý, điểm nóng, ưu tiên, câu hỏi gợi ý
//                                                     (tự tính từ số liệu, KHÔNG gọi AI nên luôn nhanh)
// POST /api/assistant/chat?<kỳ>  body { message, history: [{ role: 'user'|'model', text }] }
//                                                  -> câu trả lời của Gemini, lỗi thì trả lời theo luật

const DO_DAI_CAU_HOI = 600;
const SO_LUOT_LICH_SU = 10; // chỉ gửi 10 lượt gần nhất để câu hỏi gọn, tiết kiệm lượt miễn phí
const DO_DAI_LUOT = 3000;

// Giới hạn mỗi tài khoản 20 câu hỏi / 10 phút (bảo vệ lượt miễn phí của Gemini)
const GIOI_HAN = 20;
const KHUNG_GIO = 10 * 60 * 1000;
const lichSuGoi = new Map();
const vuotGioiHan = (userId) => {
  const now = Date.now();
  const ds = (lichSuGoi.get(userId) || []).filter(t => now - t < KHUNG_GIO);
  if (ds.length >= GIOI_HAN) {
    lichSuGoi.set(userId, ds);
    return true;
  }
  ds.push(now);
  lichSuGoi.set(userId, ds);
  return false;
};

const kyDangXem = (nc) => {
  const p = nc.d.period;
  return { kind: p.kind, label: p.label, previous_label: p.previous_label, same_period: p.same_period };
};

exports.getInsights = async (req, res) => {
  try {
    const nc = tl.taoNguCanh({ ...(await layDuLieu()), now: Date.now(), ky: docKy(req.query, KHOANG) });
    const b = nc.d.backlog;
    res.json({
      generated_at: new Date(nc.now),
      period: kyDangXem(nc),
      ai: tl.thongTinAI(),
      summary: {
        open_reports: nc.d.open_reports.total,
        pending_review: b.pending_review,
        danger_open: b.danger_open,
        overdue: b.overdue,
        overdue_danger: b.overdue_danger
      },
      recommendations: nc.deXuat,
      hotspots: nc.diemNong,
      priorities: nc.uuTien,
      quick_questions: tl.cauHoiGoiY(nc)
    });
  } catch (error) {
    console.error('Lỗi trợ lý (insights):', error.message);
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

exports.chat = async (req, res) => {
  try {
    const cauHoi = String(req.body?.message || '').trim();
    if (!cauHoi) return res.status(400).json({ message: 'Vui lòng nhập câu hỏi' });
    if (cauHoi.length > DO_DAI_CAU_HOI) {
      return res.status(400).json({ message: `Câu hỏi tối đa ${DO_DAI_CAU_HOI} ký tự` });
    }
    if (vuotGioiHan(String(req.user._id))) {
      return res.status(429).json({ message: 'Bạn hỏi hơi nhanh, vui lòng chờ vài phút rồi hỏi tiếp' });
    }

    const lichSu = (Array.isArray(req.body?.history) ? req.body.history : [])
      .filter(t => t && ['user', 'model'].includes(t.role) && typeof t.text === 'string' && t.text.trim())
      .slice(-SO_LUOT_LICH_SU)
      .map(t => ({ role: t.role, text: t.text.slice(0, DO_DAI_LUOT) }));

    const nc = tl.taoNguCanh({ ...(await layDuLieu()), now: Date.now(), ky: docKy(req.query, KHOANG) });
    const kq = await tl.traLoi({ cauHoi, lichSu, nc });
    res.json({ ...kq, generated_at: new Date(nc.now), period: kyDangXem(nc) });
  } catch (error) {
    console.error('Lỗi trợ lý (chat):', error.message);
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};
