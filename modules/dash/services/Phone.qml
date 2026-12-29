pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// KDE Connect: reachable devices, selected device battery, and a few actions.
Singleton {
    id: root

    property string deviceId: ""
    property string name: ""
    property bool reachable: false
    property int battery: -1
    property bool charging: false
    property var devices: []

    readonly property bool available: deviceId !== "" && reachable
    readonly property bool hasMultipleDevices: devices.length > 1
    readonly property int deviceIndex: Math.max(0, devices.findIndex(d => d.id === deviceId))

    Process {
        id: listProc
        command: ["kdeconnect-cli", "-a", "--id-name-only"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = [];
                for (const rawLine of text.split("\n")) {
                    const line = rawLine.trim();
                    if (line.length === 0) continue;
                    const i = line.indexOf(" ");
                    if (i <= 0) continue;
                    parsed.push({
                        id: line.slice(0, i),
                        name: line.slice(i + 1).trim(),
                    });
                }
                root.devices = parsed;
                if (parsed.length === 0) {
                    root.deviceId = "";
                    root.name = "";
                    root.reachable = false;
                    root.battery = -1;
                    root.charging = false;
                    return;
                }
                const selected = parsed.find(d => d.id === root.deviceId) ?? parsed[0];
                root.selectDevice(selected.id);
            }
        }
    }

    Process {
        id: batProc
        property string requestedDeviceId: ""
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                if (batProc.requestedDeviceId !== root.deviceId) return;
                const l = text.trim().split("\n");
                const c = parseInt((l[0] ?? "").replace(/^i\s+/, ""));
                root.battery = isNaN(c) ? -1 : c;
                root.charging = (l[1] ?? "").includes("true");
            }
        }
    }

    function refreshBattery() {
        if (!root.available) return;
        batProc.command = [
            "busctl", "--user", "get-property", "org.kde.kdeconnect",
            "/modules/kdeconnect/devices/" + root.deviceId + "/battery",
            "org.kde.kdeconnect.device.battery", "charge", "isCharging"
        ];
        batProc.requestedDeviceId = root.deviceId;
        if (batProc.running) batProc.running = false;
        batProc.running = true;
    }

    function selectDevice(id) {
        const match = root.devices.find(d => d.id === id);
        if (!match) return;
        const changed = root.deviceId !== match.id;
        root.deviceId = match.id;
        root.name = match.name;
        root.reachable = true;
        if (changed) {
            root.battery = -1;
            root.charging = false;
        }
        root.refreshBattery();
    }

    function nextDevice() {
        if (root.devices.length < 2) return;
        const index = root.devices.findIndex(d => d.id === root.deviceId);
        const next = root.devices[(index + 1 + root.devices.length) % root.devices.length];
        if (next) root.selectDevice(next.id);
    }

    Timer {
        interval: 60000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!listProc.running) listProc.running = true
    }

    function ring() {
        if (available)
            Quickshell.execDetached(["kdeconnect-cli", "-d", deviceId, "--ring"]);
    }
    function ping() {
        if (available)
            Quickshell.execDetached(["kdeconnect-cli", "-d", deviceId, "--ping-msg", "👋 from Prism"]);
    }
    function sendClipboard() {
        if (available)
            Quickshell.execDetached(["sh", "-c", "kdeconnect-cli -d \"$1\" --share-text \"$(wl-paste -n)\"", "kc", deviceId]);
    }
    function sendFile() {
        if (available)
            Quickshell.execDetached(["sh", "-c", "f=$(zenity --file-selection --title='Send to phone') && kdeconnect-cli -d \"$1\" --share \"$f\"", "kc", deviceId]);
    }
}
