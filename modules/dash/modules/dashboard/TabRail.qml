pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// Tab rail that works vertically (left/right) or horizontally (top/bottom).
// The parent decides size/position; this only draws the buttons + indicator.
Rectangle {
    id: rail

    required property var tabs
    required property int current

    property bool vertical: true
    property bool labels: true

    signal picked(int index)

    readonly property int btnW: vertical ? (labels ? 70 : 56) : (labels ? 76 : 52)
    readonly property int btnH: vertical ? (labels ? 64 : 48) : (labels ? 56 : 44)
    readonly property int gap: 6

    // short side of the rail
    readonly property int thickness: (vertical ? btnW : btnH) + 16

    readonly property real step: (vertical ? btnH : btnW) + gap
    readonly property real span: tabs.length * step - gap

    // where the first button starts along the long axis
    readonly property real start: vertical ? 10 : Math.max(10, (width - span) / 2)

    radius: Theme.r.lg
    color: Theme.alpha(Theme.surfaceContainer, 0.8)

    Rectangle {
        id: indicator

        x: rail.vertical ? 8 : rail.start + rail.current * rail.step
        y: rail.vertical ? rail.start + rail.current * rail.step : 8

        width: rail.vertical ? rail.width - 16 : rail.btnW
        height: rail.vertical ? rail.btnH : rail.height - 16

        radius: 18

        gradient: Gradient {
            GradientStop {
                position: 0
                color: Theme.accent(rail.current * 2)
            }

            GradientStop {
                position: 1
                color: Theme.accent(rail.current * 2 + 2)
            }
        }

        Behavior on x {
            NumAnim {
                duration: Motion.slow
                easing.bezierCurve: Motion.spatial
            }
        }

        Behavior on y {
            NumAnim {
                duration: Motion.slow
                easing.bezierCurve: Motion.spatial
            }
        }
    }

    Repeater {
        model: rail.tabs

        Item {
            id: tabBtn

            required property var modelData
            required property int index

            readonly property bool isCurrent: rail.current === index

            x: rail.vertical
                ? (rail.width - rail.btnW) / 2
                : rail.start + index * rail.step

            y: rail.vertical
                ? rail.start + index * rail.step
                : (rail.height - rail.btnH) / 2

            width: rail.btnW
            height: rail.btnH

            Column {
                anchors.centerIn: parent
                spacing: 3

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter

                    icon: tabBtn.modelData.icon
                    size: tabBtn.isCurrent ? 22 : 20

                    color: tabBtn.isCurrent
                        ? Theme.on(Theme.accent(rail.current * 2))
                        : Theme.fgDim

                    Behavior on size {
                        NumAnim {
                            easing.bezierCurve: Motion.spatialFast
                        }
                    }
                }

                Txt {
                    visible: rail.labels
                    anchors.horizontalCenter: parent.horizontalCenter

                    text: tabBtn.modelData.name
                    font.pixelSize: 10
                    font.weight: Font.Bold

                    color: tabBtn.isCurrent
                        ? Theme.on(Theme.accent(rail.current * 2))
                        : Theme.fgDim
                }
            }

            Interactive {
                anchors.fill: parent
                radius: 18
                onClicked: rail.picked(tabBtn.index)
            }
        }
    }

    Txt {
        visible: rail.vertical && rail.labels

        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter

        text: "Ctrl+Tab"
        font.pixelSize: 9

        color: Theme.alpha(Theme.fgDim, 0.6)
    }
}
