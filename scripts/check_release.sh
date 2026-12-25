#!/usr/bin/env bash
# Checks a built development release APK for faults that only a release build can have. Run from the project folder, after:
#   flutter build apk --release --flavor dev --target-platform android-arm64
# With --prod-too it also proves that the production build is still refused (takes about a minute longer).
apk=${APK:-build/app/outputs/flutter-apk/app-dev-release.apk}
tools=$(ls -d "${ANDROID_HOME:?set ANDROID_HOME}"/build-tools/* | tail -1)
fail=0
check() { if [ "$2" = yes ]; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }
has() { grep -q -- "$1" <<<"$2" && echo yes || echo no; }
lacks() { grep -q -- "$1" <<<"$2" && echo no || echo yes; }
info=$("$tools/aapt.exe" dump badging "$apk")
manifest=$("$tools/aapt.exe" dump xmltree "$apk" AndroidManifest.xml)
resources=$("$tools/aapt.exe" dump resources "$apk")
files=$("$tools/aapt.exe" list "$apk")
check "application ID is local.samvahi.dev, not a side app or production" "$(has "package: name='local.samvahi.dev' " "$info")"
check "notification icon survived resource shrinking" "$(has 'drawable/ic_notification:' "$resources")"
check "no internet permission" "$(lacks 'android.permission.INTERNET' "$info")"
check "not debuggable" "$(lacks 'application-debuggable' "$info")"
check "Android backup is off" "$(has 'allowBackup.*=(type 0x12)0x0' "$manifest")"
check "SQLCipher library is packaged" "$(has 'libsqlcipher' "$files")"
if [ "$1" = --prod-too ]; then
  out=$(flutter build apk --release --flavor prod --target-platform android-arm64 2>&1)
  check "production build is refused" "$(has 'The prod build is blocked' "$out")"
fi
exit $fail
