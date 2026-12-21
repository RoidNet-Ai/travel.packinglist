#!/usr/bin/env bash
# Runs on the CI runner inside an Android emulator: installs the debug build,
# walks the app, and captures real screenshots from the device.
set -uo pipefail

pkg=com.roidnet.travel.packinglist
out=build/emulator-shots
mkdir -p "$out"

# A capture only counts if the app is in front. The walk used to swallow every
# adb failure with `|| true`, so a step that left the app produced home-screen
# frames and the run still went green: on 2026-12-17 the en run uploaded three
# real screens and nine launcher shots. A bad capture now fails the run.
shot() {
  local name="$1" focus ok=0
  # Focus is read first and retried: the dump runs a beat after a tap, and a
  # single read can land mid-transition and name the launcher while the app is
  # the window on screen. The run on 2026-12-21 failed its first frame that way
  # with a perfectly good app screen already captured. Four reads over three
  # seconds settle it, and a frame is still only taken once the app is front.
  for _ in 1 2 3 4; do
    focus=$(adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true)
    if [ -z "$focus" ] || echo "$focus" | grep -q "$pkg"; then ok=1; break; fi
    sleep 1
  done
  if [ "$ok" -ne 1 ]; then
    echo "::error::$name: the app is not the focused window: $focus"; exit 1
  fi
  if ! adb exec-out screencap -p > "$out/$name.png"; then
    echo "::error::screencap failed for $name"; exit 1
  fi
  echo "captured $name"
}
tap() {
  if ! adb shell input tap "$1" "$2"; then
    echo "::error::tap $1,$2 failed"; exit 1
  fi
  sleep "${3:-2}"
}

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
  L_RETURN='قائمة العودة'; L_NEW='رحلة جديدة'; L_SETTINGS='الإعدادات'
  L_TRAVELLER='مسافر'
else
  L_TEMPLATE='Short city break'; L_NEXT='^Next$'; L_MAKE='Make my list'
  L_EDITDEST='Edit destination'; L_SAVE='^Save$'
  L_CASE='Suitcase'; L_DAYBAG='Day bag'; L_SHARED='Shared bag'
  L_RETURN='Open return list'; L_NEW='New trip'; L_SETTINGS='Settings'
  L_TRAVELLER='Traveller'
fi

# The app's own back arrow, not the system key: a keyevent on a pushed route
# that has already popped closes the app, and the rest of the walk then
# photographs the launcher.
goback() {
  local coords
  coords=$(find_node '^Back$|رجوع')
  if [ -n "$coords" ]; then echo "back at $coords"; adb shell input tap $coords || true
  else echo "no back arrow, keyevent 4"; adb shell input keyevent 4 || true; fi
  sleep "${1:-3}"
}

# The capture build opens on the seeded trip, so the walk starts at the pass
# rather than at the template chooser: the chooser is a step this trip is past.
wait_node "$L_CASE" 240
sleep 2
shot 01-trip; dump_ui 01

# 1. The suitcase, with items ticked off.
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE|Packed|مؤكَّد" 60
shot 02-suitcase; dump_ui 02
for y in 700 830 960 1090; do tap 90 "$y" 2; done
shot 03-suitcase-ticked; dump_ui 03

# 2. The day bag.
goback 3
tap_text "$L_DAYBAG" 300 1250 5
shot 04-daybag; dump_ui 04
for y in 700 830 960; do tap 90 "$y" 2; done
shot 05-daybag-ticked

# 3. The shared bag.
goback 3
tap_text "$L_SHARED" 300 1500 5
shot 06-shared; dump_ui 06

# 4. The return list.
goback 3
tap_text "$L_RETURN" 540 1750 5
shot 07-return; dump_ui 07

# 5. One traveller's own list.
goback 3
tap_text "$L_TRAVELLER" 600 1100 5
shot 08-traveller; dump_ui 08

# 6. Changing the destination, typed on the device keyboard.
goback 3
tap_text "$L_EDITDEST" 300 560 4
dump_ui 08-dialog
shot 09-dialog; adb shell input text "Istanbul" || true
sleep 2
shot 10-dialog-typed
tap_text "$L_SAVE" 800 1500 4
shot 11-pass; dump_ui 11

# 7. A new trip, which is the template chooser.
tap_text "$L_NEW" 700 2200 5
shot 12-templates; dump_ui 12

ls -la "$out"
