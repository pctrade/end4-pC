pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Where you dragged auto-placed desktop widgets, per wallpaper and screen (widget_positions.json):
 * { "<wallpaper>": { "<screen>": { "<widget>": [x, y] } } }. WidgetsLoader puts them back when that
 * wallpaper is set again; the other widgets are auto-placed around them.
 */
Singleton {
    id: root

    property var positions: ({})

    // The wallpaper you chose (or are previewing), not the fitted copy on screen.
    readonly property string currentWallpaper: Wallpapers.previewPath || Config.options.background.wallpaperPath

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

    // Forget every dragged widget on this wallpaper: they all go back to auto placement.
    function reset(wallpaper) {
        wallpaper = wallpaper || root.currentWallpaper;
        if (!root.positions[wallpaper])
            return;
        const next = Object.assign({}, root.positions);
        delete next[wallpaper];
        root._save(next);
    }

    function _save(next) {
        root.positions = next;
        file.setText(JSON.stringify(next, null, 2));
    }

    FileView {
        id: file
        path: `${Directories.shellConfig}/widget_positions.json`
        printErrors: false
        onLoaded: {
            try {
                root.positions = JSON.parse(text()) || {};
            } catch (e) {
                root.positions = {};
            }
        }
    }

    IpcHandler {
        target: "widgetPositions"
        function reset(): void {
            root.reset();
        }
    }
}
