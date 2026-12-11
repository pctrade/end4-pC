pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var entries: []

    function parseEntries(output) {
        const current = output.match(/^BootCurrent:[ \t]*([0-9a-f]{4})[ \t]*$/im);
        if (!current)
            return [];

        const currentId = current[1].toUpperCase();
        const entries = [];
        for (const line of output.split("\n")) {
            const match = line.match(/^Boot([0-9a-f]{4})\*[ \t]+(.+?)\t(.+)$/i);
            if (!match)
                continue;

            const id = match[1].toUpperCase();
            const name = match[2].trim();
            const device = match[3].trim();
            if (id !== currentId && name && name.toLowerCase() !== "uefi os" && /(?:^|\/)HD\(/i.test(device))
                entries.push({ id, name });
        }
        return entries;
    }

    function search(query) {
        const name = query.trim().toLowerCase();
        return root.entries.filter(entry => entry.name.toLowerCase().includes(name));
    }

    function refresh() {
        discover.running = true;
    }

    function rebootInto(id) {
        if (setBootNext.running || reboot.running || !/^[0-9A-F]{4}$/.test(id) || !root.entries.some(entry => entry.id === id))
            return;

        setBootNext.command = ["env", "pkexec", "--disable-internal-agent", "efibootmgr", "--bootnext", id];
        setBootNext.running = true;
    }

    Component.onCompleted: root.refresh()

    Process {
        id: discover
        command: ["env", "efibootmgr", "--verbose"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: bootOutput }
        onExited: (code, status) => {
            root.entries = code === 0 && status === 0 ? root.parseEntries(bootOutput.text) : [];
        }
    }

    Process {
        id: setBootNext
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                reboot.running = true;
            } else if (code !== 126 || status !== 0) {
                Quickshell.execDetached(["notify-send", Translation.tr("Could not set the next boot target")]);
            }
        }
    }

    Process {
        id: reboot
        command: ["env", "systemctl", "--check-inhibitors=yes", "reboot"]
        environment: ({ SYSTEMCTL_SKIP_AUTO_KEXEC: "1", SYSTEMCTL_SKIP_AUTO_SOFT_REBOOT: "1" })
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                Quickshell.execDetached(["notify-send", Translation.tr("Could not restart"), Translation.tr("The chosen system is still set for the next boot.")]);
        }
    }
}
