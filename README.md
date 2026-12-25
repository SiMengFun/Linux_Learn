# 新板 · 泰山派 1M（RK3566）

[返回 main 导航](https://github.com/SiMengFun/Linux_Learn/tree/main) · [切换到旧板](https://github.com/SiMengFun/Linux_Learn/tree/old-board)

新板的部署记录包含 `/root/camera_yolo/` 下的程序、运行库、模型和标签，以及 `/root/servo_test/servo2_test.py`。单舵机实验仅供回顾。新板沿用独立的 [board-run-yolo-new.sh](board/01-camera-yolo/board-run-yolo-new.sh)，无需旧板的 `run-on-board.sh`。

## 新板启动 · 后台显示

先按 [摄像头检查步骤](board/01-camera-yolo/README.md) 核对节点。原脚本固定使用 `/dev/video9`，编号变化时先修改板上脚本。用 [VM 打包步骤](vm/README.md) 带上启动脚本，或把它单独复制到 `/root/camera_yolo/`。

**运行前保存桌面工作并使用 SSH。** 脚本会停止 LightDM、强制结束匹配的推理与显示进程，并重建 FIFO 和日志。脚本退出后，推理和显示仍在后台运行。

```bash
cd /root/camera_yolo
bash board-run-yolo-new.sh
tail -n 20 /tmp/yolo.log /tmp/kms.log
```

用 `ps -eo pid,args | grep -E 'camera_yolo|gst-launch'` 确认本次进程，结束本次推理和显示后，若此前运行了桌面，用 `systemctl start lightdm` 恢复。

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
