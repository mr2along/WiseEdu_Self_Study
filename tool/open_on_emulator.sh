#!/usr/bin/env bash
# Cài APK lên máy ảo rồi mở app. Báo lỗi nếu app tự thoát.
# Dùng: tool/open_on_emulator.sh <file.apk> <thư mục lưu ảnh và nhật ký> [nhãn nút...]
# Có nhãn nút thì mở app rồi bấm lần lượt từng nút, chụp ảnh sau mỗi lần bấm. Nhãn '<' là nút quay lại,
# nhãn bắt đầu bằng '!' là lệnh chạy trên máy ảo, ví dụ '!input keyevent 26' để tắt màn hình.
set -euo pipefail

apk=$1
out=$2
shift 2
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
# Bỏ lời nhắc toàn màn hình của Android, vì nó che nút cần bấm.
"$adb" shell settings put secure immersive_mode_confirmations confirmed

# Chỉ tính lỗi của app này: dịch vụ Google trên máy ảo thỉnh thoảng cũng tự dừng.
fatal="Gplx *: App dừng|AndroidRuntime: Process: $package|>>> $package"
crashed() {
  local log=$out/logcat-$1.txt
  "$adb" logcat -d >"$log"
  if [ -n "$("$adb" shell pidof "$package" | tr -d '\r' || true)" ] &&
    ! grep -qE "$fatal" "$log"; then
    return 1
  fi
  echo "::error::App tự thoát ở bước $1"
  grep -E -A40 "$fatal" "$log" | head -80 || true
}

# Lần hai kiểm tra app vẫn mở được khi đã có dữ liệu cũ.
for run in 1 2; do
  "$adb" shell am force-stop "$package"
  "$adb" logcat -c
  "$adb" shell am start -W -n "$package/.MainActivity" || true
  sleep 25
  "$adb" exec-out screencap -p >"$out/mo-lan-$run.png"
  if crashed "mo-lan-$run"; then exit 1; fi
  echo "Lần mở $run: app vẫn chạy"
done

step=0
for label in "$@"; do
  step=$((step + 1))
  if [ "$label" = '<' ]; then
    "$adb" shell input keyevent BACK
    sleep 10
    continue
  fi
  if [ "${label:0:1}" = '!' ]; then
    "$adb" shell "${label:1}" || true
    "$adb" exec-out screencap -p >"$out/nut-$step.png"
    if crashed "nut-$step"; then exit 1; fi
    continue
  fi
  # Máy ảo có lúc vẽ chậm, nên tìm lại vài lần trước khi báo lỗi.
  at=
  for _ in 1 2 3 4 5; do
    "$adb" shell uiautomator dump /sdcard/ui.xml >/dev/null || true
    at=$("$adb" exec-out cat /sdcard/ui.xml | python3 -c '
import re, sys, xml.etree.ElementTree as tree
for node in tree.fromstring(sys.stdin.buffer.read()).iter("node"):
    if sys.argv[1] in (node.get("text", "") + node.get("content-desc", "")).split("\n"):
        x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
' "$label" || true)
    [ -n "$at" ] && break
    sleep 10
  done
  if [ -z "$at" ]; then
    echo "::error::Không thấy nút $label"
    "$adb" shell dumpsys window | grep mCurrentFocus || true
    exit 1
  fi
  # shellcheck disable=SC2086
  "$adb" shell input tap $at
  sleep "${TAP_WAIT:-15}"
  "$adb" exec-out screencap -p >"$out/nut-$step.png"
  if crashed "nut-$step"; then exit 1; fi
  echo "Bấm $label: app vẫn chạy"
done
