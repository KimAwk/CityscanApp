# CityScan

Ứng dụng di động hỗ trợ phát hiện và đánh giá mức độ nghiêm trọng của các vấn đề đô thị bằng AI.

## Giới thiệu

CityScan cho phép người dân phản ánh các sự cố đường sá (ổ gà, sụt lún, cây đổ, nứt đường) bằng hình ảnh và vị trí GPS. Hệ thống dùng AI để nhận diện loại vấn đề và đánh giá mức độ khẩn cấp từ hình ảnh, kết hợp dữ liệu cộng đồng để phát hiện báo cáo trùng và tính Priority Score, từ đó xác định các vấn đề cần được ưu tiên xử lý.

## Công nghệ sử dụng

- **Mobile:** Flutter / Dart
- **Backend:** Node.js / Express
- **Database:** MongoDB (MongoDB Atlas)
- **AI:** YOLO (Computer Vision) chạy **ngay trên điện thoại** bằng TensorFlow Lite / LiteRT (`flutter_litert`); Python chỉ dùng để chuyển model sau khi train
- **Bản đồ:** OpenStreetMap (flutter_map)

## Cấu trúc dự án

- `mobile/` — Ứng dụng Flutter
- `backend/` — API server Node.js/Express
- `ai-service/` — Công cụ Python cho model AI: chuyển `.pt` sang `.tflite` cho app (`chuyen_tflite.py`), kiểm tra nhãn. `app.py` (server AI cũ) không còn cần để chạy hệ thống, chỉ dùng khi gửi ảnh thử hàng loạt từ máy tính
- `docs/` — Tài liệu thiết kế và khóa luận

## Chạy dự án trên máy mới

Những thứ không có trong Git, phải lấy riêng:

1. `backend/.env`: copy từ `backend/.env.example` rồi điền chuỗi kết nối MongoDB và `JWT_SECRET` (hỏi thành viên còn lại, 2 máy phải dùng giống nhau).

Model AI đã nằm sẵn trong app: `mobile/assets/models/cityscan_model.tflite` (có trong Git, không phải lấy riêng). Model đang dùng (18/11/2026): YOLO26m-seg, 4 lớp `Land-Subsidence`, `fallen_tree`, `pothole`, `road_crack`, ảnh 1024, mAP50 khung 0,55 / mặt nạ 0,52. File `.pt` gốc (`ai-service/cityscan_model.pt`) chỉ cần khi muốn chuyển lại model.

Chạy 2 phần, mỗi phần một cửa sổ terminal (không còn phải chạy AI service):

```
# 1. Backend
cd backend
npm install
npm run dev

# 2. App
cd mobile
flutter pub get
flutter run
```

## Đưa backend lên mạng (Render)

App mặc định gọi backend ở máy chủ online `https://cityscan-api-4byz.onrender.com` (`mobile/lib/config.dart`), nên điện thoại dùng 5G hay Wi-Fi nào cũng được. Cơ sở dữ liệu vẫn là MongoDB Atlas như cũ.

- **Ảnh lưu trong MongoDB:** máy chủ online xóa ổ đĩa mỗi lần khởi động lại, nên mỗi ảnh gửi lên được chép thêm vào MongoDB (GridFS, `backend/src/services/khoAnh.js`). Đường dẫn ảnh giữ dạng `/uploads/...`, app không phải sửa. Ảnh cũ chỉ có trên laptop: backend tự chép lên MongoDB mỗi lần khởi động (chỉ chép ảnh chưa có), hoặc chạy tay `npm run chuyen-anh`.
- **Cấu hình Render:** file `render.yaml` ở thư mục gốc (Node 22, gói miễn phí, Singapore). Khóa bí mật (`MONGODB_URI`, `JWT_SECRET`, `GEMINI_API_KEY`, `GEMINI_MODEL`) nhập trên Render, không đưa lên Git; file khóa Firebase thêm ở Secret Files tên `firebase-service-account.json`.
- **MongoDB Atlas:** Network Access phải cho phép `0.0.0.0/0` vì máy chủ Render không có IP cố định.
- **Gói miễn phí:** máy chủ ngủ sau 15 phút không ai dùng, lần mở app đầu tiên chờ khoảng 30 - 60 giây (app hiện "Đang kết nối máy chủ..."). Lúc ngủ thì việc tự nhắc sự cố quá hạn cũng tạm dừng.
- **Chạy backend trên laptop như trước:** `flutter run --dart-define=SERVER_URL=http://<IP laptop>:3000` (cùng Wi-Fi) hoặc `http://10.0.2.2:3000` (máy ảo).

