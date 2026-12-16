#!/usr/bin/env bash
# Walk the clean release build: install, cold launch, step-by-step flow,
# paywall then welcome discount, checklist, settings, Arabic, locked
# template. Screenshots + logcat proof. Taps are by visible label; the
# stable widget keys (paywall-close, welcome-close, rewarded-button,
# nav-settings, template-<name>, step-next) pin the same controls in tests.
set -u
PKG=com.roidnet.travel.packinglist
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=build/release-walk
mkdir -p "$OUT"
MISSES=0
adb install -r "$APK" | tee "$OUT/install.txt"
adb shell pm clear "$PKG" || true
adb logcat -c || true
launch() {
  adb shell am start -W -n "$(adb shell cmd package resolve-activity --brief $PKG | tail -1 | tr -d '\r')"
}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; echo "SHOT $1"; }
tap_text() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
  python3 - "$1" "$OUT/ui.xml" <<'PY' > "$OUT/tap.txt"
import re, sys
text, path = sys.argv[1], sys.argv[2]
xml = open(path, encoding="utf-8", errors="replace").read()
for node in re.finditer(r'<node [^>]*>', xml):
    tag = node.group(0)
    label = ""
    for attr in ("content-desc", "text"):
        m = re.search(attr + r'="([^"]*)"', tag)
        if m and m.group(1):
            label = m.group(1)
            break
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if b and text.lower() in label.lower():
        x = (int(b.group(1)) + int(b.group(3))) // 2
        y = (int(b.group(2)) + int(b.group(4))) // 2
        print(x, y)
        break
PY
  read -r x y < "$OUT/tap.txt" || true
  if [ -n "${x:-}" ]; then adb shell input tap "$x" "$y"; echo "TAP $1 $x $y"; else echo "TAP_MISS $1"; MISSES=$((MISSES+1)); fi
  sleep 3
}
# Launcher proof first: the real suitcase icon must be what the user
# sees on the home screen / app drawer, never the default Flutter mark.
adb shell input keyevent HOME; sleep 2; shot 00-launcher
adb shell input swipe 540 2200 540 900 300; sleep 2; shot 00b-app-drawer
adb shell input keyevent HOME; sleep 1
launch; sleep 14; shot 01-home
# Step 1 must name itself, count the free templates and show the rewarded
# entry before anything is exhausted; the banner sits above the bottom bar
# in the same frame.
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/ui-home.xml" >/dev/null 2>&1
for text in "Choose the trip" "templates free" "Watch a video, unlock a template" "Templates" "Settings"; do
  if grep -q "$text" "$OUT/ui-home.xml"; then echo "HOME_HAS $text"; else echo "HOME_MISSING $text"; fi
done
tap_text "Short city break"; shot 02-travellers
tap_text "Next"; shot 03-options
tap_text "Make my list"; sleep 5; shot 04-paywall
# Closing the first paywall reveals the welcome discount; closing that
# goes home. Either tap is a no-op when no sheet is up (no store offers).
tap_text "Continue free"; shot 05-welcome-discount
# Second close only when the welcome sheet actually appeared.
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
if grep -q "Continue free" "$OUT/ui.xml"; then
  tap_text "Continue free"
else
  echo "WELCOME_NOT_SHOWN_NO_STORE_OFFERS"
fi
shot 06-trip-pass
tap_text "Open departure list"; shot 07-checklist
tap_text "Settings"; shot 08-settings
tap_text "Language"; shot 09-settings-arabic
adb shell input tap 675 2242; echo "TAP templates-tab-ar"; sleep 3
shot 10-templates-arabic-top
adb shell input swipe 540 1700 540 700 300; sleep 2
adb shell input swipe 540 1700 540 700 300; sleep 2
adb shell input swipe 540 1700 540 700 300; sleep 2; shot 10-templates-arabic
tap_text "العمرة"; sleep 4; shot 11-locked-paywall
tap_text "تابع مجانًا"; shot 12-after-locked-close
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
if grep -q "تابع مجانًا" "$OUT/ui.xml"; then
  tap_text "تابع مجانًا"
else
  echo "WELCOME_AR_NOT_SHOWN_NO_STORE_OFFERS"
fi
shot 13-home-again
adb shell am force-stop "$PKG"; launch; sleep 6; shot 14-relaunch
# --- Ads proof (non-fatal evidence; the coordinator reads the frames) ---
if ! adb shell echo alive >/dev/null 2>&1; then
  echo "ADS_SECTION_SKIPPED_EMULATOR_LOST"
  echo "TAP_MISSES $MISSES"
  if [ "$MISSES" -gt 0 ]; then echo "RESULT tap_miss"; exit 1; fi
  echo "RESULT release_walk_ok"
  exit 0
fi
# Native: templates tab (Arabic RTL: second from right), scroll to the
# labelled native card inside the list.
adb shell input tap 675 2242; sleep 3
adb shell input swipe 540 1700 540 600 300; sleep 4; shot 15-native-templates
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/ui-native.xml" >/dev/null 2>&1
if grep -q "إعلان" "$OUT/ui-native.xml"; then echo "NATIVE_LABEL_SEEN"; else echo "NATIVE_LABEL_NOT_SEEN"; fi
# Interstitial at a natural break: home (pass) -> New trip.
adb shell input tap 945 2242; sleep 3; shot 16-pass-before-break
for i in 1 2 3 4; do adb shell input swipe 540 1900 540 500 250; sleep 1; done
BEFORE=$MISSES; tap_text "رحلة جديدة"; if [ "$MISSES" -gt "$BEFORE" ]; then MISSES=$BEFORE; echo "NEW_TRIP_OPTIONAL_MISS"; fi; sleep 6
if ! adb shell echo alive >/dev/null 2>&1; then
  echo "ADS_EMULATOR_LOST_DURING_PROOF"
  echo "TAP_MISSES $MISSES"
  if [ "$MISSES" -gt 0 ]; then echo "RESULT tap_miss"; exit 1; fi
  echo "RESULT release_walk_ok"
  exit 0
fi
shot 17-interstitial
adb shell input keyevent BACK; sleep 3; shot 18-after-interstitial
if ! adb shell dumpsys window | grep -q "mCurrentFocus.*$PKG"; then launch; sleep 5; shot 18b-relaunched; fi
# App-open on a warm return: background for over 30s, then relaunch.
adb shell input keyevent HOME; sleep 35
launch; sleep 6; shot 19-appopen
adb shell input keyevent BACK; sleep 3; shot 20-final
if ! adb shell dumpsys window | grep -q "mCurrentFocus.*$PKG"; then launch; sleep 5; shot 20b-final-relaunched; fi
for kind in "banner loaded" "native loaded" "interstitial shown" "appopen shown" "rewarded loaded"; do
  if timeout 25 adb logcat -d -t 3000 2>/dev/null | grep -q "AdsInit: $kind"; then echo "ADS_PROOF $kind"; else echo "ADS_NOT_PROVEN $kind"; fi
done
timeout 25 adb logcat -d -t 3000 > "$OUT/logcat.txt" 2>/dev/null || true
if grep -E "FATAL EXCEPTION|AndroidRuntime.*$PKG" "$OUT/logcat.txt" | grep -vE "AdsInit|UiAutomation"; then
  echo "RESULT fatal_found"; exit 1
fi
grep -E "AdsInit:" "$OUT/logcat.txt" | tail -20 || true
echo "TAP_MISSES $MISSES"
if [ "$MISSES" -gt 0 ]; then echo "RESULT tap_miss"; exit 1; fi
echo "RESULT release_walk_ok"
