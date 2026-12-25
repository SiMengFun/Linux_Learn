#!/bin/bash
D=/dev/video9
# 1) 自动曝光收敛：连续抓 40 帧，取最后一帧
v4l2-ctl -d $D --set-ctrl=exposure_auto_priority=0 2>/dev/null
v4l2-ctl -d $D --set-ctrl=exposure_auto=3 2>/dev/null
v4l2-ctl -d $D --set-ctrl=brightness=0 2>/dev/null
v4l2-ctl -d $D --set-ctrl=gain=0 2>/dev/null
sleep 1
timeout 15 v4l2-ctl -d $D --set-fmt-video=width=640,height=480,pixelformat=MJPG --stream-mmap --stream-count=40 --stream-to=/tmp/auto40.bin 2>/dev/null
echo "auto40 bin: $(stat -c%s /tmp/auto40.bin 2>/dev/null)"

# 2) 最大手动曝光
v4l2-ctl -d $D --set-ctrl=exposure_auto=1 2>/dev/null
v4l2-ctl -d $D --set-ctrl=exposure_absolute=10000 2>/dev/null
v4l2-ctl -d $D --set-ctrl=gain=3 2>/dev/null
v4l2-ctl -d $D --set-ctrl=brightness=64 2>/dev/null
sleep 1
timeout 15 v4l2-ctl -d $D --set-fmt-video=width=640,height=480,pixelformat=MJPG --stream-mmap --stream-count=10 --stream-to=/tmp/max.bin 2>/dev/null
echo "max bin: $(stat -c%s /tmp/max.bin 2>/dev/null)"

python3 - <<'EOF'
import os
def last_jpeg(src, dst):
    if not os.path.exists(src): return
    d=open(src,'rb').read(); fr=[]; i=0
    while True:
        s=d.find(b'\xff\xd8',i); e=d.find(b'\xff\xd9',s)
        if s<0 or e<0: break
        fr.append(d[s:e+2]); i=e+2
    print(src, "frames:", len(fr), "sizes:", [len(x) for x in fr][-3:])
    if fr:
        open(dst,'wb').write(fr[-1]); print("  ->", dst, os.path.getsize(dst))
last_jpeg('/tmp/auto40.bin','/tmp/auto40.jpg')
last_jpeg('/tmp/max.bin','/tmp/max.jpg')
EOF
echo DONE