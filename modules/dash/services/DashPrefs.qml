pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Single source of truth for the dashboard's OUTER shell:
//  - panel size
//  - tab rail position (left / right / top / bottom / hidden) and labels
// The edit-mode buttons, the resize grip and the IPC commands all call the
// same functions below, so inside and outside control always agree.
Singleton {
    id: root

    // Defaults == the current look, so nothing changes until you touch it.
    property int panelW: 1260
    property int panelH: 760
    property string railPos: "left"      // left | right | top | bottom | hidden
    property string lastRail: "left"     // remembered for railToggle()
    property bool railLabels: true

    readonly property bool railHidden: railPos === "hidden"
    readonly property bool railVertical: railPos === "left" || railPos === "right"

    readonly property var railPositions: ["left", "right", "top", "bottom", "hidden"]
    readonly property var sizePresets: ({
        "S": [820, 520],
        "M": [1040, 640],
        "L": [1260, 760]
    })

    readonly property int minW: 640
    readonly property int minH: 420

    FileView {
        id: store
        path: Quickshell.statePath("dashboard-prefs.json")
        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function load() {
        let d = {};
        try { d = JSON.parse(store.text()); } catch (e) {}

        if (typeof d.panelW === "number") panelW = clamp(Math.round(d.panelW), minW, 3000);
        if (typeof d.panelH === "number") panelH = clamp(Math.round(d.panelH), minH, 2000);
        if (railPositions.indexOf(d.railPos) >= 0) railPos = d.railPos;
        if (railPositions.indexOf(d.lastRail) >= 0 && d.lastRail !== "hidden") lastRail = d.lastRail;
        if (typeof d.railLabels === "boolean") railLabels = d.railLabels;
    }

    function save() {
        store.setText(JSON.stringify({
            panelW: panelW,
            panelH: panelH,
            railPos: railPos,
            lastRail: lastRail,
            railLabels: railLabels
        }, null, 2));
    }

    // ---- size ----
    // Live update while dragging; call save() when the drag ends.
    function setSize(w, h) {
        panelW = clamp(Math.round(w), minW, 3000);
        panelH = clamp(Math.round(h), minH, 2000);
    }

    function applySizePreset(name) {
        const p = sizePresets[String(name).toUpperCase()];
        if (!p)
            return false;
        setSize(p[0], p[1]);
        save();
        return true;
    }

    // ---- tab rail ----
    function setRail(pos) {
        if (railPositions.indexOf(pos) < 0)
            return false;
        if (pos !== "hidden")
            lastRail = pos;
        railPos = pos;
        save();
        return true;
    }

    function toggleRail() {
        setRail(railHidden ? lastRail : "hidden");
    }

    function cycleRail() {
        const visible = ["left", "top", "right", "bottom"];
        const i = visible.indexOf(railPos);
        setRail(visible[(i + 1) % visible.length]);
    }

    function setLabels(on) {
        railLabels = !!on;
        save();
    }

    function resetPrefs() {
        panelW = 1260;
        panelH = 760;
        railPos = "left";
        lastRail = "left";
        railLabels = true;
        save();
    }

    Component.onCompleted: load()

    // Outside control:  qs -p Scripts/dash ipc call dashui <function> [args]
    IpcHandler {
        target: "dashui"

        function size(w: int, h: int): void {
            root.setSize(w, h);
            root.save();
        }

        function sizePreset(name: string): void {
            root.applySizePreset(name);
        }

        function rail(pos: string): void {
            root.setRail(pos);
        }

        function railToggle(): void {
            root.toggleRail();
        }

        function railCycle(): void {
            root.cycleRail();
        }

        function labels(on: bool): void {
            root.setLabels(on);
        }

        function reset(): void {
            root.resetPrefs();
        }

        function get(): string {
            return JSON.stringify({
                panelW: root.panelW,
                panelH: root.panelH,
                railPos: root.railPos,
                railLabels: root.railLabels
            });
        }
    }
}
