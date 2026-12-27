from __future__ import annotations

import importlib.util
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "hyprland" / "hyprconfigurator.py"

SPEC = importlib.util.spec_from_file_location("hyprconfigurator", SCRIPT)
assert SPEC and SPEC.loader
hyprconfigurator = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(hyprconfigurator)


class TabletConfiguratorTests(unittest.TestCase):
    def test_tablet_lua_formatting(self) -> None:
        self.assertEqual(
            hyprconfigurator.to_lua_line("input:tablet:transform", "1"),
            "hl.config({ input = { tablet = { transform = 1 } } })\n",
        )
        self.assertEqual(
            hyprconfigurator.to_lua_line("input:tablet:left_handed", "1"),
            "hl.config({ input = { tablet = { left_handed = true } } })\n",
        )
        self.assertEqual(
            hyprconfigurator.to_lua_line("input:tablet:left_handed", "0"),
            "hl.config({ input = { tablet = { left_handed = false } } })\n",
        )
        self.assertEqual(
            hyprconfigurator.to_lua_line("input:tablet:relative_input", "1"),
            "hl.config({ input = { tablet = { relative_input = true } } })\n",
        )
        self.assertEqual(
            hyprconfigurator.to_lua_line("input:tablet:output", "HDMI-A-1"),
            'hl.config({ input = { tablet = { output = "HDMI-A-1" } } })\n',
        )

    def test_tablet_options_do_not_collide_with_mouse_left_handed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lua_file = Path(tmp) / "main.lua"
            lua_file.write_text("hl.config({ input = { left_handed = false } })\n")

            hyprconfigurator.edit_lua(
                str(lua_file),
                [
                    ("input:tablet:transform", "3"),
                    ("input:tablet:left_handed", "1"),
                    ("input:tablet:relative_input", "0"),
                    ("input:tablet:output", "current"),
                ],
                [],
            )

            content = lua_file.read_text()
            self.assertIn("hl.config({ input = { left_handed = false } })\n", content)
            self.assertIn("hl.config({ input = { tablet = { transform = 3 } } })\n", content)
            self.assertIn("hl.config({ input = { tablet = { left_handed = true } } })\n", content)
            self.assertIn("hl.config({ input = { tablet = { relative_input = false } } })\n", content)
            self.assertIn('hl.config({ input = { tablet = { output = "current" } } })\n', content)

            # Updating transform should replace in place, not duplicate.
            hyprconfigurator.edit_lua(str(lua_file), [("input:tablet:transform", "1")], [])
            updated = lua_file.read_text()
            self.assertEqual(updated.count("input = { tablet = { transform ="), 1)
            self.assertIn("hl.config({ input = { tablet = { transform = 1 } } })\n", updated)

    def test_empty_output_resets_override_via_cli(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lua_file = Path(tmp) / "main.lua"
            subprocess.run(
                [sys.executable, str(SCRIPT), "--file", str(lua_file), "--set", "input:tablet:output", "HDMI-A-1"],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertIn('hl.config({ input = { tablet = { output = "HDMI-A-1" } } })\n', lua_file.read_text())

            subprocess.run(
                [sys.executable, str(SCRIPT), "--file", str(lua_file), "--set", "input:tablet:output", "[[EMPTY]]"],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertNotIn("input = { tablet = { output =", lua_file.read_text())


if __name__ == "__main__":
    unittest.main()
