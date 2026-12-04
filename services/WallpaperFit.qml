pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Wallpaper fit: the background normally crops every wallpaper to fill the screen. Auto (the default,
 * background.fitMode) fills unless that cuts off more than 20% of the image, else shows it whole over a
 * blurred copy. A fit picked for one wallpaper (Super+Alt+F) is remembered in wallpaper_fit.json.
 * The fitted picture is a screen-sized file made by kpopping_bridge.py fit-render; Background.qml shows
 * shown(path) instead of the wallpaper itself.
 */
Singleton {
    id: root

    readonly property string bridge: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/kpopping/kpopping_bridge.py`
    readonly property var cycle: ["fill", "fit", "center", "stretch"]
    readonly property var names: ({ auto: "Auto", fill: "Fill (crop to the screen)", fit: "Fit (whole image)", center: "Center (original size)", stretch: "Stretch" })
    readonly property string defaultMode: Config.options.background.fitMode || "auto"

    property var overrides: ({})   // path -> fill | fit | center | stretch
    property var rendered: ({})    // "mode|WxH|path" -> file to show ("" = the wallpaper itself)
    property var _pending: ({})
    property var _last: ({})       // screen -> what it showed last (kept while a new fit renders)

    function modeFor(path) {
        return root.overrides[path] || root.defaultMode;
    }

    // What the background on a screen of w×h (physical pixels) shows for this wallpaper.
    function shown(path, w, h, screenName) {
        if (!path || !w || !h)
            return path;
        const mode = root.modeFor(path);
        if (mode === "fill")
            return root._remember(screenName, path);
        const key = `${mode}|${w}x${h}|${path}`;
        const hit = root.rendered[key];
        if (hit !== undefined)
            return root._remember(screenName, hit || path);
        Qt.callLater(root._render, key, path, mode, `${w}x${h}`);
        // shortcut: a screen that never showed anything shows the plain file until the fit is ready
        return root._last[screenName] ?? path;
    }

    function _remember(screenName, file) {
        root._last[screenName] = file;   // plain JS write: no notify, nothing to re-evaluate
        return file;
    }

    function _render(key, path, mode, size) {
        if (root._pending[key])
            return;
        root._pending[key] = true;
        const proc = renderComponent.createObject(root, { key: key });
        proc.exec(["python3", root.bridge, "fit-render", FileUtils.trimFileProtocol(path), mode, size]);
    }

    Component {
        id: renderComponent
        Process {
            id: proc
            property string key
            stdout: StdioCollector {
                onStreamFinished: {
                    let out = { path: "" };
                    try {
                        out = JSON.parse(text);
                    } catch (e) {}
                    if (out.error)
                        console.warn("[WallpaperFit]", out.error);
                    const next = Object.assign({}, root.rendered);
                    next[proc.key] = out.path || "";
                    root.rendered = next;
                    delete root._pending[proc.key];
                    proc.destroy();
                }
            }
        }
    }

    // ── per-wallpaper choice ───────────────────────────────────────────
    function setFor(path, mode) {
        if (!path)
            return;
        const next = Object.assign({}, root.overrides);
        if (mode)
            next[path] = mode;
        else
            delete next[path];
        root.overrides = next;
        fitFile.setText(JSON.stringify(next, null, 2));
    }

    // A preview saved into the library keeps the fit picked for it.
    function move(from, to) {
        if (!from || !root.overrides[from])
            return;
        const mode = root.overrides[from];
        root.setFor(from, "");
        if (to)
            root.setFor(to, mode);
    }

    // Steps the given (default: current) wallpaper through Fill → Fit → Center → Stretch.
    // Starts from what Auto picked for it, so the first press always changes what you see.
    function next(path) {
        path = path || Wallpapers.previewPath || Config.options.background.wallpaperPath;
        if (!path)
            return "";
        let current = root.modeFor(path);
        if (current === "auto") {
            const shownFit = Object.keys(root.rendered).some(k => k.endsWith("|" + path) && k.startsWith("auto|") && root.rendered[k]);
            current = shownFit ? "fit" : "fill";
        }
        const mode = root.cycle[(root.cycle.indexOf(current) + 1) % root.cycle.length];
        root.setFor(path, mode);
        root._notify(Translation.tr("Wallpaper fit: %1").arg(root.names[mode]));
        return mode;
    }

    function reset(path) {
        path = path || Wallpapers.previewPath || Config.options.background.wallpaperPath;
        root.setFor(path, "");
        root._notify(Translation.tr("Wallpaper fit: back to %1").arg(root.names[root.defaultMode] || root.defaultMode));
    }

    function _notify(text) {
        Quickshell.execDetached(["notify-send", "-a", "Wallpaper", "-t", "1500", "-h", "string:x-canonical-private-synchronous:wallpaper-fit", text]);
    }

    FileView {
        id: fitFile
        path: `${Directories.shellConfig}/wallpaper_fit.json`
        printErrors: false
        onLoaded: {
            try {
                root.overrides = JSON.parse(text()) || {};
            } catch (e) {
                root.overrides = {};
            }
        }
    }

    CompositorGlobalShortcut {
        name: "wallpaperFitNext"
        description: "Wallpaper: step the fit (Fill, Fit, Center, Stretch)"
        onPressed: root.next()
    }

    CompositorGlobalShortcut {
        name: "wallpaperFitReset"
        description: "Wallpaper: forget this wallpaper's fit"
        onPressed: root.reset()
    }

    IpcHandler {
        target: "wallpaperFit"
        function next(): string {
            return root.next();
        }
        function reset(): void {
            root.reset();
        }
    }
}
