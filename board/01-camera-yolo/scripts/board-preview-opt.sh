#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=/var/run/lightdm/root/:0
pkill -f gst-launch-1.0 2>/dev/null
sleep 1
echo "=== RGA / rockchip gst elements ==="
gst-inspect-1.0 2>/dev/null | grep -iE 'rga|rockchip' | head -20
echo "=== Xv adapters/formats ==="
timeout 5 xdpyinfo -ext Xv 2>/dev/null | grep -iE 'XvExtension|number of adaptors|type:|depth:|visual|name of' | head -30
echo "=== 720p direct test (10s, no scale) ==="
timeout 10 gst-launch-1.0 -v v4l2src device=/dev/video9 ! image/jpeg,width=1280,height=720,framerate=30/1 ! mppjpegdec ! fpsdisplaysink video-sink=xvimagesink text-overlay=false sync=false 2>&1 | grep -iE 'last-message|fps|ERROR|WARNING' | tail -12
echo "=== cpu during? ==="
top -bn1 | head -6
echo DONE