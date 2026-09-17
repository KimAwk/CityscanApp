# Kiến trúc hệ thống CityScan

## Tổng quan

Hệ thống gồm bốn thành phần chính giao tiếp qua HTTP:

1. **Mobile App (Flutter)** — nơi người dùng gửi phản ánh và xem bản đồ các vấn đề đã được xác nhận.
2. **Backend (Node.js/Express)** — nhận phản ánh, lưu trữ, điều phối luồng xử lý, cung cấp API cho app và trang quản trị.
3. **AI Service (Python/YOLO)** — nhận ảnh, nhận diện loại vấn đề, đánh giá mức nghiêm trọng, trả điểm về cho Backend.
4. **Database (MongoDB Atlas)** — lưu người dùng, phản ánh, phân loại.

## Luồng xử lý một phản ánh

1. Người dùng gửi phản ánh (loại vấn đề + ảnh + GPS + mô tả) từ app. Backend lưu với trạng thái `pending_ai`.
2. Backend gọi AI Service để nhận diện và chấm điểm, cập nhật kết quả, chuyển trạng thái `pending_review`.
3. Admin xem phản ánh, đối chiếu điểm AI, xác nhận hoặc từ chối.
4. Phản ánh được xác nhận (`confirmed`) sẽ hiển thị dưới dạng điểm tọa độ (pin) trên bản đồ cho mọi người dùng.

## Thuật toán Priority Score

Priority Score kết hợp các yếu tố:
- Mức nghiêm trọng do AI đánh giá từ hình ảnh
- Độ khẩn cấp theo loại vấn đề
- Số lượng phản ánh trùng nhau từ cộng đồng tại cùng khu vực

(Chi tiết công thức sẽ được hoàn thiện trong quá trình phát triển.)

## Vòng đời trạng thái phản ánh

pending_ai → pending_review → confirmed / rejected → resolved