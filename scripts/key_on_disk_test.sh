#!/system/bin/sh
# Kills the app at the exact moment its first setup ends and checks that the database key is on disk (docs/DECISIONS.md, S1-08).
# ERASES the records of the side app (local.samvahi.dev.test) in every round, never those of the development app.
# Needs a debug build, because it looks inside the app's folder:
#   flutter build apk --debug --flavor dev --android-project-arg=sideApp=test ; adb install the APK
# adb push scripts/key_on_disk_test.sh /data/local/tmp/ ; adb shell sh /data/local/tmp/key_on_disk_test.sh
P=local.samvahi.dev.test; R="run-as $P"
for n in 1 2 3 4 5 6 7 8; do
  am force-stop $P; $R rm -rf files shared_prefs
  am start -n $P/local.samvahi.samvahi.MainActivity >/dev/null
  # Wait up to 30 s for setup to begin, then stop the app the moment it ends.
  $R sh -c 'end=$(($(date +%s)+30)); while [ ! -e files/databases/setup ] && [ ! -e files/databases/slotA ] && [ $(date +%s) -lt $end ]; do :; done; p=$(pidof local.samvahi.dev.test); while [ -e files/databases/setup ]; do :; done; kill -9 $p'
  sleep 0.3; k=$($R grep -c private.set shared_prefs/FlutterSecureStorage.xml 2>/dev/null); s=$($R ls files/databases/slotA 2>/dev/null)
  echo "round $n: database ready ${s:+yes}, key on disk: ${k:-0}"
  if [ -z "$s" ]; then echo "INCONCLUSIVE: stopped before the database was ready"; continue; fi
  [ "$k" = 1 ] || { echo "FAILED: the key is lost"; break; }
done
am start -W -n $P/local.samvahi.samvahi.MainActivity >/dev/null; sleep 1.5; uiautomator dump /sdcard/sv.xml >/dev/null 2>&1; grep -oE 'content-desc="[^"]+"' /sdcard/sv.xml | head -1; rm /sdcard/sv.xml
