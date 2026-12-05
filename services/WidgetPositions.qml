pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Where you dragged auto-placed desktop widgets, per wallpaper and screen (widget_positions.json):
 * { "<wallpaper>": { "<screen>": { "<widget>": [x, y] }, "_look": { "<widget>": { sizeMode, vertical, ... } },
 *   "_enabled": { "<widget>": true|false } } }.
 * WidgetsLoader puts them back when that wallpaper is set again; the other widgets are auto-placed around
 * them. The look (size, orientation) is per wallpaper, not per screen, since the config is shared.
 */
Singleton {
    id: root

    property var positions: ({})

    // The wallpaper the background shows (as Background.qml picks it), not the fitted copy. Not config.json
    // alone: that only gets the new path once switchwall.sh finishes, after the background has switched.
    readonly property string currentWallpaper: Wallpapers.previewPath || Wallpapers.confirmedPath || Config.options.background.wallpaperPath

    function get(wallpaper, screen, widget) {
        return root.positions[wallpaper]?.[screen]?.[widget] ?? null;
    }

    function set(wallpaper, screen, widget, xy) {
        if (!wallpaper || !screen)
            return;
        const next = JSON.parse(JSON.stringify(root.positions));
        next[wallpaper] = next[wallpaper] ?? {};
        next[wallpaper][screen] = next[wallpaper][screen] ?? {};
        next[wallpaper][screen][widget] = xy.map(Math.round);
        root._save(next);
    }

    function getLook(wallpaper, widget) {
        return root.positions[wallpaper]?._look?.[widget] ?? null;
    }

    function setLook(wallpaper, widget, look) {
        if (!wallpaper || JSON.stringify(root.getLook(wallpaper, widget)) === JSON.stringify(look))
            return;
        const next = JSON.parse(JSON.stringify(root.positions));
        next[wallpaper] = next[wallpaper] ?? {};
        next[wallpaper]._look = next[wallpaper]._look ?? {};
        next[wallpaper]._look[widget] = look;
        root._save(next);
    }

    // which widgets are switched on for this wallpaper
    function getEnabled(wallpaper) {
        return root.positions[wallpaper]?._enabled ?? null;
    }

    function setEnabled(wallpaper, enabled) {
        if (!wallpaper || JSON.stringify(root.getEnabled(wallpaper)) === JSON.stringify(enabled))
            return;
        const next = JSON.parse(JSON.stringify(root.positions));
        next[wallpaper] = next[wallpaper] ?? {};
        next[wallpaper]._enabled = enabled;
        root._save(next);
    }

    // Carry a wallpaper's spots, look and widget choice over to another file ("" = forget them), e.g. from a
    // previewed temporary copy to the saved wallpaper.
    function move(from, to) {
        if (!from || from === to || !root.positions[from])
            return;
        const next = Object.assign({}, root.positions);
        if (to)
            next[to] = next[from];
        delete next[from];
        root._save(next);
    }

    // Forget every dragged widget on this wallpaper: they all go back to auto placement.
    function reset(wallpaper) {
        wallpaper = wallpaper || root.currentWallpaper;
        if (!root.positions[wallpaper])
            return;
        const next = Object.assign({}, root.positions);
        delete next[wallpaper];
        root._save(next);
    }

    // Saves before the file has loaded would replace it with just the current wallpaper's entry
    // (the shell re-saves the current set while starting up).
    property bool ready: false
    function _save(next) {
        if (!root.ready)
            return;
        root.positions = next;
        file.setText(JSON.stringify(next, null, 2));
    }

    FileView {
        id: file
        path: `${Directories.shellConfig}/widget_positions.json`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.positions = JSON.parse(text()) || {};
                root.ready = true;
            } catch (e) {
                console.warn("[WidgetPositions] unreadable, not saving over it:", e);
            }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root.ready = true;
        }
    }

    IpcHandler {
        target: "widgetPositions"
        function reset(): void {
            root.reset();
        }
    }
}
