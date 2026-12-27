#!/usr/bin/env python3
"""Detect connected drawing tablets via udev ID_INPUT_TABLET=1.

Used on compositors without a native tablet-list IPC (e.g. Niri).
Outputs a JSON array of detected tablet names to stdout.
"""

from __future__ import annotations

import json
import subprocess
from pathlib import Path


def detect_from_sysfs(
    sys_input_dir: Path = Path("/sys/class/input"),
    udev_data_dir: Path = Path("/run/udev/data"),
) -> list[str] | None:
    """Scan /sys/class/input/event* against /run/udev/data/c<major>:<minor>.

    Returns None when udev_data_dir is unavailable so callers can fall back.
    """
    if not udev_data_dir.is_dir():
        return None
    if not sys_input_dir.is_dir():
        return []

    tablets: list[str] = []
    seen: set[str] = set()

    for ev in sorted(sys_input_dir.glob("event*")):
        dev_file = ev / "dev"
        try:
            dev_num = dev_file.read_text().strip()
        except OSError:
            continue
        if ":" not in dev_num:
            continue

        udev_file = udev_data_dir / f"c{dev_num}"
        try:
            props = udev_file.read_text(errors="replace").splitlines()
        except OSError:
            continue

        if "E:ID_INPUT_TABLET=1" not in props:
            continue

        name = ""
        name_file = ev / "device" / "name"
        try:
            name = name_file.read_text(errors="replace").strip()
        except OSError:
            pass
        if not name:
            name = ev.name

        if name not in seen:
            seen.add(name)
            tablets.append(name)

    return tablets


def parse_udevadm_db(output: str) -> list[str]:
    """Parse `udevadm info --export-db` output for ID_INPUT_TABLET=1 devices."""
    tablets: list[str] = []
    seen: set[str] = set()

    for block in output.split("\n\n"):
        is_tablet = False
        name = ""
        devname = ""
        for line in block.splitlines():
            if line == "E: ID_INPUT_TABLET=1":
                is_tablet = True
            elif line.startswith("E: NAME="):
                name = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("E: DEVNAME="):
                devname = line.split("=", 1)[1].strip()
        if not is_tablet:
            continue
        label = name or devname or "tablet"
        if label not in seen:
            seen.add(label)
            tablets.append(label)

    return tablets


def detect_tablets(
    sys_input_dir: Path = Path("/sys/class/input"),
    udev_data_dir: Path = Path("/run/udev/data"),
) -> list[str]:
    result = detect_from_sysfs(sys_input_dir=sys_input_dir, udev_data_dir=udev_data_dir)
    if result is not None:
        return result

    try:
        proc = subprocess.run(
            ["udevadm", "info", "--export-db"],
            capture_output=True,
            text=True,
            check=False,
            timeout=5,
        )
        if proc.returncode == 0:
            return parse_udevadm_db(proc.stdout)
    except (OSError, subprocess.TimeoutExpired):
        pass
    return []


if __name__ == "__main__":
    print(json.dumps(detect_tablets()))
