#!/usr/bin/env bash
# Runs on the CI runner inside an Android emulator: installs the debug build,
# walks the app, and captures real screenshots from the device.
set -uo pipefail

pkg=com.roidnet.travel.packinglist
out=build/emulator-shots
mkdir -p "$out"

shot() { adb exec-out screencap -p > "$out/$1.png" || true; echo "captured $1"; }
tap() { adb shell input tap "$1" "$2" || true; sleep "${3:-2}"; }

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml "$out/ui-$1.xml" >/dev/null 2>&1 || true
  cp /tmp/ui.xml "$out/ui-$1.xml" 2>/dev/null || true
}

find_node() {
  local pattern="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$pattern" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text.strip() and pat.search(text) and m):
        continue
    x = (int(m.group(1)) + int(m.group(3))) // 2
    y = (int(m.group(2)) + int(m.group(4))) // 2
    print(x, y)
    break
PY
}

wait_node() {
  local pattern="$1" limit="${2:-150}" t=0 coords
  while [ "$t" -lt "$limit" ]; do
    coords=$(find_node "$pattern")
    if [ -n "$coords" ]; then echo "'$pattern' on screen after ${t}s"; return 0; fi
    sleep 3; t=$((t + 3))
  done
  echo "'$pattern' never appeared"; return 1
}

tap_text() {
  local pattern="$1" fx="$2" fy="$3" wait="${4:-3}" coords
  coords=$(find_node "$pattern")
  if [ -n "$coords" ]; then echo "tap '$pattern' at $coords"; adb shell input tap $coords || true
  else echo "no node for '$pattern', tapping $fx,$fy"; adb shell input tap "$fx" "$fy" || true; fi
  sleep "$wait"
}

echo "waiting for device"; adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$s" 0 || true
done
adb shell wm size || true
adb shell am force-stop com.google.android.apps.nexuslauncher || true
adb shell settings put global anr_show_background 0 || true

echo "installing"
adb install -r build/app/outputs/flutter-apk/app-debug.apk

echo "launching"
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 || true
sleep 12

# 1. The template chooser is the first thing a new install shows.
wait_node 'trip|template|Beach' 240
LOC="${CAPTURE_LOCALE:-en}"
if [ "$LOC" = "ar" ]; then
  L_TEMPLATE='رحلة قصيرة إلى مدينة'; L_NEXT='^التالي$'; L_MAKE='جهّز قائمتي'
  L_EDITDEST='تعديل الوجهة'; L_SAVE='^حفظ$'
  L_CASE='حقيبة السفر'; L_DAYBAG='حقيبة اليد'; L_SHARED='الحقيبة المشتركة'
else
  L_TEMPLATE='Short city break'; L_NEXT='^Next$'; L_MAKE='Make my list'
  L_EDITDEST='Edit destination'; L_SAVE='^Save$'
  L_CASE='Suitcase'; L_DAYBAG='Day bag'; L_SHARED='Shared bag'
fi

shot 01-templates; dump_ui 01

# 2. Short city break, then through the travellers step to the trip pass.
tap_text "$L_TEMPLATE" 540 900 5
shot 02-travellers; dump_ui 02
tap_text "$L_NEXT" 540 2232 5
shot 03-conditions; dump_ui 03
# The conditions step ends in "Make my list"; the button sits above the ad
# banner, so it is found by its own text rather than tapped by guesswork.
tap_text "$L_MAKE" 540 2232 6
shot 04-pass-empty; dump_ui 04

# 3. A real destination, typed on the device keyboard.
tap_text "$L_EDITDEST" 300 560 4
dump_ui 04-dialog
adb shell input text "Istanbul" || true
sleep 2
shot 05-dialog-typed
tap_text "$L_SAVE" 800 1500 4
shot 06-pass; dump_ui 06

# 4. Suitcase, with items ticked.
tap_text "$L_CASE" 300 1400 5
shot 07-suitcase; dump_ui 07
for y in 700 830 960; do tap 90 "$y" 2; done
shot 08-suitcase-ticked

# 5. Day bag.
adb shell input keyevent 4 || true; sleep 3
tap_text "$L_DAYBAG" 300 1250 5
shot 09-daybag; dump_ui 09
for y in 700 830 960; do tap 90 "$y" 2; done
shot 10-daybag-ticked

# 6. Shared bag.
adb shell input keyevent 4 || true; sleep 3
tap_text "$L_SHARED" 300 1500 5
shot 11-shared; dump_ui 11
adb shell input keyevent 4 || true; sleep 3

# 7. Return list.
tap_text 'Open return list' 540 1750 5
shot 12-return; dump_ui 12
adb shell input keyevent 4 || true; sleep 3

# 8. One traveller's own list.
tap_text 'Traveller' 600 1100 5
shot 13-traveller; dump_ui 13

ls -la "$out"
