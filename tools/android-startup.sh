set -euo pipefail
pkg=com.kirtagapps.maassayaci2
launch() {
  local label="$1"
  adb logcat -c
  adb shell am start -W -n "$pkg/.MainActivity" | tee "evidence/$label-start.txt" || true
  sleep 6
  timeout 20 adb logcat -d -s AndroidRuntime flutter GoogleMobileAds UserMessagingPlatform ActivityTaskManager > "evidence/$label-logcat.txt"
  if ! adb shell pidof "$pkg" || grep -q "FATAL EXCEPTION" "evidence/$label-logcat.txt"; then
    cat "evidence/$label-logcat.txt"
    return 1
  fi
  timeout 15 adb shell dumpsys activity exit-info "$pkg" > "evidence/$label-exits.txt" || true
  timeout 20 adb exec-out screencap -p > "evidence/$label.png"
  timeout 30 adb shell uiautomator dump /sdcard/salary-window.xml
  adb pull /sdcard/salary-window.xml "evidence/$label-window.xml"
  echo "CHECK Android launcher stayed active: $label"
  adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | tail -4 || true
  python3 - "evidence/$label-window.xml" <<'PY'
import sys
import xml.etree.ElementTree as ET
data=ET.parse(sys.argv[1])
print([(n.get("text"),n.get("content-desc"),n.get("package"),n.get("bounds")) for n in data.iter("node") if n.get("text") or n.get("content-desc")][:26])
PY
}
if [[ "${1:-false}" == true ]]; then
  adb shell cmd connectivity airplane-mode enable
  adb shell svc wifi disable
  adb shell svc data disable
  adb shell dumpsys connectivity | grep -E 'Active default network: none|Active default network: null'
  adb install candidate/app.apk
  launch candidate
  exit
fi
adb root
timeout 40 adb wait-for-device
adb shell cmd connectivity airplane-mode enable
adb shell settings put secure accessibility_enabled 1
adb shell wm dismiss-keyguard
pref_dir="/data/user/0/$pkg/shared_prefs"
pref_file="$pref_dir/FlutterSharedPreferences.xml"
block_ad_network() {
  app_uid=$(adb shell stat -c %u "/data/user/0/$pkg" | tr -d '\r')
  [[ "$app_uid" =~ ^[0-9]+$ && "$app_uid" -ge 10000 ]]
  adb shell iptables -I OUTPUT -m owner --uid-owner "$app_uid" -j REJECT
  adb shell ip6tables -I OUTPUT -m owner --uid-owner "$app_uid" -j REJECT
}
adb install old/app.apk
block_ad_network
launch old || true
if [[ -f candidate/app.apk ]]; then
  adb shell am force-stop "$pkg"
  python3 tools/seed_android_prefs.py
  adb push evidence/test-fixture.xml /data/local/tmp/salary-fixture.xml
  adb shell mkdir -p "$pref_dir"
  adb shell cp /data/local/tmp/salary-fixture.xml "$pref_file"
  adb shell chown "$app_uid:$app_uid" "$pref_dir" "$pref_file"
  adb shell chmod 700 "$pref_dir"
  adb shell chmod 600 "$pref_file"
  adb shell restorecon -R "$pref_dir"
  adb install -r candidate/app.apk
  launch upgrade
  python3 tools/device_budget.py upgrade
  adb pull "$pref_file" evidence/upgrade-prefs.xml
  cmp evidence/test-fixture.xml evidence/upgrade-prefs.xml
  echo 'CHECK all synthetic finance preferences survived signed upgrade byte-for-byte'
  adb uninstall "$pkg"
  adb install candidate/app.apk
  block_ad_network
  launch clean
  python3 tools/device_budget.py clean
fi
