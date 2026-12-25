#!/bin/bash
# Chạy trong máy ảo Android do GitHub Actions bật sẵn
APP=com.example.mobile
KQ="$PWD/ket_qua"; mkdir -p "$KQ/anh_integration_test" "$KQ/anh_appium"
export KQ

cap_quyen() {
  for Q in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS CAMERA; do
    adb shell pm grant $APP android.permission.$Q >/dev/null 2>&1
  done
}

adb shell settings put secure location_mode 3
adb shell settings put secure show_ime_with_hard_keyboard 0
# Vị trí giả ở TP.HCM + tự cho phép các quyền, lặp lại suốt lúc chạy
( while true; do adb emu geo fix 106.7009 10.7769 >/dev/null 2>&1; cap_quyen; sleep 1; done ) &
NEN=$!
python mobile/kiem_thu/chup.py > "$KQ/chup.log" 2>&1 &
CHUP=$!

echo "===== 1. Flutter integration_test ====="
cd mobile
timeout 2400 flutter test integration_test/cityscan_test.dart -d emulator-5554 \
  --dart-define=SERVER_URL=$SERVER --dart-define=RELEASE_REPO= \
  --reporter expanded --file-reporter "json:$KQ/integration_test.json" 2>&1 | tee "$KQ/integration_test.log"
MA1=${PIPESTATUS[0]}
cd ..

echo "===== 2. Appium ====="
adb uninstall $APP >/dev/null 2>&1
adb install -g app-kiem-thu.apk
appium --log "$KQ/appium_server.log" --log-level info > /dev/null 2>&1 &
APPIUM=$!
for i in $(seq 30); do curl -sf http://127.0.0.1:4723/status > /dev/null && break; sleep 2; done
timeout 1200 python -m pytest mobile/kiem_thu/appium_test.py -v --junitxml="$KQ/appium.xml" 2>&1 | tee "$KQ/appium.log"
MA2=${PIPESTATUS[0]}

adb logcat -d > "$KQ/android.log" 2>/dev/null
kill $NEN $CHUP $APPIUM 2>/dev/null
echo "integration_test: $MA1, Appium: $MA2 (0 là không có ca nào lỗi)"
[ "$MA1" = 0 ] && [ "$MA2" = 0 ]
