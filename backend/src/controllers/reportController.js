const Report = require('../models/Report');

// TẠO PHẢN ÁNH MỚI
exports.createReport = async (req, res) => {
  try {
    const { category_code, description, latitude, longitude, address_text, user_id } = req.body;

    // Kiểm tra thông tin bắt buộc
    if (!category_code || !latitude || !longitude) {
      return res.status(400).json({ message: 'Thiếu loại vấn đề hoặc tọa độ' });
    }

    // Lấy đường dẫn các ảnh đã upload
    const imagePaths = req.files ? req.files.map(file => `/uploads/${file.filename}`) : [];

    // Tạo phản ánh
    const report = await Report.create({
      user_id,
      category_code,
      description: description || '',
      location: {
        type: 'Point',
        coordinates: [parseFloat(longitude), parseFloat(latitude)] // [kinh độ, vĩ độ]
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