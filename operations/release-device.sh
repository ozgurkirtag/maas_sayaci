#!/usr/bin/env bash
set -euo pipefail
export PATH="$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
mkdir -p evidence
export ANDROID_USER_HOME="$HOME/.android" ANDROID_AVD_HOME="$HOME/.android/avd" ANDROID_EMULATOR_HOME="$HOME/.android"
mkdir -p "$ANDROID_AVD_HOME"
sudo chmod 666 /dev/kvm
img='system-images;android-34;default;x86_64'
sdkmanager "emulator" "$img" > /tmp/sdk.log || { tail /tmp/sdk.log; exit 1; }
echo no | avdmanager create avd -n mo -k "$img" -d pixel_5 --force
if [[ ! -f "$ANDROID_AVD_HOME/mo.ini" ]]; then
  src=$(find "$HOME" -name mo.ini -print -quit)
  if [[ -n "$src" ]]; then cp "$src" "$ANDROID_AVD_HOME/mo.ini"; else find "$HOME" -name mo.avd; exit 1; fi
fi
emulator -list-avds
set -x
emulator @mo -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot -camera-back none -camera-front none > /tmp/emu.log 2>&1 &
emu=$!
trap 'adb emu kill || true' EXIT
for i in {1..120}; do
  kill -0 "$emu" || { tail -20 /tmp/emu.log; exit 1; }
  if [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; then break; fi
  sleep 3
done
adb root
adb wait-for-device
adb shell input keyevent 82
adb shell svc wifi disable
adb shell svc data disable
adb shell cmd connectivity airplane-mode enable
sleep 3
adb shell cmd connectivity airplane-mode | grep enabled
mkdir -p candidate
mv old.apk old/app.apk
mv new.apk candidate/app.apk
bash tools/android-startup.sh false
