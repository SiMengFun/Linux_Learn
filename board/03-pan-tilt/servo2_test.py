#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Two-servo minimal control / virtual tracking demo on TSPI RK3566

PAN  (X): signal -> 40pin pin 33 = GPIO3_B1 = gpio105
TILT (Y): signal -> 40pin pin 35 = GPIO3_B2 = gpio106
Both: V+ -> external 5-6V supply, GND common with board (pin 34 / pin 30 / pin 39)

Usage:
  python3 servo2_test.py center                      # 两轴回中(90/90)，保持
  python3 servo2_test.py angle <pan> <tilt> [sec]    # 指定角度，保持
  python3 servo2_test.py axis pan <deg> [sec]        # 只动 pan，tilt 保持 90
  python3 servo2_test.py axis tilt <deg> [sec]       # 只动 tilt，pan 保持 90
  python3 servo2_test.py demo [seconds]              # 虚拟目标跟踪演示(开环)
  python3 servo2_test.py off                         # 停止/释放

Calibration env:
  SERVO_MIN_US=500 SERVO_MAX_US=2500
"""

import os
import sys
import time
import math
import signal

PAN_GPIO = 105      # pin 33, GPIO3_B1
TILT_GPIO = 106     # pin 35, GPIO3_B2
PERIOD = 0.02       # 50 Hz
MIN_US = float(os.environ.get("SERVO_MIN_US", "500"))
MAX_US = float(os.environ.get("SERVO_MAX_US", "2500"))

# safety limits (deg) - adjust after mounting
PAN_MIN, PAN_MAX = 5.0, 170.0
TILT_MIN, TILT_MAX = 10.0, 170.0

running = True


def _sig(signum, frame):
    global running
    running = False


def export_gpio(g):
    base = "/sys/class/gpio/gpio%d" % g
    if not os.path.exists(base):
        with open("/sys/class/gpio/export", "w") as f:
            f.write(str(g))
        time.sleep(0.1)
    with open(base + "/direction", "w") as f:
        f.write("out")
    with open(base + "/value", "w") as f:
        f.write("0")
    return base


def unexport_gpio(g):
    base = "/sys/class/gpio/gpio%d" % g
    if os.path.exists(base):
        try:
            with open("/sys/class/gpio/unexport", "w") as f:
                f.write(str(g))
        except Exception:
            pass


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def angle_to_us(deg):
    deg = max(0.0, min(180.0, deg))
    return MIN_US + (MAX_US - MIN_US) * deg / 180.0


def frame(vpan, vtilt, pan_us, tilt_us):
    """One 50 Hz cycle with sequential pulses for two channels."""
    t0 = time.perf_counter()
    vpan.write("1"); vpan.flush()
    while (time.perf_counter() - t0) < (pan_us * 1e-6):
        pass
    vpan.write("0"); vpan.flush()

    t1 = time.perf_counter()
    vtilt.write("1"); vtilt.flush()
    while (time.perf_counter() - t1) < (tilt_us * 1e-6):
        pass
    vtilt.write("0"); vtilt.flush()

    while (time.perf_counter() - t0) < PERIOD:
        pass


def hold(vpan, vtilt, pan_deg, tilt_deg, duration=None):
    pan_deg = clamp(pan_deg, PAN_MIN, PAN_MAX)
    tilt_deg = clamp(tilt_deg, TILT_MIN, TILT_MAX)
    pu = angle_to_us(pan_deg)
    tu = angle_to_us(tilt_deg)
    t_end = time.perf_counter() + duration if duration else None
    while running:
        frame(vpan, vtilt, pu, tu)
        if t_end is not None and time.perf_counter() >= t_end:
            break


def main():
    try:
        os.sched_setscheduler(0, os.SCHED_FIFO, os.sched_param(50))
        print("[info] SCHED_FIFO priority 50")
    except Exception as e:
        print("[warn] SCHED_FIFO failed: %s" % e)

    signal.signal(signal.SIGINT, _sig)
    signal.signal(signal.SIGTERM, _sig)

    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    cmd = sys.argv[1].lower()

    if cmd == "off":
        unexport_gpio(PAN_GPIO)
        unexport_gpio(TILT_GPIO)
        print("both gpio unexported, pulses stopped")
        return 0

    bp = export_gpio(PAN_GPIO)
    bt = export_gpio(TILT_GPIO)
    vpan = open(bp + "/value", "w")
    vtilt = open(bt + "/value", "w")

    try:
        if cmd == "center":
            print("[servo2] center 90/90, Ctrl+C to stop")
            hold(vpan, vtilt, 90, 90)

        elif cmd == "angle":
            if len(sys.argv) < 4:
                print("usage: servo2_test.py angle <pan> <tilt> [seconds]")
                return 1
            pan, tilt = float(sys.argv[2]), float(sys.argv[3])
            dur = float(sys.argv[4]) if len(sys.argv) > 4 else None
            print("[servo2] pan=%.0f tilt=%.0f (%s)" % (pan, tilt,
                  "hold, Ctrl+C" if dur is None else "%.1fs" % dur))
            hold(vpan, vtilt, pan, tilt, dur)

        elif cmd == "axis":
            if len(sys.argv) < 4:
                print("usage: servo2_test.py axis pan|tilt <deg> [seconds]")
                return 1
            which, deg = sys.argv[2].lower(), float(sys.argv[3])
            dur = float(sys.argv[4]) if len(sys.argv) > 4 else None
            pan = deg if which == "pan" else 90.0
            tilt = deg if which == "tilt" else 90.0
            print("[servo2] %s=%.0f (other axis center)" % (which, deg))
            hold(vpan, vtilt, pan, tilt, dur)

        elif cmd == "demo":
            total = float(sys.argv[2]) if len(sys.argv) > 2 else 30.0
            print("[servo2] virtual target tracking demo for %.0fs (open loop)" % total)
            t_start = time.perf_counter()
            last_print = 0.0
            while running and (time.perf_counter() - t_start) < total:
                t = time.perf_counter() - t_start
                # virtual target moves in a circle
                pan = 90 + 50 * math.sin(2 * math.pi * 0.25 * t)
                tilt = 90 + 30 * math.sin(2 * math.pi * 0.5 * t)
                pan_c = clamp(pan, PAN_MIN, PAN_MAX)
                tilt_c = clamp(tilt, TILT_MIN, TILT_MAX)
                frame(vpan, vtilt, angle_to_us(pan_c), angle_to_us(tilt_c))
                if t - last_print >= 1.0:
                    last_print = t
                    print("  t=%.1fs target_pan=%.0f target_tilt=%.0f"
                          % (t, pan_c, tilt_c))
        else:
            print("unknown command: %s" % cmd)
            print(__doc__)
            return 1
    finally:
        vpan.write("0"); vpan.flush(); vpan.close()
        vtilt.write("0"); vtilt.flush(); vtilt.close()
        print("\n[servo2] pulses stopped")


if __name__ == "__main__":
    sys.exit(main())