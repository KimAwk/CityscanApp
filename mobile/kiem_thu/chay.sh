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

echo "===== 0. Chuẩn bị máy ảo ====="
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure location_mode 3
adb shell settings put secure show_ime_with_hard_keyboard 0
# Tắt các app nặng có sẵn không dùng tới, cho máy ảo đỡ bị đơ
for G in com.google.android.youtube com.google.android.apps.youtube.music com.google.android.googlequicksearchbox \
         com.google.android.apps.wellbeing com.google.android.apps.messaging com.google.android.apps.photos; do
  adb shell pm disable-user --user 0 $G >/dev/null 2>&1
done
# Mở app 1 lần rồi chờ máy ảo ổn định: vừa bật xong Android còn đổi màu giao diện và mở lại app giữa chừng
adb install -g app-kiem-thu.apk
adb shell am start -W -n $APP/.MainActivity
sleep 90
adb shell am force-stop com.google.android.apps.nexuslauncher   # đóng luôn hộp "Pixel Launcher isn't responding"
adb shell am force-stop $APP
adb shell pm clear $APP
adb shell uptime

# Vị trí giả ở TP.HCM + tự cho phép các quyền, lặp lại suốt lúc chạy
( while true; do adb emu geo fix 106.7009 10.7769 >/dev/null 2>&1; cap_quyen; sleep 1; done ) &
NEN=$!
python mobile/kiem_thu/chup.py > "$KQ/chup.log" 2>&1 &
CHUP=$!
sleep 5

echo "===== 1. Appium ====="
appium --log "$KQ/appium_server.log" --log-level info > /dev/null 2>&1 &
APPIUM=$!
for i in $(seq 30); do curl -sf http://127.0.0.1:4723/status > /dev/null && break; sleep 2; done
timeout 900 python -m pytest mobile/kiem_thu/appium_test.py -v --junitxml="$KQ/appium.xml" 2>&1 | tee "$KQ/appium.log"
MA2=${PIPESTATUS[0]}
kill $APPIUM 2>/dev/null
# Appium giữ quyền trợ năng của máy ảo, gỡ ra cho integration_test
adb uninstall io.appium.uiautomator2.server >/dev/null 2>&1
adb uninstall io.appium.uiautomator2.server.test >/dev/null 2>&1

echo "===== 2. Flutter integration_test ====="
cd mobile
for LAN in 1 2; do
  adb uninstall $APP >/dev/null 2>&1
  timeout 900 flutter test integration_test/cityscan_test.dart -d emulator-5554 \
    --dart-define=SERVER_URL=$SERVER --dart-define=RELEASE_REPO= \
    --reporter expanded --file-reporter "json:$KQ/integration_test.json" 2>&1 | tee "$KQ/integration_test_lan$LAN.log"
  MA1=${PIPESTATUS[0]}
  # Chỉ chạy lại khi máy ảo bị treo, chưa ca nào chạy xong. Ca Fail thì giữ nguyên, không chạy lại
  grep '"testDone"' "$KQ/integration_test.json" 2>/dev/null | grep -q '"hidden":false' && break
  echo "Lần $LAN: chưa ca nào chạy xong"
done
cd ..

adb logcat -d > "$KQ/android.log" 2>/dev/null
kill $NEN $CHUP 2>/dev/null
echo "integration_test: $MA1, Appium: $MA2 (0 là không có ca nào lỗi)"
[ "$MA1" = 0 ] && [ "$MA2" = 0 ]
