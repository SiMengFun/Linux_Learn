# VM 交叉编译

[仓库首页](../README.md) · [设备树与内核](sdk/README.md) · [摄像头板端验证](../board/01-camera-yolo/README.md)

| 位置 | 用途 |
| --- | --- |
| `~/Tspi/linux/tspi_linux_repo_sdk` | 完整 SDK，提供交叉工具链、Buildroot sysroot、OpenCV 和 RKNN |
| `~/rk_app/camera_yolo` | 原 VM 工程，仓库中的 [camera_yolo](camera_yolo/) 可独立放在其他目录构建 |
| `~/rk_app/pose` | YOLOv8-pose 的 ONNX 模型和样本，独立于本次 YOLOv5 实验 |
| [sdk/](sdk/) | 与 SDK 根目录对应的 8 个板级文件 |

## 构建 camera_yolo

从仓库根目录运行。需要已有的 RK3566 SDK 和编译过的 Buildroot 输出，以及 CMake、Make。构建脚本选择 SDK 的 Linaro 6.3.1 编译器。

```bash
export RK_SDK="$HOME/Tspi/linux/tspi_linux_repo_sdk"
bash vm/camera_yolo/build-linux.sh
pkg=vm/camera_yolo/install/camera_yolo_Linux
file "$pkg/camera_yolo"
ls -l "$pkg/lib/librknnrt.so" "$pkg/model/RK356X/yolov5s-640-640.rknn"
wc -l "$pkg/model/coco_80_labels_list.txt"
```

预期生成 AArch64 可执行文件、RKNN 运行库、RK356X 模型和 80 行标签。板端另需 `libjpeg.so.62`、兼容的 NPU 驱动以及用于显示的 GStreamer 和 kmssink。

[构建配置](camera_yolo/CMakeLists.txt) 从 Buildroot 的 sysroot 复制三份 JPEG 头文件到临时构建目录，从 SDK 的 `external/rknpu2/examples/rknn_yolov5_demo/model` 取标签和模型。原来的 `camera_yolo.tgz` 缺少模型，旧环境可以从本地 `rknn-yolov5-demo.tgz` 补齐同路径文件。后处理代码来自 Rockchip 示例，附 [Apache 2.0 许可](camera_yolo/licenses/Apache-2.0)。

## 生成本地部署包

先切到目标板分支。在仓库根目录执行，脚本随分支选择。解包前先比较板上的同名文件，保留现有可用版本。

```bash
(
  set -eu
  case "$(git symbolic-ref --short HEAD)" in
    new-board) launcher=board-run-yolo-new.sh ;;
    old-board) launcher=run-on-board.sh ;;
    *) echo "先切换到 new-board 或 old-board"; exit 1 ;;
  esac
  mkdir -p out
  tar -czf "out/$(git symbolic-ref --short HEAD)-camera_yolo.tgz" \
    -C "$PWD/vm/camera_yolo/install/camera_yolo_Linux" camera_yolo lib model \
    -C "$PWD/board/01-camera-yolo" "$launcher"
)
```

将对应压缩包传到板端，包内顶层文件对应 `/root/camera_yolo/` 的内容。舵机脚本独立放在 `/root/servo_test/`，直接用 Python 3 运行。
