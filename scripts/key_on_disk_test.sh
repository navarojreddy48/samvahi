#!/system/bin/sh
# Kills the app at the exact moment its first setup ends and checks that the database key is on disk (docs/DECISIONS.md, S1-08).
# ERASES the development app's records in every round. Needs a debug build, because it looks inside the app's folder.
# adb push scripts/key_on_disk_test.sh /data/local/tmp/ ; adb shell sh /data/local/tmp/key_on_disk_test.sh
P=local.samvahi.dev; R="run-as $P"
for n in 1 2 3 4 5 6 7 8; do
  am force-stop $P; $R rm -rf files shared_prefs
  am start -n $P/local.samvahi.samvahi.MainActivity >/dev/null
  $R sh -c 'i=0; while [ ! -e files/databases/setup ] && [ $i -lt 90000 ]; do i=$((i+1)); done; p=$(pidof local.samvahi.dev); while [ -e files/databases/setup ]; do :; done; kill -9 $p'
  sleep 0.3; k=$($R grep -c private.set shared_prefs/FlutterSecureStorage.xml 2>/dev/null); s=$($R ls files/databases/slotA 2>/dev/null)
  [ "$k" = 1 ] || echo "FAILED: the key is lost"
  echo "round $n: database ready ${s:+yes}, key on disk: ${k:-0}"
  [ "$k" = 1 ] || break
done
am start -W -n $P/local.samvahi.samvahi.MainActivity >/dev/null; sleep 1.5; uiautomator dump /sdcard/sv.xml >/dev/null 2>&1; grep -oE 'content-desc="[^"]+"' /sdcard/sv.xml | head -1; rm /sdcard/sv.xml
