# CityScan

Ứng dụng di động hỗ trợ phát hiện và đánh giá mức độ nghiêm trọng của các vấn đề đô thị bằng AI.

## Giới thiệu

CityScan cho phép người dân phản ánh các vấn đề đô thị (ổ gà, ngập, sụt lở, cây đổ...) bằng hình ảnh và vị trí GPS. Hệ thống dùng AI để nhận diện loại vấn đề và đánh giá mức độ khẩn cấp từ hình ảnh, kết hợp dữ liệu cộng đồng để phát hiện báo cáo trùng và tính Priority Score, từ đó xác định các vấn đề cần được ưu tiên xử lý.

## Công nghệ sử dụng

- **Mobile:** Flutter / Dart
- **Backend:** Node.js / Express
- **Database:** MongoDB (MongoDB Atlas)
- **AI Service:** Python, YOLO (Computer Vision)
- **Bản đồ:** OpenStreetMap (flutter_map)

## Cấu trúc dự án

- `mobile/` — Ứng dụng Flutter
- `backend/` — API server Node.js/Express
- `ai-service/` — Dịch vụ AI nhận diện và chấm điểm (Python)
- `docs/` — Tài liệu thiết kế và khóa luận

## Chạy dự án trên máy mới

Những thứ không có trong Git, phải lấy riêng:

1. `backend/.env`: copy từ `backend/.env.example` rồi điền chuỗi kết nối MongoDB và `JWT_SECRET` (hỏi thành viên còn lại, 2 máy phải dùng giống nhau).
2. `ai-service/cityscan_model.pt`: lấy từ thành viên đã train (Drive/Zalo).
3. `ai-service/dataset/` (chỉ cần khi train lại): tạo `ai-service/.env` theo `ai-service/.env.example` rồi chạy `python download_dataset.py`.

Chạy 3 phần, mỗi phần một cửa sổ terminal:

```
# 1. AI service
cd ai-service
venv\Scripts\activate
python app.py

# 2. Backend
cd backend
npm install
npm run dev

# 3. App
cd mobile
flutter pub get
flutter run
```

Lần đầu dùng database mới: `npm run seed:categories` (tạo các loại vấn đề) và `npm run seed:admin` (đặt KimAnh làm Ban quản lý, QuangDieu làm Quản trị viên), chạy trong thư mục `backend`.

## Thành viên

- Võ Kim Anh
- Trần Quang Diệu

## Trường

Khoa Công nghệ Thông tin — Trường Đại học Văn Lang. Khóa luận tốt nghiệp — Học kỳ 1
