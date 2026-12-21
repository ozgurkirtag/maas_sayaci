#!/usr/bin/env bash
set -euo pipefail
adb shell svc wifi disable
adb shell svc data disable
adb shell cmd connectivity airplane-mode enable
mkdir -p evidence
mkdir -p candidate
mv old.apk old/app.apk
mv new.apk candidate/app.apk
bash tools/android-startup.sh false
