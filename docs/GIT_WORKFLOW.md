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

**!pip install roboflow

from roboflow import Roboflow
rf = Roboflow(api_key="iRFZHE3A3UJvL9rPh2o1")
project = rf.workspace("quang-dieu-tran").project("pothole-detection-ml2lx-1azyy")
version = project.version(1)
dataset = version.download("yolov8")**
                