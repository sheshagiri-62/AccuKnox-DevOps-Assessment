"""Check CPU, memory, disk and running processes on a Linux system."""

import argparse
from datetime import datetime, timezone
from pathlib import Path
import shutil
import sys
import time


def cpu_sample():
    with open("/proc/stat", encoding="ascii") as stats:
        fields = stats.readline().split()
    if fields[:1] != ["cpu"] or len(fields) < 9:
        raise ValueError("Missing aggregate CPU counters")
    # Guest time is already included in the user and nice columns.
    counters = list(map(int, fields[1:9]))
    return sum(counters), counters[3] + counters[4]


def cpu_percent(start, end):
    elapsed = end[0] - start[0]
    idle = end[1] - start[1]
    if elapsed <= 0 or not 0 <= idle <= elapsed:
        raise ValueError("Invalid CPU sample. Try a longer sample interval.")
    return 100 * (elapsed - idle) / elapsed


def memory_percent(text):
    fields = {}
    for line in text.splitlines():
        name, _, value = line.partition(":")
        if name in ("MemTotal", "MemAvailable"):
            fields[name] = int(value.split()[0])
    total = fields.get("MemTotal", 0)
    available = fields.get("MemAvailable", -1)
    if total <= 0 or not 0 <= available <= total:
        raise ValueError("Missing or invalid MemTotal/MemAvailable")
    return 100 * (total - available) / total


def process_counts(proc=Path("/proc")):
    visible = running = 0
    for entry in proc.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            # Process names can contain spaces and closing parentheses.
            state = (entry / "stat").read_bytes().rsplit(b") ", 1)[-1][:1]
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
        visible += 1
        running += state == b"R"
    if not visible:
        raise ValueError("No visible process statistics")
    return running, visible


def measure(args):
    start = cpu_sample()
    time.sleep(args.sample)
    cpu = cpu_percent(start, cpu_sample())
    memory = memory_percent(Path("/proc/meminfo").read_text(encoding="ascii"))
    disk = shutil.disk_usage(args.path)
    if disk.total <= 0:
        raise ValueError("Filesystem size unavailable")
    running, visible = process_counts()
    print(f"Disk path {args.path} | Visible processes {visible}")
    return [
        ("CPU", cpu, args.cpu, "%"),
        ("Memory", memory, args.memory, "%"),
        ("Disk", 100 * disk.used / disk.total, args.disk, "%"),
        ("Running processes", running, args.running, ""),
    ]


def report(metrics):
    alarm = False
    for name, value, limit, unit in metrics:
        exceeded = value > limit
        alarm |= exceeded
        shown = f"{value:.2f}" if unit else str(value)
        print(f"{'ALERT' if exceeded else 'OK':5} | {name} {shown}{unit} | limit {limit:g}{unit}")
    return int(alarm)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cpu", type=float, default=80, help="CPU limit in percent")
    parser.add_argument("--memory", type=float, default=85, help="RAM limit in percent")
    parser.add_argument("--disk", type=float, default=90, help="Disk limit in percent")
    parser.add_argument("--path", default="/", help="Path on the filesystem to measure")
    parser.add_argument("--running", type=int, default=100, help="Running process limit")
    parser.add_argument("--sample", type=float, default=1, help="CPU sample duration in seconds")
    args = parser.parse_args()
    if not all(0 <= n <= 100 for n in (args.cpu, args.memory, args.disk)):
        parser.error("Percentage limits must be in the range 0 to 100")
    if args.running < 0 or not 0.1 <= args.sample <= 60:
        parser.error("Use a nonnegative process limit and a sample of 0.1 to 60 seconds")
    if not sys.platform.startswith("linux"):
        parser.error("Run this check on Linux or inside WSL")
    print(datetime.now(timezone.utc).isoformat(timespec="seconds"))
    try:
        return report(measure(args))
    except (ValueError, OSError) as exc:
        print(f"ERROR | {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
