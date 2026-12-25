#!/bin/bash
# 在新板子上跑 camera_yolo + kmssink 全屏显示
cd /root/camera_yolo || exit 1
export LD_LIBRARY_PATH=./lib

pkill -9 -f camera_yolo 2>/dev/null
pkill -9 -f 'filesrc location=' 2>/dev/null
sleep 1
rm -f /tmp/video.fifo /tmp/yolo.log /tmp/kms.log

echo "=== stop lightdm ==="
systemctl stop lightdm 2>/dev/null
sleep 2

mkfifo /tmp/video.fifo
setsid nohup gst-launch-1.0 filesrc location=/tmp/video.fifo blocksize=3686400 ! \
  video/x-raw,format=BGRA,width=1280,height=720,framerate=10/1,pixel-aspect-ratio=1/1 ! \
  kmssink sync=false can-scale=true render-rectangle="<0,0,1366,768>" > /tmp/kms.log 2>&1 &
sleep 1

setsid nohup env LD_LIBRARY_PATH=./lib ./camera_yolo model/RK356X/yolov5s-640-640.rknn /dev/video9 --fifo /tmp/video.fifo > /tmp/yolo.log 2>&1 &
sleep 14

echo "=== yolo log ==="
cat /tmp/yolo.log
echo "=== kms log ==="
cat /tmp/kms.log
echo "=== procs ==="
ps -eo pid,comm,pcpu | grep -E 'camera_yolo|gst-launch' | grep -v grep
echo "=== npu ==="
cat /sys/kernel/debug/rknpu/load 2>/dev/null
echo DONE