## AI chạy trên điện thoại

Ảnh không gửi lên server để nhận diện nữa: app tự chạy model YOLO ngay trên máy (`mobile/lib/services/ai_tren_may.dart`), không cần mạng ở bước này.

1. Chọn / chụp ảnh xong, app đọc ảnh (xoay đúng chiều theo EXIF, ảnh JPEG lớn được giải mã thu nhỏ cho nhanh), đo độ sáng, độ nét, kích thước để giải thích khi AI không nhận ra.
2. Letterbox ảnh vào khung 1024 x 1024, chạy model `.tflite` (CPU 4 luồng, trong 1 isolate riêng nên giao diện không bị đứng).
3. Hậu xử lý: giữ khung có điểm ≥ 0,25, NMS theo từng lớp (IoU 0,7), đổi tọa độ về ảnh gốc. App điền sẵn loại sự cố và báo lời giải thích ngay.
4. Khi gửi báo cáo, app gửi kèm kết quả AI (trường `ai_result`, chuỗi JSON). Backend (`backend/src/services/aiService.js`) **không tin số liệu từ app**: kiểm tra từng trường, chặn tọa độ trong ảnh, tính lại diện tích và bảng tổng hợp, rồi dùng như trước (AI tự duyệt, KNN đánh giá mức độ, khung vẽ trên ảnh). Thiếu hoặc sai dạng thì báo cáo chờ kiểm duyệt viên duyệt.
5. Ảnh nghiệm thu của Nhân viên hiện trường cũng được AI trên máy kiểm lại trước khi gửi (còn thấy sự cố thì gắn cờ cho kiểm duyệt viên).

Model trên điện thoại được chuyển từ model train (Colab) bằng `ai-service/chuyen_tflite.py`: chép trọng số model phân vùng sang model phát hiện cùng cấu trúc (khung ra giống hệt, bỏ nhánh mặt nạ app không dùng), xuất LiteRT ảnh 1024, lượng tử hóa trọng số INT8: 78 MB còn 21 MB, nhanh hơn khoảng 2,5 lần, độ tin cậy lệch trung bình khoảng 0,02 so với bản đầy đủ. **Train model mới:** chép `best.pt` vào `ai-service`, chạy `python chuyen_tflite.py best.pt` (cài `pip install "ultralytics>=8.4.200" litert-torch ai-edge-litert ai-edge-quantizer`), rồi chạy lại app. Tên lớp lấy từ file `mobile/assets/models/cityscan_model.json` đi kèm.

Đổi lại: kết quả AI do app gửi lên nên về lý thuyết có thể bị làm giả bằng cách gọi API trực tiếp. Backend đã kiểm tra dữ liệu, giới hạn 5 báo cáo / 10 phút, chặn ảnh trùng, và kiểm duyệt viên vẫn mở lại được mọi sự cố AI đã duyệt.

Lần đầu dùng database mới: `npm run seed:categories` (tạo các loại vấn đề) và `npm run seed:admin -- <matkhau>` (KimAnh làm Ban quản lý, QuangDieu làm Kiểm duyệt viên, tạo 2 Nhân viên hiện trường `nhanvien1`, `nhanvien2` nếu chưa có), chạy trong thư mục `backend`.

Dữ liệu loại cũ (Ngập nước, Khác): backend **tự xóa mỗi lần khởi động** (sự cố, báo cáo, thông báo, ảnh của các loại đã bỏ; in số lượng đã xóa ra terminal), và mọi API đọc dữ liệu đều chỉ trả 4 loại đang dùng. Mã cũ `landslide`, `crack` thì được đổi tên, không xóa (xem mục Danh mục sự cố).

## Danh mục sự cố và nhãn train AI

4 loại, **mã loại = nhãn trong file train sau khi chuẩn hóa** (viết thường, `-` và khoảng trắng đổi thành `_`):

