pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * Detects whether any drawing tablet is currently connected and reacts live
 * to input device hot-plug events via udevadm monitor.
 */
Singleton {
    id: root

    property var tablets: []
    property bool checked: false
    readonly property bool connected: root.tablets.length > 0

    readonly property string detectScriptPath: Quickshell.shellPath("scripts/input/detect_tablets.py")

    function refresh() {
        if (WM.compositor === "hyprland") {
            hyprDetectProc.running = false
            hyprDetectProc.running = true
        } else {
            udevDetectProc.running = false
            udevDetectProc.running = true
        }
    }

    Component.onCompleted: root.refresh()

    Timer {
        id: refreshDebounce
        // USB tablets create multiple input nodes in quick succession; wait briefly
        // so both udev and the compositor finish registering the device.
        interval: 400
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: udevMonitor
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=input"]
        stdout: SplitParser {
            onRead: data => {
                if (/\b(add|remove|change)\b/.test(data)) {
                    refreshDebounce.restart()
                }
            }
        }
    }

    Process {
        id: hyprDetectProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    const raw = Array.isArray(parsed?.tablets) ? parsed.tablets : []
                    const names = []
                    const seen = new Set()
                    for (const t of raw) {
                        const name = String(t?.name ?? "").trim()
                        if (name !== "" && !seen.has(name)) {
                            seen.add(name)
                            names.push(name)
                        }
                    }
                    root.tablets = names
                } catch (e) {
                    console.log("[DrawingTablet] Failed to parse hyprctl devices:", e)
                }
                root.checked = true
            }
        }
    }

    Process {
        id: udevDetectProc
        command: ["python3", root.detectScriptPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    root.tablets = Array.isArray(parsed) ? parsed : []
                } catch (e) {
                    console.log("[DrawingTablet] Failed to parse detect_tablets output:", e)
                }
                root.checked = true
            }
        }
    }
}
