#!/usr/bin/env bash
APK=src/android/app/build/outputs/apk/release/app-release.apk
adb install -r "$APK" > emu_install.txt 2>&1
adb logcat -c
adb shell monkey -p com.cardiolog.tracker -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 30
adb logcat -d > emu_full.log 2>&1
{ echo "pid: $(adb shell pidof com.cardiolog.tracker)"; cat emu_install.txt; } > emu.log
grep -n -E "FATAL EXCEPTION|E AndroidRuntime|Fatal signal|SIGABRT|SIGSEGV|UnsatisfiedLink|ReactNativeJS|Caused by|java\.lang|DEBUG +:|Process: com.cardiolog|died|crash" emu_full.log | grep -v -E "WindowManager|ActivityTaskManager|AsyncOperation|Autofill" | cut -c1-260 | head -70 >> emu.log
