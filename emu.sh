#!/usr/bin/env bash
APK=src/android/app/build/outputs/apk/release/app-release.apk
adb install -r "$APK" > emu_install.txt 2>&1
adb logcat -c
adb shell monkey -p com.cardiolog.tracker -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 30
adb logcat -d > emu_full.log 2>&1
{ echo "pid: $(adb shell pidof com.cardiolog.tracker)"; cat emu_install.txt; } > emu.log
grep -n -i -E "FATAL|AndroidRuntime|UnsatisfiedLink|Exception|ReactNativeJS|libc.*Fatal|cardiolog" emu_full.log | head -80 >> emu.log
