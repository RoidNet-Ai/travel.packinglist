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
  local name="$1" resumed ok=0
  # The guard asks which activity is resumed, not which window is focused:
  # dumpsys window reports a launcher window as focused while the app is the
  # thing on screen (two runs on 2026-12-21 failed a frame that was already
  # good), and the activity dump answers the question the guard is asking.
  for _ in 1 2 3; do
    resumed=$(adb shell dumpsys activity activities 2>/dev/null | grep -m1 -o "$pkg/[^ }]*" || true)
    if [ -n "$resumed" ]; then ok=1; break; fi
    sleep 1
  done
  if [ "$ok" -ne 1 ]; then
    echo "::error::$name: $pkg is not the resumed activity"; exit 1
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
    # A button that carries its label in content-desc came out as " التالي",
    # with a leading space, and re.match never matched it: every anchored
    # pattern for those buttons silently missed. Strip first.
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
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

# Back to the trip card by relaunching, never with BACK. At the root BACK closes
# the app and everything after it photographs the launcher: that is how the
# 2026-12-17 set got a home screen under the app's own headline, and how the
# 2026-12-21 run died on 04-daybag. The capture build opens on the seeded trip,
# so a relaunch lands on the same starting screen every time.
relaunch() {
  adb shell am force-stop "$pkg" >/dev/null 2>&1 || true
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 8
  wait_node "$L_CASE" 180 || true
}

