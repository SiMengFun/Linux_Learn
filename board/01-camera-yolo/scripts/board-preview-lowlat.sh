#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0
pkill -f gst-launch-1.0 2>/dev/null
sleep 3
echo "=== v4l2src props ==="
gst-inspect-1.0 v4l2src 2>/dev/null | grep -iE 'max-buffers|io-mode|drop-uncached|do-timestamp' 
echo "=== xvimagesink double-buffer default ==="
gst-inspect-1.0 xvimagesink 2>/dev/null | grep -iE 'double-buffer|sync'
echo "=== test C: minimal latency pipeline (12s) ==="
timeout 12 gst-launch-1.0 v4l2src device=/dev/video9 max-buffers=1 ! image/jpeg,width=1280,height=720,framerate=30/1 ! mppjpegdec ! xvimagesink sync=false double-buffer=false > /tmp/gstC.log 2>&1
echo "RC=$?"; tail -5 /tmp/gstC.log
echo "=== test D: h264 camera format (12s) ==="
timeout 12 gst-launch-1.0 v4l2src device=/dev/video9 max-buffers=1 ! video/x-h264,width=1280,height=720,framerate=30/1 ! h264parse ! mppvideodec ! xvimagesink sync=false double-buffer=false > /tmp/gstD.log 2>&1
echo "RC=$?"; tail -8 /tmp/gstD.log
echo DONE