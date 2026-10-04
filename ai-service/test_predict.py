import json
import sys

import requests

# Cách chạy: python test_predict.py [duong_dan_anh]   (mặc định test.jpg)
anh = sys.argv[1] if len(sys.argv) > 1 else 'test.jpg'

with open(anh, 'rb') as f:
    response = requests.post('http://localhost:5000/predict', files={'image': f})

data = response.json()
if response.status_code != 200:
    print('❌', data.get('error'))
    sys.exit(1)

print(f'Ảnh {anh}: {data["image_size"]["width"]}x{data["image_size"]["height"]}, phát hiện {data["count"]} vật thể')
for label, s in data['summary'].items():
    print(f'  - {label}: {s["count"]} vật thể, diện tích {s["area_ratio"]:.1%}, tin cậy cao nhất {s["max_confidence"]}')
print(json.dumps(data, ensure_ascii=False, indent=2))
