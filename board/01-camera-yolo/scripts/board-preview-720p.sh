#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0
pkill -f gst-launch-1.0 2>/dev/null
sleep 3
echo "=== start 720p no-scale preview (10 min, FPS OSD) ==="
nohup timeout 600 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1280,height=720,framerate=30/1 ! mppjpegdec ! fpsdisplaysink video-sink=xvimagesink text-overlay=true sync=false > /tmp/preview2.log 2>&1 &
sleep 4
echo "--- process ---"
ps -ef | grep gst-launch | grep -v grep
echo "--- log ---"
cat /tmp/preview2.log
echo "--- cpu ---"
top -bn1 | head -8
echo DONE