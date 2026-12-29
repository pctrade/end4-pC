
import QtQuick
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

Item {
    id: card

    required property string cardId

    property int gx: 0
    property int gy: 0
    property int gw: 4
    property int gh: 2

    property int minW: 2
    property int minH: 1

    property real baseW: 350
    property real baseH: 150

    property real minScale: 0.5
    property real maxScale: 1.5

    property var defaults: [gx, gy, gw, gh]

    default property alias content: body.data

    readonly property var grid: parent.gridRef
    readonly property bool editing: grid.editing

    readonly property real fit: Math.max(
        minScale,
        Math.min(
            maxScale,
            Math.min(width / baseW, height / baseH)
        )
    )

    // Hidden cards remain in the QML tree.
    visible: !grid.isHidden(cardId)

    property bool dragging: false
    property bool resizing: false

    property real dragX: 0
    property real dragY: 0
    property real dragW: 0
    property real dragH: 0

    property real vx: 0
    property real vy: 0

    property real startX: 0
    property real startY: 0

    property real boxX: 0
    property real boxY: 0
    property real boxW: 0
    property real boxH: 0

    function refresh() {
        const g = grid;
        const cx = vx;
        const cy = vy + g.scrollY;

        if (dragging) {
            dragX = boxX + cx - startX;
            dragY = boxY + cy - startY;

            g.place(
                card,
                Math.round(dragX / (g.cellW + g.gap)),
                Math.round(dragY / (g.cellH + g.gap)),
                gw,
                gh
            );
        } else if (resizing) {
            dragW = Math.max(
                g.cellW,
                boxW + cx - startX
            );

            dragH = Math.max(
                g.cellH,
                boxH + cy - startY
            );

            g.place(
                card,
                gx,
                gy,
                Math.round((dragW + g.gap) / (g.cellW + g.gap)),
                Math.round((dragH + g.gap) / (g.cellH + g.gap))
            );
        }
    }

    function begin(p) {
        vx = p.x;
        vy = p.y;

        startX = p.x;
        startY = p.y + grid.scrollY;

        boxX = x;
        boxY = y;
        boxW = width;
        boxH = height;

        grid.pointerVY = p.y;
        grid.beginEdit();
        grid.activeCard = card;
    }

    function track(p) {
        vx = p.x;
        vy = p.y;

        grid.pointerVY = p.y;

        refresh();
    }

    x: dragging ? dragX : grid.cellX(gx)
    y: dragging ? dragY : grid.cellY(gy)

    width: resizing ? dragW : grid.spanW(gw)
    height: resizing ? dragH : grid.spanH(gh)

    z: (dragging || resizing) ? 10 : 0

    Component.onCompleted: {
        defaults = [gx, gy, gw, gh];
    }

    Behavior on x {
        enabled: !card.dragging

        NumAnim {
            duration: Motion.normal
            easing.bezierCurve: Motion.spatial
        }
    }

    Behavior on y {
        enabled: !card.dragging

        NumAnim {
            duration: Motion.normal
            easing.bezierCurve: Motion.spatial
        }
    }

    Behavior on width {
        enabled: !card.resizing

        NumAnim {
            duration: Motion.normal
            easing.bezierCurve: Motion.spatial
        }
    }

    Behavior on height {
        enabled: !card.resizing

        NumAnim {
            duration: Motion.normal
            easing.bezierCurve: Motion.spatial
        }
    }

    // Right-click enters edit mode.
    MouseArea {
        z: -1

        anchors.fill: parent

        visible: !card.editing

        acceptedButtons: Qt.RightButton

        onClicked: {
            card.grid.editMode = true;
        }
    }

    // Widget content.
    Item {
        id: body

        width: card.width / card.fit
        height: card.height / card.fit

        scale: card.fit
        transformOrigin: Item.TopLeft

        opacity: card.editing ? 0.75 : 1

        Behavior on opacity {
            NumAnim {
                duration: Motion.fast
            }
        }
    }

    // Edit overlay.
    Rectangle {
        anchors.fill: parent

        visible: card.editing

        radius: Theme.r.lg

        color: Theme.alpha(Theme.accent(0), 0.08)

        border.width: 2

        border.color: Theme.alpha(
            Theme.accent(0),
            card.dragging || card.resizing ? 1 : 0.55
        )

        // Card information.
        Txt {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8

            text: card.cardId + "  " + card.gw + "×" + card.gh

            font.pixelSize: 10
            font.weight: Font.Bold

            color: Theme.alpha(Theme.fg, 0.8)
        }

        // Drag handler.
        MouseArea {
            anchors.fill: parent

            cursorShape: pressed
                ? Qt.ClosedHandCursor
                : Qt.OpenHandCursor

            onPressed: m => {
                card.dragX = card.x;
                card.dragY = card.y;

                card.begin(
                    mapToItem(card.grid, m.x, m.y)
                );

                card.dragging = true;
            }

            onPositionChanged: m => {
                if (pressed) {
                    card.track(
                        mapToItem(card.grid, m.x, m.y)
                    );
                }
            }

            onReleased: {
                card.dragging = false;
                card.grid.endEdit();
            }

            onCanceled: {
                card.dragging = false;
                card.grid.endEdit();
            }
        }

        // Resize handle.
        Rectangle {
            width: 30
            height: 30

            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6

            radius: 10

            color: Theme.accent(0)

            Icon {
                anchors.centerIn: parent

                icon: "resize_bottom_right"
                size: 16

                color: Theme.on(Theme.accent(0))
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6

                cursorShape: Qt.SizeFDiagCursor

                onPressed: m => {
                    card.dragW = card.width;
                    card.dragH = card.height;

                    card.begin(
                        mapToItem(card.grid, m.x, m.y)
                    );

                    card.resizing = true;
                }

                onPositionChanged: m => {
                    if (pressed) {
                        card.track(
                            mapToItem(card.grid, m.x, m.y)
                        );
                    }
                }

                onReleased: {
                    card.resizing = false;
                    card.grid.endEdit();
                }

                onCanceled: {
                    card.resizing = false;
                    card.grid.endEdit();
                }
            }
        }

        // Hide card button.
        Rectangle {
            width: 30
            height: 30

            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 6

            radius: 10
            color: Theme.accent(0)

            z: 5

            Txt {
                anchors.centerIn: parent

                text: "×"

                font.pixelSize: 22
                font.weight: Font.Bold

                color: Theme.on(Theme.accent(0))
            }

            MouseArea {
                anchors.fill: parent

                cursorShape: Qt.PointingHandCursor

                onClicked: {
                    card.grid.hideCard(card.cardId);
                }
            }
        }
    }
}

