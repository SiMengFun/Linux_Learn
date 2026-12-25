# 02 · 单舵机控制

[上一步：摄像头](../01-camera-yolo/README.md) · [下一步：双舵机云台](../03-pan-tilt/README.md)

[servo_test.py](servo_test.py) 是旧板的单轴实验。排针 33 对应 GPIO3_B1（GPIO105）。程序通过 sysfs 输出 50 Hz 软件 PWM，周期 20 ms。先确认支架有活动空间、舵机供电和共地符合所用硬件要求。

将脚本放在板端 `/root/servo_test/`。先短时回中，再做小角度变化。

```bash
cd /root/servo_test
python3 servo_test.py angle 90 2
python3 servo_test.py angle 95 2
python3 servo_test.py off
```

保持时间单位为秒。省略时持续输出，Ctrl+C 停止。若导出 GPIO 报忙，先检查 [PWM 引脚复用](../../vm/sdk/README.md) 和其他占用进程。切换到双轴实验前先释放 GPIO105。
