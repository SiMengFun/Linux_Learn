#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0

echo "=== fps measurement (15s) ==="
timeout 15 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1920,height=1080,framerate=30/1 ! mppjpegdec ! videoscale ! video/x-raw,width=1280,height=720 ! fpsdisplaysink video-sink=xvimagesink text-overlay=false sync=false > /tmp/fps.log 2>&1
echo "RC=$?"
tail -20 /tmp/fps.log

echo "=== start 10-min preview in background ==="
pkill -f 'gst-launch-1.0' 2>/dev/null
sleep 1
nohup timeout 600 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1920,height=1080,framerate=30/1 ! mppjpegdec ! videoscale ! video/x-raw,width=1280,height=720 ! xvimagesink sync=false > /tmp/preview.log 2>&1 &
sleep 3
echo "--- preview process ---"
ps -ef | grep gst-launch | grep -v grep
echo "--- preview log ---"
cat /tmp/preview.log
echo "--- cpu ---"
top -bn1 | head -8
echo DONE