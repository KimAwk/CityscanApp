# CityScan – Thứ tự chạy

Chạy đúng thứ tự 1 → 3, mỗi bước 1 terminal riêng.

## 1. AI service
```
cd ai-service
venv\Scripts\activate
python app.py
```

## 2. Backend
```
cd backend
npm run dev
```

## 3. App
```powershell
cd mobile
cls
flutter run
```

---

**Sau khi `git pull`:** chạy `npm install` (trong `backend`) và `flutter pub get` (trong `mobile`) trước bước 1.

