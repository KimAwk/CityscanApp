# CityScan

Ứng dụng di động hỗ trợ phát hiện và đánh giá mức độ nghiêm trọng của các vấn đề đô thị bằng AI.

## Giới thiệu

CityScan cho phép người dân phản ánh các sự cố đường sá (ổ gà, sụt lở, cây đổ, nứt đường) bằng hình ảnh và vị trí GPS. Hệ thống dùng AI để nhận diện loại vấn đề và đánh giá mức độ khẩn cấp từ hình ảnh, kết hợp dữ liệu cộng đồng để phát hiện báo cáo trùng và tính Priority Score, từ đó xác định các vấn đề cần được ưu tiên xử lý.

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

Dữ liệu loại cũ (Ngập nước, Khác): backend **tự xóa mỗi lần khởi động** (sự cố, báo cáo, thông báo, ảnh của các loại đã bỏ; in số lượng đã xóa ra terminal), và mọi API đọc dữ liệu đều chỉ trả 4 loại đang dùng. Muốn xem trước số liệu mà không xóa: `npm run migrate:categories`.

## Danh mục sự cố

Chỉ còn 4 loại: **ổ gà, sụt lở, cây đổ, nứt đường** (khai báo chung ở `backend/src/config/categories.js` và `mobile/lib/app_constants.dart`). Model AI hiện nhận diện được ổ gà, sụt lở, cây đổ; **nứt đường chưa có trong model** nên báo cáo nứt đường luôn chờ quản trị viên duyệt và mức độ chỉ dựa vào câu trả lời của người gửi. Khi train thêm lớp `crack` cho model thì thêm `'crack'` vào `LOAI_AI` (backend) và `kAiCategories` (app). Lớp `flood` của model cũ bị backend bỏ qua.

## Duyệt báo cáo và đánh giá mức độ

- **AI tự duyệt:** AI nhận ra trong ảnh đúng loại người gửi chọn với độ tin cậy ≥ 50% thì báo cáo được duyệt ngay, mức độ lấy theo KNN. AI không nhận ra sự cố, người gửi đổi sang loại khác loại AI nhận ra, AI chưa đủ chắc, loại AI chưa học (nứt đường) hoặc AI lỗi thì báo cáo chờ quản trị viên duyệt (lý do lưu ở `report.auto_decision`). Quản trị viên vẫn mở sự cố AI đã duyệt để xác nhận lại hoặc từ chối; báo cáo AI đã duyệt mà bị từ chối thì người gửi không bị tính vi phạm.
- **Mô tả:** chỉ bắt buộc (≥ 10 ký tự) khi báo cáo phải chờ quản trị viên vì AI không nhận ra sự cố hoặc người gửi chọn loại khác loại AI nhận ra.
- **Mức độ nguy hiểm bằng KNN** (`backend/src/services/severityService.js`): 3 đặc trưng chuẩn hóa 0–1 (câu trả lời của người gửi, số vật thể AI thấy, tỉ lệ diện tích vật thể trong ảnh), khoảng cách Euclid có trọng số 2:1:1, bỏ phiếu theo trọng số 1/(d + 0,05) trong các mẫu cùng loại, hòa thì chọn mức nặng hơn. k chọn tự động trong {3, 5, 7} bằng kiểm định chéo bỏ-một (LOOCV). Tập mẫu = 76 mẫu tham chiếu (`backend/src/data/severityReference.js`) + báo cáo quản trị viên đã chốt mức (trọng số 2), nên mô hình học dần theo quyết định thực tế. Dashboard của Ban quản lý chỉ hiện các số liệu vận hành (AI nhận đúng loại, đánh giá đúng mức độ, tỉ lệ tự duyệt); có thể lọc theo tháng, so sánh 2 tháng bất kỳ, hoặc chọn khoảng ngày tùy ý.

## Trợ lý điều hành AI (Ban quản lý)

Nút nổi ở góc Dashboard mở khung chat với trợ lý, đọc đúng kỳ đang lọc:

- **Việc cần chú ý, điểm nóng, nên xử lý trước**: backend tự tính từ database (`backend/src/services/assistantService.js`), không cần AI: tuyến đường có từ 2 sự cố chưa xử lý (gộp theo tên đường trong địa chỉ), sự cố quá hạn, tồn đọng chờ duyệt, loại sự cố tăng đột biến, khung giờ cao điểm...
- **Hỏi tự do** (vd "Đường X nên xử lý thế nào?", "Tóm tắt tình hình để báo cáo cuộc họp"): backend gửi bản tóm tắt số liệu + kiến thức xử lý từng loại sự cố cho **Google Gemini** (gói miễn phí) để trả lời tiếng Việt, chỉ dựa trên số liệu được cung cấp.
- Gemini lỗi, hết lượt miễn phí hoặc chưa có khóa: tự trả lời bằng gợi ý theo luật, khung chat vẫn dùng được.
- Khóa API chỉ nằm ở backend; chỉ gửi số liệu tổng hợp và tên đường, không gửi thông tin cá nhân người dân; chỉ tài khoản Ban quản lý dùng được; giới hạn 20 câu hỏi / 10 phút mỗi tài khoản.

Cấu hình: lấy khóa miễn phí tại https://aistudio.google.com/apikey rồi thêm vào `backend/.env`:

```
GEMINI_API_KEY=khoa_cua_ban
GEMINI_MODEL=gemini-2.5-flash,gemini-2.5-flash-lite
```

## Thành viên

- Võ Kim Anh
- Trần Quang Diệu

## Trường

Khoa Công nghệ Thông tin — Trường Đại học Văn Lang. Khóa luận tốt nghiệp — Học kỳ 1
