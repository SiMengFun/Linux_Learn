#!/bin/bash
# 软复位 IR 摄像头 USB 设备
DEV=""
for d in /sys/bus/usb/devices/*/idVendor; do
  v=$(cat $d 2>/dev/null)
  p=$(cat $(dirname $d)/idProduct 2>/dev/null)
  if [ "$v" = "1bcf" ] && [ "$p" = "2cc8" ]; then
    DEV=$(basename $(dirname $d)); break
  fi
done
echo "device: $DEV"
if [ -n "$DEV" ] && [ -e /sys/bus/usb/devices/$DEV ]; then
  echo $DEV > /sys/bus/usb/drivers/usb/unbind 2>/dev/null
  sleep 3
  echo $DEV > /sys/bus/usb/drivers/usb/bind 2>/dev/null
  sleep 5
fi
echo "=== 重新枚举后 ==="
lsusb | grep -i 1bcf || echo "NO IR CAMERA"
v4l2-ctl --list-devices 2>/dev/null | grep -A2 -i ir_camera
echo "=== 默认参数连抓 60 帧（不改任何控制）==="
D=/dev/video9
[ -e $D ] || { echo "no /dev/video9"; exit 0; }
timeout 20 v4l2-ctl -d $D --set-fmt-video=width=640,height=480,pixelformat=MJPG --stream-mmap --stream-count=60 --stream-to=/tmp/irdef.bin 2>&1 | tail -3
echo "bin: $(stat -c%s /tmp/irdef.bin 2>/dev/null)"
python3 - <<'EOF'
import os
p='/tmp/irdef.bin'
if os.path.exists(p):
    d=open(p,'rb').read(); fr=[]; i=0
    while True:
        s=d.find(b'\xff\xd8',i); e=d.find(b'\xff\xd9',s)
        if s<0 or e<0: break
        fr.append(d[s:e+2]); i=e+2
    print("frames:", len(fr), "last sizes:", [len(x) for x in fr][-3:])
    if fr:
        open('/tmp/irdef_last.jpg','wb').write(fr[-1])
        open('/tmp/irdef_first.jpg','wb').write(fr[0])
EOF
ls -l /tmp/irdef_last.jpg /tmp/irdef_first.jpg 2>/dev/null
echo "=== dmesg ==="
dmesg 2>/dev/null | tail -5
echo DONE