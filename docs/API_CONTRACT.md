# API Contract — CityScan

Tài liệu quy định các endpoint giữa Mobile (Flutter) và Backend (Node.js).
Địa chỉ gốc (base URL) khi chạy máy local: http://localhost:3000/api

## 1. Xác thực

### POST /auth/register
- Vào: { "username", "password", "full_name" }
- Ra: { "token", "user": { "id", "username", "full_name", "role" } }

### POST /auth/login
- Vào: { "username", "password" }
- Ra: { "token", "user": { "id", "username", "full_name", "role" } }

## 2. Phản ánh (người dùng)

### POST /reports
- Gửi phản ánh mới (kèm ảnh, dạng form-data).
- Vào: category_id, description, latitude, longitude, address_text, images[]
- Ra: { "id", "status": "pending_ai" }

### GET /reports/map
- Lấy danh sách phản ánh đã xác nhận để hiển thị pin trên bản đồ.
- Ra: [ { "id", "category", "latitude", "longitude", "priority_score", "image_url" } ]

### GET /reports/:id
- Lấy chi tiết một phản ánh.

### GET /reports/mine
- Lấy các phản ánh của người dùng đang đăng nhập.

## 3. Quản trị (chỉ admin)

### GET /admin/reports/pending
- Danh sách phản ánh chờ duyệt, sắp theo điểm tin cậy.

### POST /admin/reports/:id/confirm
- Vào: { "final_priority" }
- Đổi trạng thái thành "confirmed".

### POST /admin/reports/:id/reject
- Vào: { "reason" }
- Đổi trạng thái thành "rejected".

## 4. Nội bộ (Backend gọi AI Service)

### POST /internal/ai/score
- Vào: report_id (hoặc ảnh + category)
- Ra: { "predicted_category", "confidence_score", "priority_score", "reason" }

## Danh sách loại vấn đề (category code)
- pothole — Ổ gà
- flood — Ngập
- landslide — Sụt lở
- fallen_tree — Cây đổ
- other — Khác