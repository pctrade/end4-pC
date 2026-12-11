import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
QS = shutil.which("qs")
FIRMWARE = (
    "BootCurrent: 0000\n"
    "Boot0000* Limine\tHD(1,GPT,0)/File(\\EFI\\limine.efi)\n"
    "Boot0001* CachyOS EAC\tPciRoot(0)/HD(1,GPT,0)/File(\\EFI\\cachyos.efi)\n"
    "Boot000a* Windows Boot Manager\tHD(2,GPT,0)/File(\\EFI\\bootmgfw.efi)\n"
    "Boot000B* UEFI OS\tHD(1,GPT,0)/File(\\EFI\\BOOT\\BOOTX64.EFI)\n"
    "Boot000C* Network boot\tPciRoot(0)/IPv4(0)\n"
    "Boot000D  Inactive Linux\tHD(1,GPT,0)/File(\\EFI\\linux.efi)\n"
)


@unittest.skipUnless(QS, "requires Quickshell")
class BootEntriesTest(unittest.TestCase):
    def test_search_and_reboot_sequence(self):
        authorization = "pkexec --disable-internal-agent efibootmgr --bootnext 000A"
        restart = "systemctl --check-inhibitors=yes reboot"
        cases = [
            (0, 0, [authorization, restart]),
            (126, 0, [authorization]),
            (1, 0, [authorization, "notify-send Could not set the next boot target"]),
            (0, 1, [authorization, restart, "notify-send Could not restart The chosen system is still set for the next boot."]),
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            services = path / "services"
            commands = path / "bin"
            services.mkdir()
            commands.mkdir()
            os.symlink(shutil.which("env"), commands / "env")
            shutil.copyfile(ROOT / "services/BootEntries.qml", services / "BootEntries.qml")
            (services / "Translation.qml").write_text(
                'pragma Singleton\nimport Quickshell\nSingleton { function tr(message) { return message; } }\n'
            )
            shell = path / "shell.qml"
            shell.write_text("""import QtQuick
import Quickshell
import qs.services

ShellRoot {
    Connections {
        target: BootEntries
        function onEntriesChanged() {
            if (BootEntries.search("").map(entry => entry.id).join() !== "0001,000A"
                || BootEntries.search("WINDOWS")[0]?.name !== "Windows Boot Manager"
                || BootEntries.search(" cachyos ")[0]?.id !== "0001"
                || BootEntries.search("limine").length
                || BootEntries.parseEntries("Boot000A* Windows\tHD(2,GPT,0)").length) {
                Qt.exit(1);
                return;
            }
            BootEntries.rebootInto("0000");
            BootEntries.rebootInto("000A");
            BootEntries.rebootInto("000A");
            settle.start();
        }
    }

    Timer { id: settle; interval: 600; onTriggered: Qt.exit(0) }
}
""")
            for name, body in {
                "efibootmgr": 'printf "%s" "$BOOT_FIXTURE"',
                "pkexec": 'printf "pkexec %s\\n" "$*" >> "$CALLS"; exit "$AUTH_STATUS"',
                "systemctl": 'printf "systemctl %s\\n" "$*" >> "$CALLS"; exit "$REBOOT_STATUS"',
                "notify-send": 'printf "notify-send %s\\n" "$*" >> "$CALLS"',
            }.items():
                command = commands / name
                command.write_text(f"#!/bin/sh\n{body}\n")
                command.chmod(0o755)

            calls = path / "calls"
            env = dict(os.environ, PATH=str(commands), XDG_RUNTIME_DIR=str(path),
                       QT_QPA_PLATFORM="offscreen", BOOT_FIXTURE=FIRMWARE, CALLS=str(calls))
            env.pop("WAYLAND_DISPLAY", None)
            for auth_status, reboot_status, expected in cases:
                with self.subTest(auth_status=auth_status, reboot_status=reboot_status):
                    calls.write_text("")
                    result = subprocess.run(
                        [QS, "-p", str(shell)], capture_output=True, text=True, timeout=10,
                        env=dict(env, AUTH_STATUS=str(auth_status), REBOOT_STATUS=str(reboot_status)),
                    )
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertEqual(calls.read_text().splitlines(), expected)
