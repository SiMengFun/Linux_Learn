#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0
echo "=== test 1: xvimagesink 720p, 6s ==="
timeout 6 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1920,height=1080,framerate=30/1 ! mppjpegdec ! videoscale ! video/x-raw,width=1280,height=720 ! xvimagesink sync=false > /tmp/gst1.log 2>&1
echo "RC=$?"
cat /tmp/gst1.log | tail -15
echo "=== test 2: ximagesink 720p, 6s ==="
timeout 6 gst-launch-1.0 v4l2src device=/dev/video9 ! image/jpeg,width=1920,height=1080,framerate=30/1 ! mppjpegdec ! videoscale ! video/x-raw,width=1280,height=720 ! ximagesink sync=false > /tmp/gst2.log 2>&1
echo "RC=$?"
cat /tmp/gst2.log | tail -15
echo DONE