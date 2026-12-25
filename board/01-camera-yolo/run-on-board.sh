#!/bin/bash
# 启动 摄像头 -> YOLO -> eDP 全屏显示
# 前提：lightdm 已停（systemctl stop lightdm），摄像头已插好（Webcam 模式）
cd /root/camera_yolo || exit 1
export LD_LIBRARY_PATH=./lib

FIFO=/tmp/video.fifo
# 帧尺寸 = 摄像头输出尺寸（程序按摄像头实际尺寸写 FIFO）
W=1280
H=720
MODEL=model/RK356X/yolov5s-640-640.rknn
DEV=${1:-/dev/video9}

pkill -f 'filesrc location=' 2>/dev/null
rm -f "$FIFO"
mkfifo "$FIFO"

echo "=== start display pipeline ==="
gst-launch-1.0 filesrc location="$FIFO" blocksize=$((W*H*4)) ! \
  video/x-raw,format=BGRA,width=$W,height=$H,framerate=10/1,pixel-aspect-ratio=1/1 ! \
  kmssink sync=false can-scale=true render-rectangle="<0,0,1366,768>" > /tmp/kms-display.log 2>&1 &
GST_PID=$!
sleep 1

echo "=== start camera_yolo ==="
stdbuf -oL -eL ./camera_yolo "$MODEL" "$DEV" --fifo "$FIFO"
RC=$?
echo "camera_yolo exited RC=$RC"

kill $GST_PID 2>/dev/null
wait $GST_PID 2>/dev/null
echo "=== display pipeline log ==="
cat /tmp/kms-display.log
exit $RC