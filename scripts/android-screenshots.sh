#!/usr/bin/env bash
# Called inside the emulator runner: installs the debug APK and captures each
# screen in each language via the debug-only `uiScreen` launch extra.
set -u
device="$1"
apk=$(ls android-unique-detailing-ops/app/build/outputs/apk/debug/*.apk | head -1)
adb install -r "$apk"
pkg=$(aapt dump badging "$apk" 2>/dev/null | sed -n "s/package: name='\([^']*\)'.*/\1/p")
[ -n "$pkg" ] || pkg=$(adb shell pm list packages | grep -o 'lt.uniquemotorworks[^ ]*' | head -1 | tr -d '\r')
activity=$(adb shell cmd package resolve-activity --brief "$pkg" | tail -1 | tr -d '\r')
echo "package=$pkg activity=$activity"
adb shell pm grant "$pkg" android.permission.POST_NOTIFICATIONS || true
screens="today orders schedule-day schedule-week schedule-month schedule-agenda clients client-detail team studio reports inventory prices neworder senis"
for lang in lt en ru; do
  mkdir -p "/tmp/shots/$device/$lang"
  for s in $screens; do
    adb shell am force-stop "$pkg"
    adb shell am start -W -n "$activity" --es uiScreen "$s" --es lang "$lang" >/dev/null
    sleep 5
    adb exec-out screencap -p > "/tmp/shots/$device/$lang/$s.png"
  done
done
ls -R /tmp/shots | head -50
