#!/bin/bash
echo "=== lsusb ==="
lsusb
echo "=== video devices ==="
v4l2-ctl --list-devices 2>/dev/null
echo "=== UVC formats ==="
for d in /dev/video*; do
  name=$(v4l2-ctl -d $d --info 2>/dev/null | grep -m1 'Card type' | cut -d: -f2-)
  case "$name" in
    *rkisp*|"") continue ;;
  esac
  echo "---- $d : $name ----"
  v4l2-ctl -d $d --list-formats-ext 2>/dev/null | head -40
done
echo "=== try capture ==="
# find first UVC capture node (not rkisp)
for d in /dev/video*; do
  card=$(v4l2-ctl -d $d --info 2>/dev/null | grep -m1 'Card type' | cut -d: -f2-)
  case "$card" in
    *rkisp*) continue ;;
    *"") continue ;;
  esac
  echo "using $d ($card)"
  v4l2-ctl -d $d --set-fmt-video=width=1280,height=720,pixelformat=MJPG 2>/dev/null
  v4l2-ctl -d $d --set-fmt-video=width=1280,height=720,pixelformat=YUY2 2>/dev/null
  timeout 10 v4l2-ctl -d $d --stream-mmap --stream-count=1 --stream-to=/tmp/shot.bin 2>&1 | tail -3
  ls -l /tmp/shot.bin 2>/dev/null
  file /tmp/shot.bin 2>/dev/null
  break
done
echo DONE