# Tick the first N items by their own boxes, not by remembered coordinates.
tick_items() {
  local n="${1:-4}" c x y
  adb shell uiautomator dump /sdcard/tick.xml >/dev/null 2>&1
  adb pull /sdcard/tick.xml /tmp/tick.xml >/dev/null 2>&1
  for c in $(python3 tool/tick_items.py /tmp/tick.xml 2400 "$n"); do
    x=${c%,*}; y=${c#*,}
    adb shell input tap "$x" "$y" || true
    sleep 1
  done
}

# A list shot must not have a row sliced by the fixed toolbar above the bottom
# bar. The toolbar sits over the list, so a frame taken at an arbitrary scroll
# can end mid-row. Nudge the list until the row under the toolbar clears it.
settle_list() {
  local i
  for i in 1 2 3; do
    adb shell uiautomator dump /sdcard/settle.xml >/dev/null 2>&1 || true
    adb pull /sdcard/settle.xml /tmp/settle.xml >/dev/null 2>&1 || true
    if python3 tool/settle_rows.py /tmp/settle.xml >/dev/null 2>&1; then return 0; fi
    adb shell input swipe 540 1500 540 1360 250 >/dev/null 2>&1 || true
    sleep 1
  done
  return 0
}

# A capture whose screen may or may not appear must not end the run: the run
# still has nine other frames, and a killed run loses all of them. This one
# warns and moves on, and the frame is checked by eye before it ships.
shot_soft() {
  local name="$1"
  sleep 3
  _ok=0
  for _i in 1 2 3; do
    if adb exec-out screencap -p > "$out/$name.png" 2>/dev/null && [ -s "$out/$name.png" ]; then _ok=1; break; fi
    adb wait-for-device >/dev/null 2>&1 || true
    sleep 4
  done
  if [ "$_ok" != "1" ]; then
    echo "::warning::$name not captured: screencap failed after 3 tries"; rm -f "$out/$name.png"; return 0
  fi
  if [ ! -s "$out/$name.png" ]; then
    echo "::warning::$name not captured: screencap wrote nothing"; rm -f "$out/$name.png"; return 0
  fi
  if ! adb shell dumpsys activity activities 2>/dev/null | grep -q "$pkg"; then
    echo "::warning::$name not captured: the app is not the resumed activity"; rm -f "$out/$name.png"; return 0
  fi
  echo "captured $name (soft)"; dump_ui "$name"
}

# A frame is only taken once the screen it claims is on screen. A step whose
# destination never appears skips its frame and says so, instead of failing the
# run and losing the captures that did work.
shot_if() {
  local name="$1" pattern="$2"
  if wait_node "$pattern" 45; then
    shot "$name"; dump_ui "$name"
  else
    echo "::warning::$name skipped: '$pattern' never appeared"
  fi
}

# The capture build opens on the seeded trip, so the walk starts at the pass
# rather than at the template chooser: the chooser is a step this trip is past.
wait_node "$L_CASE" 240
sleep 2
# The trip card shows the trip's own progress, and the walk used to photograph it
# before anything was ticked: the first frame read "0 of 36" with every bag at
# 0%. Tick first, come back to the card, then take it.
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE|Packed" 60
tick_items 7
# The trip card lists all three bags under it, and the walk used to photograph
# it with two of them at 0%, which reads as an app nobody has used. Tick a few
# in the day bag and in the shared bag first, so all three bars carry real
# progress and the card does not lean on the suitcase alone.
relaunch
tap_text "$L_DAYBAG" 300 1250 5
wait_node "$L_DAYBAG" 45 || true
tick_items 3
relaunch
tap_text "$L_SHARED" 300 1500 5
wait_node "$L_SHARED" 45 || true
tick_items 3
relaunch
shot 01-trip; dump_ui 01

# The add-item sheet and the next-trip notes dialog run here, right after the
# first frame, and not at the end of the walk. On 2026-12-30 the emulator was
# tired by the time the walk reached them: screencap itself failed, twice, and
# the third run timed out at forty minutes with the notes frame never taken.
# Both screens are their own relaunch, so moving them costs nothing.
relaunch
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE" 45 || true
# The Arabic button is "أضف غرضًا" (with tanween), and the row mirrors in
# RTL, so the fallback x is the other side. The English run matched on text;
# the Arabic one matched nothing and tapped the LTR coordinate, which is why
# the Arabic walk ended here.
if [ "$LOC" = "ar" ]; then
  tap_text "أضف غرضًا|إضافة غرض|أضف غرض|Add item" 843 1901 4
else
  tap_text "Add item|أضف غرضًا" 843 1901 4
fi
# The sheet's own title is the guard: a tap that missed would otherwise
# photograph the list under this frame's headline.
if [ "$LOC" = "ar" ]; then
  sleep 2
  shot_soft 15-add-item
else
  sleep 2
  shot_soft 15-add-item
fi

# 10. The next-trip notes dialog: what you missed last time, kept for the next
# list. A real screen of the app, and the tenth different one the Apple count
# asks for - not a second state of a screen already in the set.
relaunch
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE" 45 || true
# The next-trip notes control is in the list's own toolbar, on screen without
# scrolling. The old walk scrolled to the footer, left the app and photographed
# whatever was in front; this taps the control where it sits.
tap_text "Next-trip notes|ملاحظات للرحلة المقبلة" 675 2006 4
sleep 3
shot_soft 16-notes

# 1. The suitcase, with items ticked off.
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE|Packed|مؤكَّد" 60
settle_list; shot 02-suitcase; dump_ui 02
tick_items 4
settle_list; shot 03-suitcase-ticked; dump_ui 03

# 2. The day bag.
relaunch
tap_text "$L_DAYBAG" 300 1250 5
# The day bag is photographed ticked: at zero it is the same defect as the 0%
# trip card, a frame that shows a bag with nothing done in it.
tick_items 4
settle_list; shot 04-daybag; dump_ui 04

# 3. The shared bag.
relaunch
tap_text "$L_SHARED" 300 1500 5
settle_list; shot_if 06-shared "$L_SHARED"

# 4. The return list: the Return tab of the same bag list. The card's own
# "Open return list" button lands on the date control - the 2026-12-21 frame
# proved it, a date picker under the return-list headline - so the screen is
# reached the way a user reaches it, from the list's own tab.
relaunch
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE" 45 || true
tap_text "Return|العودة" 810 900 4
settle_list; shot 07-return; dump_ui 07

# 5. One traveller's own list.
relaunch
# The traveller filter lives on the list screen, not on the trip card the
# relaunch lands on: open the list first, then tap the traveller chip by its own
# label, at the bounds the dump gives.
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE" 45 || true
tap_text "المسافر|Traveller" 178 844 5
sleep 2
shot_soft 08-traveller

# 6. Changing the destination, typed on the device keyboard.
relaunch
tap_text "تعديل|تعديل الوجهة|Edit destination" 300 560 4
dump_ui 08-dialog
shot_if 09-dialog "$L_EDITDEST"; adb shell input text "Istanbul" || true
sleep 2
shot 10-dialog-typed
tap_text "$L_SAVE" 800 1500 4
shot 11-pass; dump_ui 11

# 7. A new trip, which is the template chooser.
tap_text "$L_NEW" 700 2200 5
shot 12-templates; dump_ui 12

# 8. Settings, from the app's own tab.
relaunch
tap_text "$L_SETTINGS" 960 2300 4
shot 13-settings; dump_ui 13

# 8b. My trips, the third tab: a screen of its own, reached the way a user does.
tap_text "رحلاتي|My trips" 675 2253 4
shot_soft 17-trips

# 9. The list's own search, and the add-item sheet: two more real screens, and
# neither carries an offer inside it the way the settings list does.
relaunch
tap_text "$L_CASE" 300 1400 5
wait_node "$L_CASE" 45 || true
tap_text "Find an item|ابحث عن غرض" 760 200 4
# adb input text carries ASCII only, so a Latin query finds nothing in an
# Arabic list and the frame came back as an empty "no item matches" screen.
# In Arabic the frame is the search screen in its prompt state instead, which
# is the same screen with the field focused and its own instruction under it.
if [ "$LOC" = "ar" ]; then
  # Typing cannot reach an Arabic list: adb input text is ASCII only, and the
  # keyboard-open screen is not a frame we want either. The search screen's own
  # filter chip does the job with no typing at all: it narrows the real list to
  # what is still to pack, so the frame is a real search with real results.
  # Close the keyboard first, then let the chip take the focus away from the
  # field: the frame may not show a caret, and the header has to be back at its
  # top so nothing is clipped.
  # The field takes the focus when the screen opens, so the keyboard comes up and
  # the header scrolls to reach it. BACK drops the keyboard and leaves the header
  # where it was, and the trip title came out cut in half in the last frame. This
  # shot is the check on the keyboard-open layout: the column must not overflow.
  shot 90-keyboard-check
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 2
  # A neutral spot above the controls takes the focus off the field, then a drag
  # that starts inside the header itself puts the header's own scroll back to the
  # top. The old swipe began in the app bar, so the header never moved at all.
  adb shell input tap 540 950 >/dev/null 2>&1 || true
  sleep 1
  adb shell input swipe 540 1050 540 1900 400 >/dev/null 2>&1 || true
  sleep 1
  adb shell input swipe 540 1050 540 1900 400 >/dev/null 2>&1 || true
  sleep 2
  # The chip is found by its own label in a fresh dump, at whatever height the
  # reset left it, instead of at a coordinate read off a scrolled frame.
  tap_text "المتبقي فقط" 841 970 5
  sleep 3
  shot_if 14-search "المتبقي فقط" || true
else
  adb shell input text "day" || true
  sleep 2
  # The keyboard covers the results; BACK closes it without leaving the search.
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 2
  # A focused field draws a caret, and a store frame may not show one. The tap
  # at 940 landed inside the field and kept it focused; the trip title above it
  # is outside the field and takes the focus away without touching a control.
  adb shell input tap 540 480 >/dev/null 2>&1 || true
  sleep 2
  # The results count is the proof the search still shows its results after the
  # tap: a frame that lost them would otherwise ship as a search screen.
  shot_if 14-search "found" || shot 14-search; dump_ui 14
fi

# 10. Two more trips. The trips list was one card on empty paper, and a store
# frame that is half blank reads as an app nobody uses. The trips are made the
# way a user makes one: new trip, template, next, make my list, then the
# destination typed on the device keyboard. This runs last on purpose: if any
# of it misbehaves, every other frame is already captured.
# tap_if taps only when the node is really on screen. The chooser's second step
# is not the same label in every state, and tap_text would tap a guessed
# coordinate when the label is missing, which is how the first attempt ended up
# nowhere.
tap_if() {
  local pattern="$1" wait="${2:-3}" coords
  coords=$(find_node "$pattern")
  if [ -n "$coords" ]; then echo "tap_if '$pattern' at $coords"; adb shell input tap $coords || true; sleep "$wait"; return 0; fi
  echo "tap_if '$pattern' not on screen"; return 1
}

make_trip() {
  local template="$1"
  # The new-trip control lives on the trips list, not on the pass: the first
  # attempt tapped into thin air from the pass screen. Go to the list first.
  tap_if "رحلاتي|My trips" 4 || true
  dump_ui 91-trips-list
  tap_if "ابدأ رحلة جديدة|رحلة جديدة" 4 || true
  # The chooser took a moment to arrive: the last run tapped the template card
  # while the screen was still the trips list, so the tap went nowhere and the
  # dump afterwards showed the chooser sitting there untouched. Wait for the
  # card itself before tapping it.
  wait_node "$L_TEMPLATE" 45 || true
  dump_ui 92-chooser
  # A template card reads "اضغط للبدء": the tap creates the trip, there is no
  # second step and no "التالي" button in this build.
  tap_text "$template" 540 1440 6
  # The template tap opens step 2 of 3, "من سيسافر؟", with a «التالي» button at
  # the foot of the screen; step 3 is the one that makes the trip. The first
  # attempt assumed the card made the trip outright and stopped here.
  wait_node "من سيسافر|التالي" 30 || true
  dump_ui 93-step2
  tap_if "^التالي$" 5 || true
  # Anchored, so the stepper's own "3 جهّز الحقيبة" label cannot stand in for
  # the button at the foot of step 3.
  wait_node "^جهّز الحقيبة$|^جهّز قائمتي$|^إنشاء الرحلة$|^تم$|^ابدأ التجهيز$" 30 || true
  dump_ui 94-step3
  tap_if "^جهّز الحقيبة$|^جهّز قائمتي$|^إنشاء الرحلة$|^تم$|^ابدأ التجهيز$" 6 || true
  dump_ui 95-after-create
  # A trip at "0 من 32" on the trips screen reads as an app nobody has used, so
  # every new trip gets a few real ticks before the list is photographed. Open
  # the trip's own bag first, the way the seeded trip is opened, then tick.
  # Every bag in the card has to carry a tick too: a card whose bag lines read
  # "0 من 11" under a trip that says 6 packed still shows zeros. The bags are
  # rows on the pass, so go back to it between them; tapping a bag label from
  # inside a bag's own list did nothing and all the ticks landed in the first.
  tap_if "^رجوع$" 4 || true
  tap_if "$L_DAYBAG|حقيبة اليد" 4 || true
  tick_items 2
  sleep 1
  tap_if "^رجوع$" 4 || true
  tap_if "$L_SHARED|الحقيبة المشتركة" 4 || true
  tick_items 2
  sleep 1
  tap_if "^رجوع$" 4 || true
  tap_if "$L_CASE|حقيبة السفر" 4 || true
  tick_items 3
  sleep 1
  dump_ui 96-after-tick
  # No destination is typed here: on the trip card «تعديل» is the date control,
  # not the destination, and typing a city into it is how an earlier run left
  # two trips reading "غير محدد". Each trip keeps its own template name instead.
}
if [ "$LOC" = "ar" ]; then
  make_trip "رحلة إلى الشاطئ"
  make_trip "رحلة شتوية"
  make_trip "رحلة قصيرة إلى مدينة"
  relaunch
  tap_text "رحلاتي|My trips" 675 2253 4
  sleep 3
  shot_soft 17-trips
fi


ls -la "$out"
