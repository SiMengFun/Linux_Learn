#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0
pkill -f gst-launch-1.0 2>/dev/null
sleep 3
echo "=== xvimagesink properties ==="
gst-inspect-1.0 xvimagesink 2>/dev/null | grep -iE 'window-width|window-height|force-aspect|handle-events|autopaint|double-buffer' 
echo "=== test A: 720p, no scale, 12s ==="
timeout 12 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1280,height=720,framerate=30/1 ! mppjpegdec ! xvimagesink sync=false > /tmp/gstA.log 2>&1
echo "RC=$?"; tail -6 /tmp/gstA.log
echo "=== test B: 1080p, no scale, xv window size 1366x768, 12s ==="
timeout 12 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1920,height=1080,framerate=30/1 ! mppjpegdec ! xvimagesink sync=false window-width=1366 window-height=768 > /tmp/gstB.log 2>&1
echo "RC=$?"; tail -6 /tmp/gstB.log
echo "=== cpu after tests ==="
top -bn1 | head -5
echo DONE