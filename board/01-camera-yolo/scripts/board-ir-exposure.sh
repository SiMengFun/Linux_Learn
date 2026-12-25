#!/bin/bash
D=/dev/video9
echo "=== 当前控制值 ==="
v4l2-ctl -d $D --list-ctrls 2>/dev/null | grep -iE 'exposure|brightness|gain|backlight'
echo "=== 自动曝光抓一帧 640x480 ==="
v4l2-ctl -d $D --set-ctrl=exposure_auto=3 2>/dev/null
v4l2-ctl -d $D --set-ctrl=exposure_auto_priority=1 2>/dev/null
sleep 1
timeout 10 v4l2-ctl -d $D --set-fmt-video=width=640,height=480,pixelformat=MJPG --stream-mmap --stream-count=2 --stream-to=/tmp/ir_auto.bin 2>/dev/null
echo "=== 手动曝光多档 ==="
for EXP in 300 1000 3000 8000; do
  v4l2-ctl -d $D --set-ctrl=exposure_auto=1 2>/dev/null
  v4l2-ctl -d $D --set-ctrl=exposure_absolute=$EXP 2>/dev/null
  v4l2-ctl -d $D --set-ctrl=gain=3 2>/dev/null
  v4l2-ctl -d $D --set-ctrl=brightness=32 2>/dev/null
  sleep 0.6
  timeout 10 v4l2-ctl -d $D --set-fmt-video=width=640,height=480,pixelformat=MJPG --stream-mmap --stream-count=2 --stream-to=/tmp/ir_$EXP.bin 2>/dev/null
  echo "exp=$EXP bin=$(stat -c%s /tmp/ir_$EXP.bin 2>/dev/null)"
done
# 恢复自动
v4l2-ctl -d $D --set-ctrl=exposure_auto=3 2>/dev/null
v4l2-ctl -d $D --set-ctrl=brightness=0 2>/dev/null
v4l2-ctl -d $D --set-ctrl=gain=0 2>/dev/null
python3 - <<'EOF'
import os,glob
for p in ['/tmp/ir_auto.bin']+['/tmp/ir_%d.bin'%e for e in (300,1000,3000,8000)]:
    if not os.path.exists(p): continue
    d=open(p,'rb').read(); fr=[]; i=0
    while True:
        s=d.find(b'\xff\xd8',i); e=d.find(b'\xff\xd9',s)
        if s<0 or e<0: break
        fr.append(d[s:e+2]); i=e+2
    print(p, "frames:", len(fr), [len(x) for x in fr])
    if fr:
        out=p.replace('.bin','.jpg'); open(out,'wb').write(fr[-1]); print("  ->", out, len(fr[-1]))
EOF
ls -l /tmp/ir_auto.jpg /tmp/ir_300.jpg /tmp/ir_1000.jpg /tmp/ir_3000.jpg /tmp/ir_8000.jpg 2>/dev/null
echo DONE