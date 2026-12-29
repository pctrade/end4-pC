
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// Proportional grid with unlimited height.
// EditableCard items must be direct children.
Item {
    id: grid

    required property string layoutId

    property int cols: 12
    property int rows: 16
    property real gap: 8
    property int maxRows: 80

    default property alias slot: content.data

    clip: true

    // Independent edit state for this grid.
    property bool editMode: false
    readonly property bool editing: editMode

    readonly property real cellW:
        (width - gap * (cols - 1)) / cols

    readonly property real cellH:
        (height - gap * (rows - 1)) / rows

    property int usedRows: rows
    property real scrollY: 0
    property real pointerVY: -1
    property Item activeCard: null
    property var startLayout: []

    // Hidden cards are stored separately from layout positions.
    property var hiddenCards: []

    function isHidden(id) {
        return hiddenCards.includes(id);
    }

    function hideCard(id) {
        if (isHidden(id))
            return;

        hiddenCards = [...hiddenCards, id];
        visibilityStore.setText(JSON.stringify(hiddenCards));

        resolve(null);
        refreshUsed();
        save();
    }

    function restoreCard(id) {
        if (!isHidden(id))
            return;

        hiddenCards = hiddenCards.filter(item => item !== id);
        visibilityStore.setText(JSON.stringify(hiddenCards));

        resolve(null);
        refreshUsed();
        save();
    }

    function restoreAll() {
        if (hiddenCards.length === 0)
            return;

        hiddenCards = [];
        visibilityStore.setText("[]");

        resolve(null);
        refreshUsed();
        save();
    }

    readonly property real contentH:
        usedRows * (cellH + gap) - gap

    readonly property real maxScroll:
        Math.max(0, contentH - height)

    onMaxScrollChanged: {
        if (scrollY > maxScroll)
            scrollY = maxScroll;
    }

    function cellX(gx) {
        return gx * (cellW + gap);
    }

    function cellY(gy) {
        return gy * (cellH + gap);
    }

    function spanW(gw) {
        return gw * cellW + (gw - 1) * gap;
    }

    function spanH(gh) {
        return gh * cellH + (gh - 1) * gap;
    }

    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    // Return every card, including hidden cards.
    function allCards() {
        const out = [];

        for (let i = 0; i < content.children.length; i++) {
            const child = content.children[i];

            if (child.cardId !== undefined)
                out.push(child);
        }

        return out;
    }

    // Return visible cards only.
    function cards() {
        return allCards().filter(c => !isHidden(c.cardId));
    }

    function overlap(a, b) {
        return a.gx < b.gx + b.gw
            && b.gx < a.gx + a.gw
            && a.gy < b.gy + b.gh
            && b.gy < a.gy + a.gh;
    }

    // Push colliding visible cards down.
    function resolve(moved) {
        const list = cards();

        for (let guard = 0; guard < 2000; guard++) {
            let hit = false;

            for (let i = 0; i < list.length && !hit; i++) {
                for (let j = i + 1; j < list.length && !hit; j++) {
                    const a = list[i];
                    const b = list[j];

                    if (!overlap(a, b))
                        continue;

                    let low;
                    let high;

                    if (a === moved) {
                        low = a;
                        high = b;
                    } else if (b === moved) {
                        low = b;
                        high = a;
                    } else if (a.gy <= b.gy) {
                        low = a;
                        high = b;
                    } else {
                        low = b;
                        high = a;
                    }

                    high.gy = low.gy + low.gh;
                    hit = true;
                }
            }

            if (!hit)
                break;
        }

        compact(moved);
    }

    // Pull visible cards upward to close gaps.
    function compact(skip) {
        const list = cards().sort(
            (a, b) => a.gy - b.gy || a.gx - b.gx
        );

        for (const c of list) {
            if (c === skip)
                continue;

            while (c.gy > 0) {
                c.gy--;

                if (list.some(o => o !== c && overlap(c, o))) {
                    c.gy++;
                    break;
                }
            }
        }
    }

    function refreshUsed() {
        let b = rows;

        for (const c of cards())
            b = Math.max(b, c.gy + c.gh);

        usedRows = b;
    }

    function snapshot() {
        return cards().map(
            c => [c, c.gx, c.gy, c.gw, c.gh]
        );
    }

    function restore(s) {
        for (const e of s) {
            e[0].gx = e[1];
            e[0].gy = e[2];
            e[0].gw = e[3];
            e[0].gh = e[4];
        }
    }

    // Remember layout when dragging/resizing starts.
    function beginEdit() {
        startLayout = snapshot();
    }

    // Recalculate positions from the original drag snapshot.
    function place(c, x, y, w, h) {
        w = clamp(w, c.minW, cols);
        h = clamp(h, c.minH, maxRows);

        x = clamp(x, 0, cols - w);
        y = clamp(y, 0, maxRows - h);

        if (
            x === c.gx
            && y === c.gy
            && w === c.gw
            && h === c.gh
        )
            return;

        if (startLayout.length > 0)
            restore(startLayout);

        c.gx = x;
        c.gy = y;
        c.gw = w;
        c.gh = h;

        resolve(c);
        refreshUsed();
    }

    function endEdit() {
        compact(null);
        refreshUsed();

        activeCard = null;
        pointerVY = -1;
        startLayout = [];

        save();
    }

    // Save positions of ALL cards, including hidden ones.
    function save() {
        const o = {};

        for (const c of allCards()) {
            o[c.cardId] = [
                c.gx,
                c.gy,
                c.gw,
                c.gh
            ];
        }

        store.setText(JSON.stringify(o));
    }

    // Load visibility and positions without rearranging saved cards.
    function load() {
        try {
            const hidden = JSON.parse(visibilityStore.text());

            hiddenCards = Array.isArray(hidden)
                ? hidden.filter(
                    id => allCards().some(c => c.cardId === id)
                )
                : [];
        } catch (e) {
            hiddenCards = [];
        }

        let saved = {};

        try {
            saved = JSON.parse(store.text());
        } catch (e) {
            saved = {};
        }

        for (const c of allCards()) {
            const s = saved[c.cardId];

            if (Array.isArray(s) && s.length === 4) {
                c.gx = s[0];
                c.gy = s[1];
                c.gw = s[2];
                c.gh = s[3];
            }
        }

        refreshUsed();
    }

    // Reset positions and sizes without restoring hidden cards.
    function reset() {
        for (const c of allCards()) {
            c.gx = c.defaults[0];
            c.gy = c.defaults[1];
            c.gw = c.defaults[2];
            c.gh = c.defaults[3];
        }

        resolve(null);
        refreshUsed();

        scrollY = 0;

        save();
    }
   // Export the complete current grid state.
function exportState() {
    const layout = {};

    for (const c of allCards()) {
        layout[c.cardId] = [
            c.gx,
            c.gy,
            c.gw,
            c.gh
        ];
    }

    return {
        layout: layout,
        hidden: [...hiddenCards],
        scrollY: scrollY
    };
}

// Apply a complete grid snapshot directly.
function applyState(state) {
    if (!state || typeof state !== "object")
        return false;

    const savedLayout = state.layout || {};
    const knownCards = allCards();

    editMode = false;
    activeCard = null;
    startLayout = [];
    pointerVY = -1;

    for (const c of knownCards) {
        const s = savedLayout[c.cardId];

        if (Array.isArray(s) && s.length === 4) {
            const x = clamp(Math.round(s[0]), 0, cols - 1);
            const w = clamp(Math.round(s[2]), c.minW, cols - x);
            const h = clamp(Math.round(s[3]), c.minH, maxRows);
            const y = clamp(Math.round(s[1]), 0, maxRows - h);

            c.gx = x;
            c.gy = y;
            c.gw = w;
            c.gh = h;
        } else {
            c.gx = c.defaults[0];
            c.gy = c.defaults[1];
            c.gw = c.defaults[2];
            c.gh = c.defaults[3];
        }
    }

    hiddenCards = Array.isArray(state.hidden)
        ? state.hidden.filter(id =>
            knownCards.some(c => c.cardId === id)
        )
        : [];

    refreshUsed();

    scrollY = clamp(
        Number(state.scrollY) || 0,
        0,
        maxScroll
    );

    // Keep the normal grid persistence synchronized.
    save();
    saveVisibility();

    return true;
}
    // Layout positions storage.
    FileView {
        id: store

        path: Quickshell.statePath(
            "dashboard-layout-" + grid.layoutId + ".json"
        )

        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    // Hidden cards storage.
    FileView {
        id: visibilityStore

        path: Quickshell.statePath(
            "dashboard-visibility-" + grid.layoutId + ".json"
        )

        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    Connections {
        target: Panels

        function onResetLayout() {
            if (grid.visible)
                grid.reset();
        }
    }

    // Mouse wheel scrolling.
    WheelHandler {
        enabled: grid.maxScroll > 0

        onWheel: event => {
            grid.scrollY = grid.clamp(
                grid.scrollY - event.angleDelta.y / 2,
                0,
                grid.maxScroll
            );
        }
    }

    // Auto-scroll while dragging near the edges.
    Timer {
        interval: 16
        repeat: true
        running: grid.activeCard !== null

        onTriggered: {
            const edge = 60;
            let d = 0;

            if (grid.pointerVY >= 0 && grid.pointerVY < edge) {
                d = -(edge - grid.pointerVY) / 3;
            } else if (grid.pointerVY > grid.height - edge) {
                d = (
                    grid.pointerVY - (grid.height - edge)
                ) / 3;
            }

            if (d === 0)
                return;

            const ns = grid.clamp(
                grid.scrollY + d,
                0,
                grid.maxScroll
            );

            if (ns !== grid.scrollY) {
                grid.scrollY = ns;
                grid.activeCard.refresh();
            }
        }
    }

    Item {
        id: content

        y: -grid.scrollY
        width: grid.width
        height: grid.contentH

        readonly property var gridRef: grid

        // Drag target outline.
        Rectangle {
            z: -1

            visible: grid.activeCard !== null

            x: grid.activeCard
                ? grid.cellX(grid.activeCard.gx)
                : 0

            y: grid.activeCard
                ? grid.cellY(grid.activeCard.gy)
                : 0

            width: grid.activeCard
                ? grid.spanW(grid.activeCard.gw)
                : 0

            height: grid.activeCard
                ? grid.spanH(grid.activeCard.gh)
                : 0

            radius: Theme.r.lg
            color: Theme.alpha(Theme.accent(0), 0.18)

            border.width: 2
            border.color: Theme.alpha(Theme.accent(0), 0.8)

            Behavior on x {
                NumAnim { duration: Motion.fast }
            }

            Behavior on y {
                NumAnim { duration: Motion.fast }
            }

            Behavior on width {
                NumAnim { duration: Motion.fast }
            }

            Behavior on height {
                NumAnim { duration: Motion.fast }
            }
        }
    }

    Component.onCompleted: Qt.callLater(load)
}