| Nhãn trong `data.yaml` | Mã loại trong hệ thống | Tên hiển thị |
|---|---|---|
| `pothole` | `pothole` | Ổ gà |
| `road_crack` | `road_crack` | Nứt đường |
| `fallen_tree` | `fallen_tree` | Cây đổ |
| `Land-Subsidence` | `land_subsidence` | Sụt lún |

- Khai báo chung ở `backend/src/config/categories.js`, `mobile/lib/app_constants.dart` và `ai-service/nhan.py`.
- Nhãn của model cũ vẫn đọc được: `landslide` thành `land_subsidence`, `crack` thành `road_crack`, `fallen-tree` thành `fallen_tree`. Lớp `flood` bị bỏ qua.
- **Kiểm tra nhãn của model:** trong thư mục `ai-service` chạy `python kiem_tra_nhan.py` (model đang dùng) hoặc `python kiem_tra_nhan.py duong_dan/best.pt` (model mới train, trước khi thay vào) để xem model có đủ 4 loại không. Dùng được cả với file `data.yaml` của dataset trước khi train. Model được train trên Colab, dataset và kết quả train không để trong project.
- **AI tự biết model học những loại nào:** app gửi kèm danh sách lớp của model trên điện thoại trong kết quả AI, backend cập nhật theo. Model chưa học loại nào (vd model cũ chưa có nứt đường) thì báo cáo loại đó luôn chờ kiểm duyệt viên duyệt. Train xong, chạy `python chuyen_tflite.py best.pt` rồi chạy lại app là hệ thống tự dùng đủ 4 loại, không phải sửa code.
- **Đổi mã cũ:** `landslide` thành `land_subsidence` (Sụt lở đổi thành Sụt lún), `crack` thành `road_crack`. Dữ liệu cũ trong database được backend **tự đổi tên mã khi khởi động** (giữ nguyên dữ liệu). Dữ liệu loại đã bỏ (Ngập nước, Khác) thì bị xóa. Muốn xem trước số liệu mà không đổi gì: `npm run migrate:categories`.
- Ảnh thử hàng loạt (`node src/seedTestData.js`): thư mục con đặt theo mã hoặc nhãn train (`pothole`, `road_crack`, `fallen_tree`, `Land-Subsidence`...). Script gửi từ máy tính nên nhờ `ai-service/app.py` (đang chạy) chấm ảnh thay điện thoại; không chạy thì báo cáo vẫn gửi được nhưng không kèm kết quả AI.

## 4 vai trò và luồng xử lý

| Vai trò | Mã | Làm gì trên app |
|---|---|---|
| Người dân | `citizen` | Gửi báo cáo, xem bản đồ, nhận cảnh báo nguy hiểm, xác nhận "Vẫn còn / Đã hết" |
| Kiểm duyệt viên | `moderator` | Duyệt báo cáo AI chưa chắc, từ chối bằng lý do chuẩn, nghiệm thu (so ảnh trước / sau), điều phối (giao / giao lại / thu hồi việc) |
| Nhân viên hiện trường | `field_officer` | Nhận việc theo mức nguy hiểm và hạn, ra hiện trường sửa, chụp ảnh sau khi sửa tại chỗ |
| Ban quản lý | `manager` | Dashboard điều hành, tài khoản, vi phạm, mở khóa (không điều phối) |

Tên cũ `user` / `admin` được backend **tự đổi khi khởi động** thành `citizen` / `moderator` (app cũ còn lưu tên cũ cũng tự hiểu).

**Tiếp nhận → Xử lý → Nghiệm thu** (trạng thái sự cố, `backend/src/config/incidentFlow.js`):

1. `pending_review` Chờ duyệt: AI không chắc thì Kiểm duyệt viên xem. AI khớp loại (≥ 50%) thì tự duyệt.
2. `approved` Chờ nhận việc: đã lên bản đồ. Hạn xử lý tính từ lúc duyệt lần đầu: Nguy hiểm 24 giờ, Cao 3 ngày, Trung bình 5 ngày, Thấp 7 ngày.
3. `in_progress` Đang xử lý: 1 nhân viên nhận (nhận bằng `findOneAndUpdate` có điều kiện nên 2 người bấm cùng lúc chỉ 1 người được, mỗi người giữ tối đa 5 việc). Báo cáo trùng trong lúc đang sửa được gộp vào đúng sự cố đó.
4. `pending_verification` Chờ nghiệm thu: nhân viên chụp ảnh sau khi sửa **bằng camera** (không chọn ảnh thư viện), GPS lúc chụp phải **trong 50 m** quanh vị trí sự cố, ảnh không được trùng ảnh đã có. AI chạy lại trên ảnh sau sửa, vẫn thấy sự cố thì gắn cờ cho Kiểm duyệt viên.
5. Kiểm duyệt viên so ảnh trước / sau: **Đạt** thì `resolved` và báo mọi người dân đã báo; **Chưa đạt** thì quay lại `in_progress` cho đúng nhân viên đó, kèm lý do.

