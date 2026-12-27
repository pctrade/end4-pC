from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "input" / "detect_tablets.py"

SPEC = importlib.util.spec_from_file_location("detect_tablets", SCRIPT)
assert SPEC and SPEC.loader
detect_tablets = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(detect_tablets)


class DetectTabletsTests(unittest.TestCase):
    def _add_event(
        self,
        sys_input: Path,
        udev_data: Path,
        event_name: str,
        dev_num: str,
        device_name: str,
        udev_lines: list[str],
    ) -> None:
        ev = sys_input / event_name
        (ev / "device").mkdir(parents=True, exist_ok=True)
        (ev / "dev").write_text(f"{dev_num}\n")
        (ev / "device" / "name").write_text(f"{device_name}\n")
        (udev_data / f"c{dev_num}").write_text("\n".join(udev_lines) + "\n")

    def test_no_tablets_ignores_mouse_keyboard_and_virtual_uinput(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            sys_input = Path(tmp) / "sys_input"
            udev_data = Path(tmp) / "udev_data"
            sys_input.mkdir()
            udev_data.mkdir()

            self._add_event(
                sys_input, udev_data, "event0", "13:64", "USB Optical Mouse",
                ["E:ID_INPUT=1", "E:ID_INPUT_MOUSE=1"],
            )
            self._add_event(
                sys_input, udev_data, "event18", "13:82", "ydotoold virtual device",
                ["E:ID_INPUT=1", "E:ID_INPUT_KEY=1", "E:ID_INPUT_KEYBOARD=1"],
            )

            self.assertEqual(detect_tablets.detect_from_sysfs(sys_input, udev_data), [])

    def test_detects_tablets_and_deduplicates_names(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            sys_input = Path(tmp) / "sys_input"
            udev_data = Path(tmp) / "udev_data"
            sys_input.mkdir()
            udev_data.mkdir()

            self._add_event(
                sys_input, udev_data, "event10", "13:74", "T605 Driver Inside Tablet",
                ["E:ID_INPUT=1", "E:ID_INPUT_TABLET=1"],
            )
            self._add_event(
                sys_input, udev_data, "event11", "13:75", "T605 Driver Inside Tablet",
                ["E:ID_INPUT=1", "E:ID_INPUT_TABLET=1"],
            )
            self._add_event(
                sys_input, udev_data, "event12", "13:76", "Wacom Intuos S Pen",
                ["E:ID_INPUT=1", "E:ID_INPUT_TABLET=1"],
            )

            self.assertEqual(
                detect_tablets.detect_from_sysfs(sys_input, udev_data),
                ["T605 Driver Inside Tablet", "Wacom Intuos S Pen"],
            )

    def test_missing_udev_data_returns_none_for_fallback(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(
                detect_tablets.detect_from_sysfs(Path(tmp) / "sys", Path(tmp) / "missing")
            )

    def test_parse_udevadm_db(self) -> None:
        sample = (
            "P: /devices/pci/input/event1\n"
            "E: DEVNAME=/dev/input/event1\n"
            "E: ID_INPUT=1\n"
            "E: ID_INPUT_MOUSE=1\n\n"
            "P: /devices/pci/input/event20\n"
            "E: DEVNAME=/dev/input/event20\n"
            "E: NAME=\"Huion H640P Pen\"\n"
            "E: ID_INPUT=1\n"
            "E: ID_INPUT_TABLET=1\n"
        )
        self.assertEqual(detect_tablets.parse_udevadm_db(sample), ["Huion H640P Pen"])
        self.assertEqual(detect_tablets.parse_udevadm_db("E: ID_INPUT_MOUSE=1\n"), [])


if __name__ == "__main__":
    unittest.main()
