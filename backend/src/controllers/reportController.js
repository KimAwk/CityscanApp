const Report = require('../models/Report');

// TẠO PHẢN ÁNH MỚI
exports.createReport = async (req, res) => {
  try {
    const { category_code, description, latitude, longitude, address_text, user_id } = req.body;

    if (!category_code || !latitude || !longitude) {
      return res.status(400).json({ message: 'Thiếu loại vấn đề hoặc tọa độ' });
    }

    const imagePaths = req.files ? req.files.map(file => `/uploads/${file.filename}`) : [];

    const report = await Report.create({
      user_id,
      category_code,
      description: description || '',
      location: {
        type: 'Point',
        coordinates: [parseFloat(longitude), parseFloat(latitude)]
      },
      address_text: address_text || '',
      images: imagePaths,
      status: 'pending_ai'
    });

    res.status(201).json({
      message: 'Gửi phản ánh thành công',
      report: {
        id: report._id,
        category_code: report.category_code,
        status: report.status,
        images: report.images
      }
    });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LẤY DANH SÁCH PHẢN ÁNH ĐÃ XÁC NHẬN (cho bản đồ)
exports.getMapReports = async (req, res) => {
  try {
    const reports = await Report.find({ status: 'confirmed' });

    const result = reports.map(r => ({
      id: r._id,
      category_code: r.category_code,
      latitude: r.location.coordinates[1],
      longitude: r.location.coordinates[0],
      priority_score: r.priority_score,
      image_url: r.images[0] || null,
      description: r.description
    }));

    res.json(result);
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// LẤY DANH SÁCH PHẢN ÁNH CHỜ DUYỆT (cho admin)
exports.getPendingReports = async (req, res) => {
  try {
    const reports = await Report.find({
      status: { $in: ['pending_ai', 'pending_review'] }
    }).sort({ created_at: -1 });

    res.json(reports);
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// XÁC NHẬN PHẢN ÁNH
exports.confirmReport = async (req, res) => {
  try {
    const { final_priority } = req.body;

    const report = await Report.findByIdAndUpdate(
      req.params.id,
      {
        status: 'confirmed',
        final_priority: final_priority || 1
      },
      { new: true }
    );

    if (!report) {
      return res.status(404).json({ message: 'Không tìm thấy phản ánh' });
    }

    res.json({ message: 'Đã xác nhận phản ánh', report });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};

// TỪ CHỐI PHẢN ÁNH
exports.rejectReport = async (req, res) => {
  try {
    const report = await Report.findByIdAndUpdate(
      req.params.id,
      { status: 'rejected' },
      { new: true }
    );

    if (!report) {
      return res.status(404).json({ message: 'Không tìm thấy phản ánh' });
    }

    res.json({ message: 'Đã từ chối phản ánh', report });
  } catch (error) {
    res.status(500).json({ message: 'Lỗi server', error: error.message });
  }
};