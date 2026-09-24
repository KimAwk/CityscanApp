from ultralytics import YOLO

# Tải model YOLOv8 nano (nhẹ, để test hệ thống chạy)
model = YOLO('yolov8n.pt')
print("✅ Đã tải model YOLOv8n")