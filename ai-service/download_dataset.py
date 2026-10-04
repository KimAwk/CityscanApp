import os
from pathlib import Path

from roboflow import Roboflow


# API key KHÔNG được viết thẳng trong code (code nằm trên GitHub)
# Đặt key vào file ai-service/.env (đã có trong .gitignore), một dòng:
#   ROBOFLOW_API_KEY=key_cua_ban
def doc_api_key():
    key = os.environ.get('ROBOFLOW_API_KEY')
    if key:
        return key

    env_file = Path(__file__).with_name('.env')
    if env_file.exists():
        for line in env_file.read_text(encoding='utf-8').splitlines():
            line = line.strip()
            if line.startswith('ROBOFLOW_API_KEY='):
                return line.split('=', 1)[1].strip().strip('"\'')

    raise SystemExit(
        '❌ Thiếu ROBOFLOW_API_KEY. Tạo file ai-service/.env với dòng:\n'
        '   ROBOFLOW_API_KEY=key_cua_ban'
    )


rf = Roboflow(api_key=doc_api_key())
project = rf.workspace("quang-dieu-tran").project("cityscan-dataset")
version = project.version(2)
dataset = version.download("yolov8", location="dataset")
print("✅ Đã tải dataset về thư mục dataset")
