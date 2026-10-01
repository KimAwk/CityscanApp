from flask import Flask, request, jsonify
from flask_cors import CORS
from ultralytics import YOLO
import os

app = Flask(__name__)
CORS(app)

model = YOLO('cityscan_model.pt')
print("✅ Model đã sẵn sàng")

@app.route('/', methods=['GET'])
def home():
    return jsonify({'message': 'AI Service CityScan đang chạy'})

@app.route('/predict', methods=['POST'])
def predict():
    try:
        if 'image' not in request.files:
            return jsonify({'error': 'Không có ảnh'}), 400

        file = request.files['image']
        temp_path = 'temp_image.jpg'
        file.save(temp_path)

        results = model(temp_path, conf=0.25)

        detections = []
        for r in results:
            for box in r.boxes:
                cls = int(box.cls[0])
                conf = float(box.conf[0])
                label = model.names[cls]
                detections.append({'label': label, 'confidence': round(conf, 3)})

        if os.path.exists(temp_path):
            os.remove(temp_path)

        return jsonify({'detections': detections, 'count': len(detections)})
    except Exception as e:
        return jsonify({'error': str(e)}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)