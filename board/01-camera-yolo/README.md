# 01 · UVC 摄像头与 YOLOv5

[仓库首页](../../README.md) · [VM 构建和打包](../../vm/README.md) · [下一步：单舵机](../02-single-servo/README.md)

**Action 4** 先切到 Webcam 模式。**RGB + IR 双目模块** 分别检查彩色和红外节点。当前程序一次打开一个采集节点，没有实现双路同步、深度计算或 RGB/IR 融合。

## 先核对输入

```bash
v4l2-ctl --list-devices
DEV=/dev/video9  # 改为当前 UVC 采集节点
v4l2-ctl -d "$DEV" --list-formats-ext
```

选择支持 MJPG 的视频采集节点，排除 metadata 和板载 ISP 节点。程序请求 1280 × 720，启动脚本也按此尺寸读取 FIFO。若实际分辨率不同，先单独验证推理，再调整显示参数。

## 先推理，再显示

在板端执行以下命令。出现 `[stats]` 后观察 fps、检测数量及各阶段耗时，按 Ctrl+C 退出。

```bash
cd /root/camera_yolo
export LD_LIBRARY_PATH="$PWD/lib:${LD_LIBRARY_PATH:-}"
ldd ./camera_yolo
./camera_yolo model/RK356X/yolov5s-640-640.rknn "$DEV" --no-display
```

[主程序](../../vm/camera_yolo/src/main_camera.cc) 用 V4L2 取帧，libjpeg 解码，RKNN 推理，[后处理](../../vm/camera_yolo/src/postprocess.cc) 得出检测框。开启显示时，带框图像以 BGRA 格式写入 FIFO，由 GStreamer 的 kmssink 显示到 eDP。启动方式见当前分支首页。

## 调试脚本

| 文件 | 用途与注意事项 |
| --- | --- |
| [board-cam-check.sh](scripts/board-cam-check.sh) | 枚举格式并尝试抓一帧，会调整采集格式 |
| [board-ir-check.sh](scripts/board-ir-check.sh) | 从候选 UVC 节点中选取首个支持 MJPG 的节点，需确认是否为 IR |
| [曝光收敛](scripts/board-ir-converge.sh) · [曝光测试](scripts/board-ir-exposure.sh) | 测试自动与手动曝光，先核对脚本内节点 |
| [board-ir-reset.sh](scripts/board-ir-reset.sh) | 会解绑并重新绑定匹配的 USB 设备，使用前核对设备 ID |
| [board-preview 系列](scripts/) | X11 预览与延迟实验，部分脚本会停止其他 GStreamer 管线 |

预览脚本依赖图形桌面。直接使用 KMS 时应先释放显示设备，两类测试分开运行。
