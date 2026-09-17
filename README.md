# CityScan

Ứng dụng di động hỗ trợ phát hiện và đánh giá mức độ nghiêm trọng của các vấn đề đô thị bằng AI.

## Giới thiệu

CityScan cho phép người dân phản ánh các vấn đề đô thị (ổ gà, ngập, sụt lở, cây đổ...) bằng hình ảnh và vị trí GPS. Hệ thống dùng AI để nhận diện loại vấn đề và đánh giá mức độ khẩn cấp từ hình ảnh, kết hợp dữ liệu cộng đồng để phát hiện báo cáo trùng và tính Priority Score, từ đó xác định các vấn đề cần được ưu tiên xử lý.

## Công nghệ sử dụng

- **Mobile:** Flutter / Dart
- **Backend:** Node.js / Express
- **Database:** MongoDB (MongoDB Atlas)
- **AI Service:** Python, YOLO (Computer Vision)
- **Bản đồ:** Google Maps

## Cấu trúc dự án

- `mobile/` — Ứng dụng Flutter
- `backend/` — API server Node.js/Express
- `ai-service/` — Dịch vụ AI nhận diện và chấm điểm (Python)
- `docs/` — Tài liệu thiết kế và khóa luận

## Thành viên

- Võ Kim Anh
- Trần Quang Diệu

## Trường

Khoa Công nghệ Thông tin — Trường Đại học Văn Lang. Khóa luận tốt nghiệp — Học kỳ 1