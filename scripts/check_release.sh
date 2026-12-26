#!/usr/bin/env bash
# Checks a built release APK for faults that only a release build can have. Run from the project folder, after:
#   flutter build apk --release --flavor dev --target-platform android-arm64     (FLAVOR=prod checks the public one)
flavor=${FLAVOR:-dev}
apk=${APK:-build/app/outputs/flutter-apk/app-$flavor-release.apk}
if [ "$flavor" = prod ]; then id=io.github.navarojreddy48.samvahi; else id=local.samvahi.dev; fi
tools=$(ls -d "${ANDROID_HOME:?set ANDROID_HOME}"/build-tools/* | tail -1)
fail=0
check() { if [ "$2" = yes ]; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }
has() { grep -q -- "$1" <<<"$2" && echo yes || echo no; }
lacks() { grep -q -- "$1" <<<"$2" && echo no || echo yes; }
info=$("$tools/aapt.exe" dump badging "$apk")
manifest=$("$tools/aapt.exe" dump xmltree "$apk" AndroidManifest.xml)
resources=$("$tools/aapt.exe" dump resources "$apk")
files=$("$tools/aapt.exe" list "$apk")
check "application ID is $id" "$(has "package: name='$id' " "$info")"
check "notification icon survived resource shrinking" "$(has 'drawable/ic_notification:' "$resources")"
if [ "$flavor" = prod ]; then check "not signed with the debug key" "$(lacks 'CN=Android Debug' "$("$tools/apksigner.bat" verify --print-certs "$apk" 2>/dev/null)")"; fi
check "not debuggable" "$(lacks 'application-debuggable' "$info")"
check "Android backup is off" "$(has 'allowBackup.*=(type 0x12)0x0' "$manifest")"
check "SQLCipher library is packaged" "$(has 'libsqlcipher' "$files")"
exit $fail
