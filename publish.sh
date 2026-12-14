#!/usr/bin/env bash
set -u
OUT=src/android/app/build/outputs
FILES=()
if [ -f $OUT/apk/release/app-release.apk ]; then cp $OUT/apk/release/app-release.apk CardioLog.apk; FILES+=(CardioLog.apk); fi
if [ -f $OUT/bundle/release/app-release.aab ]; then FILES+=($OUT/bundle/release/app-release.aab); fi
{
  echo "Durum: ${JOB_STATUS:-?}"
  echo '```'
  for f in build.log apk.log; do [ -f $f ] && { echo "== $f (son 80 satir)"; tail -n 80 $f; }; done
  [ -f emu.log ] && { echo '== emulator (acilis denemesi)'; head -c 6000 emu.log; }
  echo '```'
} > notes.md
gh release create "build-${RUN_NUMBER}" "${FILES[@]}" --title "Build ${RUN_NUMBER}" --notes-file notes.md
