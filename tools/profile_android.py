"""Read presentation timestamps for the running OSTAD SurfaceView over adb."""
import argparse
import math
import re
import shlex
import subprocess
import time

PACKAGE = "com.evrinox.ostad"


def presents(output):
    # SurfaceFlinger --latency returns desired, actual and frame-ready ns.
    values = set()
    for line in output.splitlines():
        fields = line.split()
        if len(fields) == 3 and fields[1].isdigit():
            value = int(fields[1])
            if 0 < value < 2**63 - 1:
                values.add(value)
    return values


def describe(stamps):
    frames = sorted(stamps)
    intervals = sorted((b-a)/1e6 for a, b in zip(frames, frames[1:]))
    if not intervals:
        raise ValueError("Need at least two actual presentation times")
    p95, p99 = (intervals[math.ceil(len(intervals)*q)-1] for q in (0.95, 0.99))
    return dict(frames=len(intervals), fps=1000*len(intervals)/sum(intervals),
                p95_ms=p95, p99_ms=p99, over_50_ms=sum(t > 50 for t in intervals))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=int, default=900)
    parser.add_argument("--serial")
    args = parser.parse_args()
    adb = ["adb"] + (["-s", args.serial] if args.serial else [])

    def shell(*cmd):
        return subprocess.run(adb + ["shell", *cmd], check=True, timeout=8,
                              capture_output=True, text=True).stdout

    layers = shell("dumpsys", "SurfaceFlinger", "--list").splitlines()
    matches = [s for s in layers if PACKAGE in s and "SurfaceView" in s]
    if not matches:
        raise SystemExit("No OSTAD SurfaceView. Keep the game in the foreground.")

    def read(layer):
        # adb shell joins arguments on the device.
        return presents(shell("dumpsys", "SurfaceFlinger", "--latency", shlex.quote(layer)))

    first = {layer: read(layer) for layer in matches}
    time.sleep(0.5)
    live = [(layer, read(layer)) for layer in matches]
    layer, previous = max(live, key=lambda item: len(item[1]-first[item[0]]))
    if not previous or not previous-first[layer]:
        raise SystemExit("No live presentation timestamps. Use a device frame trace.")
    print("Layer", layer, flush=True)
    stamps = {max(previous)}
    start = time.monotonic()
    report = start + 30
    while time.monotonic()-start < args.seconds:
        time.sleep(0.4)
        now = read(layer)
        if not now.intersection(previous):
            raise SystemExit("Timestamp history lost. Repeat with a stable USB connection.")
        latest = max(previous)
        stamps.update(t for t in now if t > latest)
        previous = now
        if time.monotonic() >= report:
            memory = shell("dumpsys", "meminfo", PACKAGE)
            pss = re.search(r"TOTAL PSS:\s*([0-9]+)", memory)
            print(round(time.monotonic()-start), "s", describe(stamps), "PSS KiB",
                  pss.group(1) if pss else "unavailable", flush=True)
            report += 30
    if len(stamps) < 2 or (max(stamps)-min(stamps))/1e9 < args.seconds*0.95:
        raise SystemExit("Incomplete capture. Keep the game visible and moving.")
    print("Overall", describe(stamps))


if __name__ == "__main__":
    main()
