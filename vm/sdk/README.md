# 泰山派 1M（RK3566）嵌入式 Linux 学习记录

本阶段使用 Linux 4.19.232，在虚拟机中完成内核编译并配置了 **1366 × 768 eDP 屏**。`vm/sdk/` 按 SDK 的相对路径保留 8 个板级文件。交叉工具链、通用内核源码、镜像和编译缓存留在完整 SDK 中。

## 从哪里读起

1. [BoardConfig](device/rockchip/rk356x/BoardConfig-rk3566-tspi-v10.mk) 选择 ARM64、`rockchip_linux_defconfig` 和主设备树。
2. [主设备树](kernel/arch/arm64/boot/dts/rockchip/tspi-rk3566-user-v10-linux.dts) 引入 core、eDP 和 CSI。DSI、HDMI、GMAC1 的引用已注释。当前配置中 eDP 和 MIPI DSI 共用显示资源，切换屏幕时要检查两者的引用。
3. [eDP 配置](kernel/arch/arm64/boot/dts/rockchip/tspi-rk3566-edp-v10.dtsi) 中，`native-mode` 指向 `edp_timing0`。生效的是文件上方的 69.3 MHz 时序，末尾的 72.3 MHz 示例已注释。

| 参数 | 当前值 |
| --- | --- |
| 显示路径 | VP0 → eDP → 面板 |
| 水平前肩 / 同步 / 后肩 | 48 / 32 / 10 像素 |
| 垂直前肩 / 同步 / 后肩 | 6 / 4 / 15 行 |
| 面板使能 | GPIO0_A6，高电平有效，延时 120 ms |
| 背光 | PWM4，周期 25 μs，默认亮度索引 200 |

## PWM 与 GPIO 复用

主设备树将 `&pwm8` 和 `&pwm9` 设为 `okay`。在完整 SDK 的 `kernel/arch/arm64/boot/dts/rockchip/` 下，可以跟踪这两路控制器的默认引脚。

| 控制器 | rk3568.dtsi | rk3568-pinctrl.dtsi | 对应 GPIO | 40 针排针 |
| --- | --- | --- | --- | --- |
| PWM8 | 第 3218 行 | 第 1843 行，`pwm8m0_pins` | GPIO3_B1 / 105 | 33 |
| PWM9 | 第 3229 行 | 第 1859 行，`pwm9m0_pins` | GPIO3_B2 / 106 | 35 |

行号来自本次 SDK。两个 Python 实验通过 sysfs 操作 GPIO，使用软件 PWM。设备树启用控制器并不代表脚本调用了硬件 PWM。若出现 `Device or resource busy`，核对实际启动的 DTB、引脚复用和 `/sys/kernel/debug/gpio` 的占用信息。不要同时对同一引脚运行两种控制方式。

## 在完整 SDK 中编译

确认 SDK 已包含同路径的板级文件，并且 Rockchip 设备树目录下的 Makefile 已登记 `tspi-rk3566-user-v10-linux.dtb`。在 Linux 虚拟机的 **SDK 根目录** 选择板型并编译内核。

```bash
./build.sh BoardConfig-rk3566-tspi-v10.mk
./build.sh kernel
```

## 用 Git 查看这次改动

在本仓库根目录执行以下命令。第一条查看全部板级变化，第二条只看屏幕时序和通道配置。

```bash
git diff 365566f c210cc5
git diff 365566f c210cc5 -- kernel/arch/arm64/boot/dts/rockchip/tspi-rk3566-edp-v10.dtsi
```

内核基线为 SDK 中的 `37f70a925306aa41b4036e79715792292c3e6ab0`。这次还保留了绿灯和蓝灯的注册延时改动，以及 HDMI 和 GMAC1 节点的状态改动。
