# 旧板 · 泰山派 1M（RK3566）

[返回 main 导航](https://github.com/SiMengFun/Linux_Learn/tree/main) · [切换到新板](https://github.com/SiMengFun/Linux_Learn/tree/new-board)

旧板用于回顾完整的三个实验。部署记录中，`/root/camera_yolo/` 已有 [run-on-board.sh](board/01-camera-yolo/run-on-board.sh)，`/root/servo_test/` 有单、双舵机两个脚本。另有独立的 `/root/rknn_yolov5_demo_Linux/` 示例。

## 旧板启动 · 前台显示

先按 [摄像头检查步骤](board/01-camera-yolo/README.md) 核对节点。脚本使用 `/tmp/video.fifo`，会停止匹配的 GStreamer 文件源管线。保存桌面工作，在 SSH 终端中操作。以下假设原来运行了 LightDM。

```bash
cd /root/camera_yolo
systemctl stop lightdm
bash run-on-board.sh /dev/video9
```

按 Ctrl+C 结束实验。查看 `/tmp/kms-display.log`，确认显示管线已退出，再用 `systemctl start lightdm` 恢复原有桌面。

## VM 交叉编译

- [开发环境与构建步骤](vm/README.md) · 在 Linux 虚拟机编译 ARM64 程序，检查本地部署目录。
- [板级设备树](vm/sdk/README.md) · 查看 eDP 时序、PWM 引脚及原始 Git 差异。
- [camera_yolo 源码](vm/camera_yolo/src/main_camera.cc) · 从 V4L2 采集一路 MJPEG，解码、推理、绘框。

## 板端软件 · 按学习顺序

| 阶段 | 实验 | 观察重点 |
| --- | --- | --- |
| 01 | [YOLO 与 UVC 摄像头](board/01-camera-yolo/README.md) | Action 4 或 RGB + IR 双目模块，先确认采集节点，再看推理帧率和 eDP 显示 |
| 02 | [单舵机控制](board/02-single-servo/README.md) | 用 GPIO105 产生软件 PWM，验证角度与保持时间 |
| 03 | [双舵机云台](board/03-pan-tilt/README.md) | 增加 GPIO106，分别控制水平和俯仰，再演示开环运动 |

## 切换与比较分支

```bash
git fetch origin
git switch new-board
git diff --stat origin/old-board..origin/new-board
git switch old-board
```

分支记录的是已知部署情况，板子不会随 Git 切换自动更新。私钥、连接配置、抓帧、模型、镜像和编译产物均保留在本地。
