# 03 · 双舵机云台

[上一步：单舵机](../02-single-servo/README.md) · [仓库首页](../../README.md)

[servo2_test.py](servo2_test.py) 是两块板共用的双轴示例。水平轴 Pan 使用排针 33（GPIO105），俯仰轴 Tilt 使用排针 35（GPIO106）。两轴都使用软件 PWM。先检查机械限位、外部供电与共地，并停止单舵机脚本。

```bash
cd /root/servo_test
python3 servo2_test.py angle 90 90 2
python3 servo2_test.py axis pan 95 2
python3 servo2_test.py axis tilt 95 2
python3 servo2_test.py off
```

`axis` 会让另一轴回到 90°。确认两轴的活动范围后，可运行 `python3 servo2_test.py demo 10`。脚本按时间生成虚拟目标，水平角约为 40° 至 140°，俯仰角约为 60° 至 120°。这是开环演示，尚未接入 YOLO 的检测框。结束后用 `python3 servo2_test.py off` 释放两路 GPIO。
