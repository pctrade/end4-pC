pragma Singleton

import qs
import QtQuick
import Quickshell

Singleton {
    id: root

    function runSystemUpdate() {
        Quickshell.execDetached([
            "kitty", "--hold",
            "fish", "-i", "-l", "-c",
            "if type -q yay; yay -Syu --combinedupgrade=false; else if type -q paru; paru -Syu; else; sudo pacman -Syu; end"
        ])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    readonly property string updateScriptPath: Quickshell.shellPath("scripts/update-dots.sh")
    readonly property string backupsDir: `${Quickshell.env("HOME")}/.config/quickshell/backups`
    property bool askingBackup: false

    // Updating replaces the whole shell folder, so ask about a backup first
    function askUpdateDots() {
        root.askingBackup = true
    }

    // No backup is made when backupName is empty
    function runUpdateDots(backupName = "") {
        root.askingBackup = false
        const backupArgs = backupName !== "" ? ["--backup", backupName] : []
        Quickshell.execDetached(["kitty", "--hold", "bash", root.updateScriptPath, ...backupArgs])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    Connections {
        target: GlobalStates
        function onSettingsOpenChanged() {
            if (!GlobalStates.settingsOpen) root.askingBackup = false
        }
    }
}
