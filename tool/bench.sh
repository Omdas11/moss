set -eu
adb install -g build/app/outputs/flutter-apk/app-release.apk
python - <<'PY'
from PIL import Image
from pathlib import Path
p=Path('/tmp/MossBenchmark')
p.mkdir()
for n in range(10000):
    Image.new('RGB',(640,480),(n%256,n//256,150)).save(p/f'{n}.jpg')
PY
tar -C /tmp -cf - MossBenchmark | adb shell -T 'cd /sdcard/Pictures && tar xf -'
adb shell content call --uri content://media --method scan_volume --arg external_primary || true
for i in $(seq 1 100); do
  count=$(adb shell content query --uri content://media/external/images/media --projection _id | grep -c 'Row:' || true)
  echo "MediaStore count $count"
  if [ "$count" -ge 10000 ]; then break; fi
  if [ "$i" = 3 ]; then adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/MossBenchmark; fi
  sleep 4
done
test "$count" -ge 10000
sleep 8
pkg=com.moss.gallery.v2
for trial in 1 2 3; do
  adb shell am force-stop "$pkg"
  adb logcat -c
  adb shell am start -W -n "$pkg/com.moss.gallery.MainActivity"
  sleep 10
  adb logcat -d | grep -E 'MOSS_|flutter|FATAL EXCEPTION' | tail -40 || true
  adb logcat -d | grep 'MOSS_TIME count=1[0-9]\{4\} '
done
adb logcat -c
adb shell 'for i in 1 2 3 4 5; do input swipe 230 650 230 180 95; sleep 0.6; done'
sleep 3
adb logcat -d | grep MOSS_FRAME > frames.txt
python - <<'PY'
frames=[list(map(int,l.split('MOSS_FRAME ')[-1].split())) for l in open('frames.txt')]
for i,label in enumerate(['build','raster']):
    t=sorted(frame[i] for frame in frames)
    print(label,len(t), 'median us',t[len(t)//2],'p95 us',t[int(.95*len(t))], 'over 16.67ms',sum(x>16667 for x in t))
PY
