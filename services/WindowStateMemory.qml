pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.modules.common
import qs.modules.common.functions

/**
 * Remembers the last geometry and presentation state of Hyprland windows.
 * The stable identity is the window's initial class and initial title, rather
 * than its address, because addresses change when an application is reopened.
 */
Singleton {
    id: root

    readonly property string statePath: FileUtils.trimFileProtocol(`${Directories.state}/user/hyprland-window-states.json`)
    property var savedStates: ({})
    property var liveWindows: ({})
    property bool initialized: false
    property bool stateLoaded: false
    property bool pendingSave: false
    property var restoreQueue: []

    function enabled() {
        return WM.compositor === "hyprland" && Config.ready &&
            (Config.options.hyprland.windowStateMemory?.enable ?? true)
    }

    function identity(win) {
        const app = String(win.initialClass || win.class || "").trim()
        const title = String(win.initialTitle || win.title || "").trim()
        if (!app && !title) return ""
        return `${app}\u0000${title}`
    }

    function normalizedState(win) {
        const at = Array.isArray(win.at) ? win.at : [0, 0]
        const size = Array.isArray(win.size) ? win.size : [0, 0]
        return {
            app: String(win.initialClass || win.class || ""),
            title: String(win.initialTitle || win.title || ""),
            x: Number(at[0]) || 0,
            y: Number(at[1]) || 0,
            width: Number(size[0]) || 0,
            height: Number(size[1]) || 0,
            floating: Boolean(win.floating),
            fullscreen: Number(win.fullscreen) > 0,
            monitor: String(win.monitor || "")
        }
    }

    function remember(win) {
        const key = identity(win)
        if (!key || !win.address) return
        const next = Object.assign({}, root.savedStates)
        next[key] = root.normalizedState(win)
        root.savedStates = next
        root.pendingSave = true
        saveTimer.restart()
    }

    function validAddress(address) {
        return /^0x[0-9a-f]+$/i.test(String(address || ""))
    }

    function queueRestore(win, state) {
        if (!validAddress(win.address) || !state) return
        const address = String(win.address)
        const target = `address:${address}`
        const commands = []

        if (state.floating && !Boolean(win.floating))
            commands.push(["hyprctl", "dispatch", "setfloating", target])
        if (!state.floating && Boolean(win.floating))
            commands.push(["hyprctl", "dispatch", "settiled", target])
        if (state.floating && state.width > 0 && state.height > 0)
            commands.push(["hyprctl", "dispatch", "resizewindowpixel", `exact ${state.width} ${state.height},${target}`])
        if (state.floating)
            commands.push(["hyprctl", "dispatch", "movewindowpixel", `exact ${state.x} ${state.y},${target}`])
        if (state.fullscreen)
            commands.push(["hyprctl", "dispatch", "fullscreen", `1,${target}`])
        if (!state.fullscreen && Number(win.fullscreen) > 0)
            commands.push(["hyprctl", "dispatch", "fullscreen", `0,${target}`])

        if (commands.length === 0) return
        root.restoreQueue = root.restoreQueue.concat(commands)
        root.restoring[address] = true
        restoreTimer.restart()
    }

    property var restoring: ({})

    function rescan() {
        if (!root.enabled() || !initialized || !stateLoaded || clientProc.running) return
        clientProc.running = true
    }

    function handleClients(clients) {
        const nextLive = {}
        for (const win of clients) {
            if (!win.address) continue
            const address = String(win.address)
            nextLive[address] = win
            const previous = root.liveWindows[address]
            const key = root.identity(win)
            if (!previous) {
                const state = root.savedStates[key]
                if (state && !root.restoring[address]) {
                    root.queueRestore(win, state)
                } else if (!state) {
                    root.remember(win)
                }
            } else if (!root.restoring[address]) {
                // Continuously update the last known state, including manual
                // moves, resizes, fullscreen and floating-mode changes.
                root.remember(win)
            }
        }
        root.liveWindows = nextLive
    }

    function initialize() {
        if (root.initialized) return
        root.initialized = true
        Quickshell.execDetached(["mkdir", "-p", FileUtils.trimFileProtocol(`${Directories.state}/user`)])
        stateFile.reload()
        Qt.callLater(root.rescan)
    }

    Timer {
        id: scanTimer
        interval: 120
        repeat: false
        onTriggered: root.rescan()
    }

    Timer {
        id: saveTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (!root.pendingSave) return
            root.pendingSave = false
            stateFile.setText(JSON.stringify(root.savedStates, null, 2))
        }
    }

    Timer {
        id: restoreTimer
        interval: 45
        repeat: true
        running: root.restoreQueue.length > 0
        onTriggered: {
            if (root.restoreQueue.length === 0) {
                restoreTimer.stop()
                return
            }
            const command = root.restoreQueue[0]
            root.restoreQueue = root.restoreQueue.slice(1)
            Quickshell.execDetached(command)
            if (root.restoreQueue.length === 0) {
                restoreTimer.stop()
                scanTimer.restart()
                restoreFinishedTimer.restart()
            }
        }
    }

    Timer {
        id: restoreFinishedTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.restoring = ({})
            root.rescan()
        }
    }

    FileView {
        id: stateFile
        path: Qt.resolvedUrl(root.statePath)
        onLoaded: {
            root.stateLoaded = true
            try {
                const parsed = JSON.parse(stateFile.text())
                root.savedStates = parsed && typeof parsed === "object" ? parsed : ({})
            } catch (error) {
                console.warn("[WindowStateMemory] Invalid state file:", error)
                root.savedStates = ({})
            }
            Qt.callLater(root.rescan)
        }
        onLoadFailed: error => {
            root.stateLoaded = true
            if (error === FileViewError.FileNotFound) {
                root.savedStates = ({})
                stateFile.setText("{}")
            } else {
                console.warn("[WindowStateMemory] Failed to load state file:", error)
            }
            Qt.callLater(root.rescan)
        }
    }

    Process {
        id: clientProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            id: clientsCollector
            onStreamFinished: {
                try {
                    root.handleClients(JSON.parse(clientsCollector.text))
                } catch (error) {
                    console.warn("[WindowStateMemory] Failed to parse clients:", error)
                }
            }
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) root.initialize()
        }
    }

    Connections {
        target: Hyprland
        enabled: root.initialized && WM.compositor === "hyprland"
        function onRawEvent(event) {
            if (!root.enabled()) return
            const name = String(event.name || "")
            if (name === "closewindow") {
                const address = String(event.data || "").split(",")[0]
                if (root.liveWindows[address]) root.remember(root.liveWindows[address])
            }
            if (["openwindow", "closewindow", "movewindow", "changefloatingmode",
                 "fullscreen", "windowtitle", "activewindow"].includes(name)) {
                scanTimer.restart()
            }
        }
    }
}
