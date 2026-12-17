set -euo pipefail
pkg=com.kirtagapps.maassayaci2
launch() {
  local label="$1"
  adb logcat -c
  adb shell am start -W -n "$pkg/.MainActivity" | tee "evidence/$label-start.txt"
  sleep 6
  adb logcat -d -s AndroidRuntime flutter GoogleMobileAds UserMessagingPlatform ActivityTaskManager > "evidence/$label-logcat.txt"
  adb shell dumpsys activity exit-info "$pkg" > "evidence/$label-exits.txt"
  adb exec-out screencap -p > "evidence/$label.png"
  if ! adb shell pidof "$pkg"; then
    cat "evidence/$label-logcat.txt"
    return 1
  fi
  adb shell uiautomator dump /sdcard/salary-window.xml
  adb pull /sdcard/salary-window.xml "evidence/$label-window.xml"
}
adb install old/app.apk
launch old || true
if [[ -f candidate/app.apk ]]; then
  adb install -r candidate/app.apk
  launch upgrade
  adb uninstall "$pkg"
  adb install candidate/app.apk
  launch clean
fi
