#!/bin/bash
echo "=== USB 树 ==="
lsusb -t 2>/dev/null | grep -E 'Bus|Video'
echo "=== lsusb ==="
lsusb | grep -iE 'camera|1bcf|15aa|2ca3'
echo "=== 视频节点 ==="
v4l2-ctl --list-devices 2>/dev/null
# 找 UVC 采集节点（排除 rkisp）
UVC=""
for d in /dev/video9 /dev/video11 /dev/video13 /dev/video15 /dev/video17; do
  [ -e "$d" ] || continue
  info=$(v4l2-ctl -d $d --info 2>/dev/null)
  echo "$info" | grep -q 'uvcvideo' || continue
  # metadata 节点没有格式
  v4l2-ctl -d $d --list-formats-ext 2>/dev/null | grep -q MJPG || continue
  UVC=$d; break
done
echo "UVC capture node: ${UVC:-none}"
if [ -n "$UVC" ]; then
  echo "=== 格式 ==="
  v4l2-ctl -d $UVC --list-formats-ext 2>/dev/null | head -20
  echo "=== 抓 3 帧 1280x720 MJPG ==="
  timeout 15 v4l2-ctl -d $UVC --set-fmt-video=width=1280,height=720,pixelformat=MJPG --stream-mmap --stream-count=3 --stream-to=/tmp/ir2.bin 2>&1 | tail -2
  ls -l /tmp/ir2.bin 2>/dev/null
  python3 - <<'EOF'
import os
p='/tmp/ir2.bin'
d=open(p,'rb').read() if os.path.exists(p) else b''
fr=[]; i=0
while True:
    s=d.find(b'\xff\xd8',i); e=d.find(b'\xff\xd9',s)
    if s<0 or e<0: break
    fr.append(d[s:e+2]); i=e+2
print("frames:", len(fr), [len(x) for x in fr])
if fr: open('/tmp/ir2.jpg','wb').write(fr[-1])
EOF
  ls -l /tmp/ir2.jpg 2>/dev/null
fi
echo DONE