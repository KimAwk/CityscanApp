from roboflow import Roboflow
rf = Roboflow(api_key="iRFZHE3A3UJvL9rPh2o1")
project = rf.workspace("quang-dieu-tran").project("cityscan-dataset")
version = project.version(2)
dataset = version.download("yolov8", location="dataset")
print("✅ Đã tải dataset về thư mục dataset")