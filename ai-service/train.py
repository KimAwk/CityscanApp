from ultralytics import YOLO

if __name__ == '__main__':
    model = YOLO('yolov8m.pt')

    model.train(
        data='dataset/data.yaml',
        epochs=150,
        imgsz=640,
        batch=8,
        patience=30,
        name='cityscan_v2',
        device=0
    )
    print("✅ Train xong")