Quá hạn: backend kiểm tra 15 phút một lần, báo Kiểm duyệt viên (và nhân viên đang giữ việc). Kiểm duyệt viên thu hồi hoặc giao lại ở tab Điều phối. Mọi bước được ghi vào nhật ký `incident.history` (ai làm, lúc nào).

**Vi phạm** (`backend/src/config/violations.js`): Kiểm duyệt viên chọn lý do chuẩn khi từ chối. Chỉ lỗi cố ý mới tính vi phạm: ảnh giả / không phải hiện trường, spam, sai vị trí, sai loại **khi AI đã cảnh báo**. Trùng sự cố, sự cố đã xử lý, thiếu thông tin không tính. AI không bao giờ tự ghi vi phạm. Vi phạm không tự hết hạn; đủ 3 vi phạm thì chỉ **khóa quyền gửi báo cáo** (vẫn đăng nhập, xem bản đồ, nhận cảnh báo; báo cáo đang chờ vẫn được duyệt, có nhãn "người gửi đang bị khóa"). Ban quản lý thu hồi từng vi phạm (kiểm duyệt nhầm) hoặc mở khóa kèm lý do (đếm lại từ 0, lịch sử vẫn giữ). Vi phạm cũ (đếm trước Phiên 21) được chuyển thành vi phạm `legacy`.

Dashboard Ban quản lý có thêm tab **Xử lý** (thời gian nhận / sửa, đúng hạn, nghiệm thu, từng nhân viên) và **Kiểm duyệt** (vi phạm, tài khoản bị khóa, kiểm tra chéo từng Kiểm duyệt viên).

## Duyệt báo cáo và đánh giá mức độ

- **AI tự duyệt:** AI nhận ra trong ảnh đúng loại người gửi chọn với độ tin cậy ≥ 50% thì báo cáo được duyệt ngay, mức độ lấy theo KNN. AI không nhận ra sự cố, người gửi đổi sang loại khác loại AI nhận ra, AI chưa đủ chắc, loại model đang chạy chưa học hoặc AI lỗi thì báo cáo chờ kiểm duyệt viên duyệt (lý do lưu ở `report.auto_decision`). Kiểm duyệt viên vẫn mở sự cố AI đã duyệt để xác nhận lại hoặc từ chối; báo cáo AI đã duyệt mà bị từ chối thì người gửi không bị tính vi phạm.
- **Mô tả:** chỉ bắt buộc (≥ 10 ký tự) khi báo cáo phải chờ kiểm duyệt viên vì AI không nhận ra sự cố hoặc người gửi chọn loại khác loại AI nhận ra.
- **Mức độ nguy hiểm bằng KNN** (`backend/src/services/severityService.js`): 3 đặc trưng chuẩn hóa 0–1 (câu trả lời của người gửi, số vật thể AI thấy, tỉ lệ diện tích vật thể trong ảnh), khoảng cách Euclid có trọng số 2:1:1, bỏ phiếu theo trọng số 1/(d + 0,05) trong các mẫu cùng loại, hòa thì chọn mức nặng hơn. k chọn tự động trong {3, 5, 7} bằng kiểm định chéo bỏ-một (LOOCV). Tập mẫu = 76 mẫu tham chiếu (`backend/src/data/severityReference.js`) + báo cáo kiểm duyệt viên đã chốt mức (trọng số 2), nên mô hình học dần theo quyết định thực tế. Dashboard của Ban quản lý chỉ hiện các số liệu vận hành (AI nhận đúng loại, đánh giá đúng mức độ, tỉ lệ tự duyệt); có thể lọc theo tháng, so sánh 2 tháng bất kỳ, hoặc chọn khoảng ngày tùy ý.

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
