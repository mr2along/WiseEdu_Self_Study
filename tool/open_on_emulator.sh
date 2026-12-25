#!/usr/bin/env bash
# Cài APK lên máy ảo rồi mở app. Báo lỗi nếu app tự thoát.
# Dùng: tool/open_on_emulator.sh <file.apk> <thư mục lưu ảnh và nhật ký>
set -euo pipefail

apk=$1
out=$2
package=vn.wiseedu.gplx_tuhoc
image='system-images;android-37.0;google_apis;x86_64'
sdk=${ANDROID_HOME:?}
tools=$sdk/cmdline-tools/latest/bin
adb=$sdk/platform-tools/adb
mkdir -p "$out"
# avdmanager và emulator mặc định tìm máy ảo ở hai nơi khác nhau.
export ANDROID_AVD_HOME=${ANDROID_AVD_HOME:-$HOME/.android/avd}
mkdir -p "$ANDROID_AVD_HOME"

"$tools/sdkmanager" --install platform-tools emulator "$image" >/dev/null < <(yes || true)
echo no | "$tools/avdmanager" create avd --force --name smoke --package "$image" --device pixel_6 >/dev/null
"$sdk/emulator/emulator" -avd smoke -no-window -no-audio -no-boot-anim -no-snapshot \
  -gpu swiftshader_indirect -memory 4096 >"$out/emulator.log" 2>&1 &
emulator=$!
trap '"$adb" emu kill >/dev/null 2>&1 || true; wait "$emulator" 2>/dev/null || true' EXIT

deadline=$((SECONDS + ${BOOT_TIMEOUT:-420}))
until [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
  if ! kill -0 "$emulator" 2>/dev/null || [ $SECONDS -gt $deadline ]; then
    echo '::error::Máy ảo không khởi động được'
    tail -40 "$out/emulator.log"
    exit 1
  fi
  sleep 3
done
"$adb" shell getprop ro.build.version.release
"$adb" install "$apk"

failed=0
# Lần hai kiểm tra app vẫn mở được khi đã có dữ liệu cũ.
for run in 1 2; do
  "$adb" logcat -c
  "$adb" shell am start -W -n "$package/.MainActivity" || true
  sleep 25
  "$adb" exec-out screencap -p >"$out/mo-lan-$run.png"
  "$adb" logcat -d >"$out/logcat-$run.txt"
  pid=$("$adb" shell pidof "$package" | tr -d '\r' || true)
  if [ -z "$pid" ] || grep -qE "Gplx *: App dừng|FATAL EXCEPTION|Fatal signal" "$out/logcat-$run.txt"; then
    echo "::error::App tự thoát ở lần mở $run"
    grep -E -A40 "Gplx *: App dừng|FATAL EXCEPTION|Fatal signal" "$out/logcat-$run.txt" | head -80 || true
    failed=1
    break
  fi
  echo "Lần mở $run: app vẫn chạy (pid $pid)"
  "$adb" shell am force-stop "$package"
done
exit $failed
