#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
MG90 (180°) servo minimal test on TSPI RK3566
Signal: 40pin header pin 33 = GPIO3_B1 = gpio105 (software PWM, 50Hz)

Usage:
  python3 servo_test.py angle <deg> [hold_seconds]   # hold angle (default: until Ctrl+C)
  python3 servo_test.py sweep [step_deg]             # sweep 0->180->0
  python3 servo_test.py pin                         # only export GPIO and pulse center
  python3 servo_test.py off                         # stop pulses / unexport

Calibration (optional env):
  SERVO_MIN_US (default 500), SERVO_MAX_US (default 2500)
"""

import os
import sys
import time
import signal

GPIO = 105                 # GPIO3_B1, header pin 33
PERIOD = 0.02              # 50 Hz
MIN_US = float(os.environ.get("SERVO_MIN_US", "500"))
MAX_US = float(os.environ.get("SERVO_MAX_US", "2500"))
CENTER_US = (MIN_US + MAX_US) / 2.0

running = True


def _sigint(signum, frame):
    global running
    running = False


def gpio_export(g):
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


def gpio_unexport(g):
    base = "/sys/class/gpio/gpio%d" % g
    if os.path.exists(base):
        with open("/sys/class/gpio/unexport", "w") as f:
            f.write(str(g))


def clamp_us(us):
    return max(MIN_US, min(MAX_US, us))


def one_pulse(value_f, us):
    """Generate one 50Hz PWM cycle with the given high-level time."""
    t0 = time.perf_counter()
    value_f.write("1")
    value_f.flush()
    while (time.perf_counter() - t0) < (us * 1e-6):
        pass
    value_f.write("0")
    value_f.flush()
    while (time.perf_counter() - t0) < PERIOD:
        pass


def hold_pulses(value_f, us, duration=None):
    """Generate 50Hz PWM with given high level us until duration or Ctrl+C."""
    global running
    us = clamp_us(us)
    t_end = time.perf_counter() + duration if duration else None
    while running:
        t0 = time.perf_counter()
        value_f.write("1")
        value_f.flush()
        while (time.perf_counter() - t0) < (us * 1e-6):
            pass
        value_f.write("0")
        value_f.flush()
        while (time.perf_counter() - t0) < PERIOD:
            pass
        if t_end is not None and time.perf_counter() >= t_end:
            break


def angle_to_us(deg):
    deg = max(0.0, min(180.0, float(deg)))
    return MIN_US + (MAX_US - MIN_US) * deg / 180.0


def main():
    try:
        os.sched_setscheduler(0, os.SCHED_FIFO, os.sched_param(50))
        print("[info] SCHED_FIFO priority 50 enabled")
    except Exception as e:
        print("[warn] SCHED_FIFO failed: %s (jitter may be higher)" % e)

    signal.signal(signal.SIGINT, _sigint)
    signal.signal(signal.SIGTERM, _sigint)

    if len(sys.argv) < 2:
        print(__doc__)
        return 1

    cmd = sys.argv[1].lower()

    if cmd == "off":
        gpio_unexport(GPIO)
        print("gpio%d unexported, no pulses" % GPIO)
        return 0

    base = gpio_export(GPIO)
    value_f = open(base + "/value", "w")

    try:
        if cmd == "angle":
            if len(sys.argv) < 3:
                print("usage: servo_test.py angle <0..180> [hold_seconds]")
                return 1
            deg = float(sys.argv[2])
            hold = float(sys.argv[3]) if len(sys.argv) > 3 else None
            us = angle_to_us(deg)
            print("[servo] angle=%.0f deg -> pulse %.0f us (min=%.0f max=%.0f)"
                  % (deg, us, MIN_US, MAX_US))
            print("[servo] pulses running... Ctrl+C to stop")
            hold_pulses(value_f, us, hold)
        elif cmd == "sweep":
            step = float(sys.argv[2]) if len(sys.argv) > 2 else 15.0
            print("[servo] sweep 0?180?0 step=%.0f" % step)
            angles = []
            a = 0.0
            while a <= 180.0:
                angles.append(a)
                a += step
            while running:
                for deg in angles + angles[-2::-1]:
                    if not running:
                        break
                    us = angle_to_us(deg)
                    print("  angle=%.0f deg pulse=%.0f us" % (deg, us))
                    hold_pulses(value_f, us, duration=0.6)
        elif cmd == "smooth":
            d = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0  # deg per 20ms cycle
            print("[servo] smooth sweep 0-180-0, %.1f deg per 20ms (%.0f deg/s)"
                  % (d, d * 50))
            ang, dirn = 0.0, 1.0
            while running:
                one_pulse(value_f, angle_to_us(ang))
                ang += dirn * d
                if ang >= 180.0:
                    ang, dirn = 180.0, -1.0
                elif ang <= 0.0:
                    ang, dirn = 0.0, 1.0
        elif cmd == "interactive":
            import select
            us = angle_to_us(90)
            print("[servo] interactive mode: type angle 0-180 + Enter, q to quit")
            print("[servo] holding 90 deg (pulse %.0f us)" % us)
            while running:
                r, _, _ = select.select([sys.stdin], [], [], 0)
                if r:
                    line = sys.stdin.readline().strip()
                    if line in ("q", "quit", "exit"):
                        break
                    try:
                        deg = float(line)
                        us = angle_to_us(deg)
                        print("  -> angle=%.0f deg pulse=%.0f us" % (deg, us))
                    except ValueError:
                        if line:
                            print("  (input a number 0-180, or q)")
                t0 = time.perf_counter()
                value_f.write("1")
                value_f.flush()
                while (time.perf_counter() - t0) < (us * 1e-6):
                    pass
                value_f.write("0")
                value_f.flush()
                while (time.perf_counter() - t0) < PERIOD:
                    pass
        elif cmd == "pin":
            print("[servo] center pulse %.0f us, Ctrl+C to stop" % CENTER_US)
            hold_pulses(value_f, CENTER_US)
        else:
            print("unknown command: %s" % cmd)
            print(__doc__)
            return 1
    finally:
        value_f.write("0")
        value_f.flush()
        value_f.close()
        print("\n[servo] pulses stopped (GPIO low)")


if __name__ == "__main__":
    sys.exit(main())