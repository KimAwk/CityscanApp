# Quy ước làm việc với Git — Nhóm CityScan

## Nguyên tắc
- Nhánh `main` là nhánh chung.
- Luôn `git pull origin main` trước khi bắt đầu làm.
- Luôn commit và push sau khi làm xong để người kia thấy.

## Quy trình mỗi ngày
1. Đầu buổi, kéo code mới nhất:
   git pull origin main
2. Làm việc, rồi lưu:
   git add .
   git commit -m "Mo ta ngan gon viec vua lam"
   git push origin main
3. Nếu push bị từ chối vì người kia đã đẩy trước:
   git pull origin main
   (gộp xong) git push origin main

## Quy ước commit
- Viết ngắn gọn, rõ việc, tiếng Việt không dấu.
- Ví dụ: "Them API dang nhap", "Sua loi hien thi ban do"

## Những thứ KHÔNG đưa lên Git
- File `.env` (mật khẩu MongoDB, JWT secret, Roboflow API key). Mỗi máy tự tạo theo `backend/.env.example`.
- Model `.pt`: gửi cho nhau qua Drive/Zalo, đặt vào `ai-service/`.
- Dataset `ai-service/dataset/`: tải lại bằng `python download_dataset.py` (cần `ROBOFLOW_API_KEY` trong `ai-service/.env`).
- Ảnh người dùng gửi trong `backend/uploads/`.
- Không bao giờ dán API key hay mật khẩu vào file tài liệu hay code.
