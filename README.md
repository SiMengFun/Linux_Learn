# 泰山派 1M · RK3566 嵌入式 Linux 学习记录

两块板的硬件配置相同，使用 Linux 4.19.232 和 1366 × 768 eDP 屏。`main` 汇总共用代码与学习路线。部署时先选板，再使用该分支的启动脚本。

| 分支 | 摄像头启动方式 | 舵机部署记录 |
| --- | --- | --- |
| [new-board · 新板](https://github.com/SiMengFun/Linux_Learn/tree/new-board) | `board-run-yolo-new.sh` 停止桌面，后台运行，输出日志 | 双舵机云台 |
| [old-board · 旧板](https://github.com/SiMengFun/Linux_Learn/tree/old-board) | `run-on-board.sh` 前台运行，可指定视频节点 | 单舵机、双舵机云台 |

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
