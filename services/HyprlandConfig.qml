pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.services

Singleton {
    id: root
    signal reloaded()

    readonly property string configuratorScriptPath: Quickshell.shellPath("scripts/hyprland/hyprconfigurator.py")
    readonly property string shellOverridesPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/shellOverrides/main.lua`)
    readonly property string animOverridesPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/shellOverrides/animations.lua`)
    readonly property string idleConfiguratorScriptPath: Quickshell.shellPath("scripts/hyprland/hypridleconfigurator.py")
    readonly property string hypridlePath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hypridle.conf`)

    readonly property string gameModeStashPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/shellOverrides/gamemode.json`)

    // Every edit rewrites the whole overrides file, so they run one at a time:
    // parallel runs would undo each other. Values changed while an edit is running
    // are merged into the next one, where the last value of a key wins.
    property var pendingJobs: []

    function queueEdits(edits) {
        if (Object.keys(edits).length === 0) return
        const last = root.pendingJobs[root.pendingJobs.length - 1]
        if (last?.edits) Object.assign(last.edits, edits)
        else root.pendingJobs.push({ edits: Object.assign({}, edits) })
        root.runNextJob()
    }

    function queueCommand(command) {
        root.pendingJobs.push({ command: command })
        root.runNextJob()
    }

    function runNextJob() {
        if (jobProc.running || root.pendingJobs.length === 0) return
        const job = root.pendingJobs.shift()
        jobProc.command = job.command ?? root.editCommand(job.edits)
        jobProc.running = true
    }

    // A null value removes the override
    function editCommand(edits) {
        let args = ["python3", root.configuratorScriptPath, "--file", root.shellOverridesPath]
        for (let key in edits) {
            if (edits[key] === null) args.push("--reset", key)
            else args.push("--set", key, edits[key])
        }
        return args
    }

    Process {
        id: jobProc
        onRunningChanged: if (!running) Qt.callLater(root.runNextJob)
    }

    property var pendingIdle: null

    function setIdle(lock: int, screenOff: int, suspend: int) {
        root.pendingIdle = [lock, screenOff, suspend].map(String)
        root.runNextIdle()
    }

    function runNextIdle() {
        if (idleProc.running || root.pendingIdle === null) return
        const [lock, screenOff, suspend] = root.pendingIdle
        root.pendingIdle = null
        idleProc.command = [
            "bash", "-c", 'python3 "$@"; pkill -x hypridle; sleep 0.3; setsid -f hypridle >/dev/null 2>&1', "idle",
            root.idleConfiguratorScriptPath,
            "--file", root.hypridlePath,
            "--lock", lock,
            "--screen-off", screenOff,
            "--suspend", suspend
        ]
        idleProc.running = true
    }

    Process {
        id: idleProc
        onRunningChanged: if (!running) Qt.callLater(root.runNextIdle)
    }

    function set(key: string, value: var) {
        root.queueEdits({ [key]: String(value) })
    }

    function setMany(entries: var) {
        const edits = {}
        for (let key in entries) edits[key] = String(entries[key])
        root.queueEdits(edits)
    }

    function reset(key: string) {
        root.queueEdits({ [key]: null })
    }

    function resetMany(keys: list<string>) {
        const edits = {}
        for (let i = 0; i < keys.length; i++) edits[keys[i]] = null
        root.queueEdits(edits)
    }

    readonly property var gameModeValues: ({
        "animations:enabled": "0",
        "decoration:shadow:enabled": "0",
        "decoration:blur:enabled": "0",
        "general:gaps_in": "0",
        "general:gaps_out": "0",
        "general:border_size": "1",
        "decoration:rounding": "0",
        "general:allow_tearing": "1"
    })
    property bool gameMode: false

    // Turning it on stashes the user's own values, turning it off puts them back
    function setGameMode(enable: bool) {
        if (root.gameMode === enable) return
        root.gameMode = enable
        root.queueCommand(enable
            ? root.editCommand(root.gameModeValues).concat("--stash", root.gameModeStashPath)
            : root.editCommand({}).concat("--restore", root.gameModeStashPath))
    }

    // The stash exists for as long as game mode is on, also across restarts
    FileView {
        path: root.gameModeStashPath
        printErrors: false
        onLoaded: root.gameMode = true
    }

    readonly property string borderActiveKey: "general:col:active_border"
    readonly property string borderInactiveKey: "general:col:inactive_border"

    // Hyprland wants rgba(RRGGBBAA) without a leading '#'. Only the RGB of the
    // palette color is kept: some Appearance colors carry an alpha that encodes
    // a layer opacity inside the shell, which has nothing to do with a border.
    function toHyprColor(color, opacity) {
        const c = Qt.color(color)
        const hex = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0")
        return `rgba(${hex(c.r)}${hex(c.g)}${hex(c.b)}${hex(opacity)})`
    }

    // Custom window border colors, or {} when the option is off so the colors
    // matugen writes to hyprland/colors.lua keep applying. Roles are resolved
    // here rather than stored as colors, so the borders follow the wallpaper.
    function borderColorEntries() {
        const opts = Config.options?.hyprland?.general?.borderColor
        if (WM.compositor !== "hyprland" || !Config.ready || !opts?.enable) return ({})
        let entries = ({})
        entries[root.borderActiveKey] = root.toHyprColor(
            Appearance.getColorFromName(opts.activeRole), opts.activeOpacity)
        entries[root.borderInactiveKey] = root.toHyprColor(
            Appearance.getColorFromName(opts.inactiveRole), opts.inactiveOpacity)
        return entries
    }

    // Also called by MaterialThemeLoader on every palette change.
    function applyBorderColors() {
        const entries = root.borderColorEntries()
        if (Object.keys(entries).length > 0) root.setMany(entries)
    }

    function resetBorderColors() {
        if (WM.compositor !== "hyprland") return
        root.resetMany([root.borderActiveKey, root.borderInactiveKey])
    }

    function setAnimPreset(preset: string) {
        root.queueCommand([
            "python3", root.configuratorScriptPath,
            "--anim-preset", preset,
            "--anim-file", root.animOverridesPath
        ])
        root.queueCommand(["hyprctl", "reload"])
    }

    // The palette can be loaded before the config, in which case the first
    // apply from MaterialThemeLoader was skipped.
    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) root.applyBorderColors()
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name == "configreloaded") {
                root.reloaded()
            }
        }
    }
}