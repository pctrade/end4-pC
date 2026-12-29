pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// Big drop-down dashboard with a tab rail.
Overlay {
    id: win

    name: "dashboard"
    open: Panels.dashboard
    scrimOpacity: 0.35
    openDuration: Motion.slower
    onDismiss: Panels.dashboard = false

    property bool showHiddenDrawer: false

    // Close edit mode when the dashboard closes.
    onOpenChanged: {
        if (!open && homePage) {
            homePage.editMode = false;
            showHiddenDrawer = false;
        }
    }

    readonly property var tabs: [
        { name: "Home", icon: "view_dashboard", src: "HomeTab.qml" },
        { name: "Media", icon: "music", src: "MediaTab.qml" },
        { name: "System", icon: "chart_areaspline", src: "SystemTab.qml" },
        { name: "Screen", icon: "timer_outline", src: "ScreenTimeTab.qml" },
        { name: "Network", icon: "wifi", src: "NetworkTab.qml" },
        { name: "Audio", icon: "tune_variant", src: "AudioTab.qml" },
        { name: "Settings", icon: "cog", src: "SettingsTab.qml" }
    ]

    property int tab: Panels.dashboardTab
    property int prevTab: 0
    property var homePage: null

    onTabChanged: Panels.dashboardTab = tab

    Connections {
        target: Panels

        function onDashboardTabChanged() {
            if (win.tab !== Panels.dashboardTab) {
                win.prevTab = win.tab;
                win.tab = Panels.dashboardTab;
            }
        }
    }

    function go(i) {
        if (i === tab)
            return;

        prevTab = tab;
        tab = (i + tabs.length) % tabs.length;
    }

    onOpened: keys.forceActiveFocus()

    Item {
        id: keys
        focus: true

        Keys.onPressed: event => {
            const homeEditing = win.tab === 0
                && win.homePage
                && win.homePage.editMode;

            // While editing, only Escape is handled.
            if (homeEditing) {
                if (event.key === Qt.Key_Escape) {
                    win.homePage.editMode = false;
                    win.showHiddenDrawer = false;
                    event.accepted = true;
                }
                return;
            }

            if (event.key === Qt.Key_E && win.tab === 0 && win.homePage) {
                win.homePage.editMode = true;
            } else if (
                event.key === Qt.Key_Tab
                && event.modifiers & Qt.ControlModifier
            ) {
                win.go(win.tab + 1);
            } else if (event.key === Qt.Key_Backtab) {
                win.go(win.tab - 1);
            } else if (
                event.key === Qt.Key_Right
                || event.key === Qt.Key_Down
            ) {
                win.go(win.tab + 1);
            } else if (
                event.key === Qt.Key_Left
                || event.key === Qt.Key_Up
            ) {
                win.go(win.tab - 1);
            } else if (
                event.key >= Qt.Key_1
                && event.key <= Qt.Key_7
            ) {
                win.go(event.key - Qt.Key_1);
            } else {
                return;
            }

            event.accepted = true;
        }
    }

    // Reveal frame.
    Item {
        id: reveal

        anchors.horizontalCenter: parent.horizontalCenter
        y: Config.bar.height + Config.bar.margin + 8

        width: panel.width + 40
        height: (panel.height + 40) * Math.min(1, win.progress * 1.15)

        clip: true

        Rectangle {
            id: panel

            x: 20
            y: 4

            width: Math.min(DashPrefs.panelW, win.width - 60)
            height: Math.min(DashPrefs.panelH, win.height - reveal.y - 30)

            radius: Theme.r.xl

            gradient: TintGradient {
                alpha: 0.96
                amount: 0.14
            }

            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.7)

            opacity: Math.min(1, win.progress * 1.6)

            transform: Translate {
                y: (1 - win.progress) * -40
            }

            MouseArea {
                anchors.fill: parent
                onWheel: wheel => wheel.accepted = false
            }

            // Rail + pages. Geometry is explicit so the rail can sit on any side.
            Item {
                id: body

                anchors.fill: parent
                anchors.margins: 14

                readonly property bool railOn: !DashPrefs.railHidden
                readonly property real railSpace: railOn ? tabRail.thickness + 14 : 0

                TabRail {
                    id: tabRail

                    visible: body.railOn

                    tabs: win.tabs
                    current: win.tab
                    vertical: DashPrefs.railVertical
                    labels: DashPrefs.railLabels

                    onPicked: index => win.go(index)

                    width: vertical ? thickness : body.width
                    height: vertical ? body.height : thickness

                    x: DashPrefs.railPos === "right" ? body.width - width : 0
                    y: DashPrefs.railPos === "bottom" ? body.height - height : 0
                }

                // Pages.
                Item {
                    id: pages

                    clip: true

                    x: DashPrefs.railPos === "left" ? body.railSpace : 0
                    y: DashPrefs.railPos === "top" ? body.railSpace : 0

                    width: body.width - (DashPrefs.railVertical ? body.railSpace : 0)
                    height: body.height - (DashPrefs.railVertical ? 0 : body.railSpace)

                    Repeater {
                        model: win.tabs

                        Loader {
                            id: page

                            required property var modelData
                            required property int index

                            readonly property bool current: win.tab === index

                            property bool visited: false

                            onCurrentChanged: {
                                if (current)
                                    visited = true;
                            }

                            Component.onCompleted: {
                                if (current)
                                    visited = true;
                            }

                            anchors.fill: parent

                            active: visited
                            source: modelData.src

                            visible: opacity > 0.01
                            opacity: current ? 1 : 0

                            Behavior on opacity {
                                NumAnim {
                                    duration: Motion.normal
                                }
                            }

                            transform: Translate {
                                y: page.current
                                    ? 0
                                    : (page.index > win.tab ? 40 : -40)

                                Behavior on y {
                                    NumAnim {
                                        duration: Motion.slow
                                        easing.bezierCurve: Motion.spatial
                                    }
                                }
                            }

                            onLoaded: {
                                if (page.index === 0)
                                    win.homePage = item;

                                item.active = Qt.binding(
                                    () => page.current && win.open
                                );
                            }
                        }
                    }
                }
            }

            // Toast Notification for Presets & Feedback
            Rectangle {
                id: presetToast

                visible: win.homePage && win.homePage.toastMessage !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 16

                z: 100

                height: 32
                width: toastText.implicitWidth + 28
                radius: 16

                color: Theme.accent(0)
                opacity: visible ? 0.95 : 0.0

                Behavior on opacity { NumAnim { duration: 150 } }

                Txt {
                    id: toastText
                    anchors.centerIn: parent
                    text: win.homePage ? win.homePage.toastMessage : ""
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: Theme.on(Theme.accent(0))
                }
            }

            // Collapsible Hidden Widgets Drawer (Popup relative to Edit Bar)
            Rectangle {
                id: hiddenPanel

                visible: win.tab === 0
                    && win.homePage
                    && win.homePage.editMode
                    && win.showHiddenDrawer
                    && win.homePage.hiddenWidgets.length > 0

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: editConsole.top
                anchors.bottomMargin: 8

                width: Math.min(500, parent.width - 40)
                height: hiddenPanelContent.implicitHeight + 20

                radius: 16
                color: Theme.alpha(Theme.surfaceContainer, 0.92)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.8)

                z: 55

                Column {
                    id: hiddenPanelContent
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Row {
                        width: parent.width
                        height: 20

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Hidden Widgets"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Theme.fg
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 72
                            height: 20
                            radius: 10
                            color: Theme.alpha(Theme.accent(0), 0.25)

                            Txt {
                                anchors.centerIn: parent
                                text: "Restore All"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Theme.accent(0)
                            }

                            Interactive {
                                radius: 10
                                onClicked: {
                                    if (win.homePage) {
                                        win.homePage.restoreAllWidgets();
                                        win.showHiddenDrawer = false;
                                    }
                                }
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: win.homePage ? win.homePage.hiddenWidgets : []

                            delegate: Rectangle {
                                id: hiddenEntry
                                required property string modelData

                                width: hiddenName.implicitWidth + 56
                                height: 26
                                radius: 10
                                color: Theme.alpha(Theme.surface, 0.9)
                                border.width: 1
                                border.color: Theme.alpha(Theme.outlineVariant, 0.4)

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Txt {
                                        id: hiddenName
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: win.homePage ? win.homePage.widgetLabel(hiddenEntry.modelData) : hiddenEntry.modelData
                                        font.pixelSize: 10
                                        color: Theme.fg
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 40
                                        height: 18
                                        radius: 8
                                        color: Theme.accent(0)

                                        Txt {
                                            anchors.centerIn: parent
                                            text: "Show"
                                            font.pixelSize: 8
                                            font.weight: Font.Bold
                                            color: Theme.on(Theme.accent(0))
                                        }

                                        Interactive {
                                            radius: 8
                                            onClicked: {
                                                if (win.homePage) win.homePage.restoreWidget(hiddenEntry.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Unified Sleek Edit Console (Single Compact Bottom Bar)
            Rectangle {
                id: editConsole

                visible: win.tab === 0 && !!win.homePage && win.homePage.editMode

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12

                z: 50

                height: 40
                width: consoleRow.implicitWidth + 24
                radius: 20

                color: Theme.alpha(Theme.surfaceContainer, 0.88)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.8)

                Row {
                    id: consoleRow
                    anchors.centerIn: parent
                    spacing: 12

                    // 1. Tabs Position Picker
                    Row {
                        spacing: 4
                        anchors.verticalCenter: parent.verticalCenter

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Tabs:"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Theme.fgDim
                        }

                        Repeater {
                            model: ["left", "top", "right", "bottom", "hidden"]

                            DashChip {
                                required property string modelData
                                text: modelData === "hidden" ? "Hide" : modelData.charAt(0).toUpperCase() + modelData.slice(1)
                                active: DashPrefs.railPos === modelData
                                implicitHeight: 22
                                onClicked: DashPrefs.setRail(modelData)
                            }
                        }
                    }

                    // Separator
                    Rectangle {
                        width: 1; height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.alpha(Theme.outlineVariant, 0.6)
                    }

                    // 2. Presets Quick Manager (Load / Save)
                    Row {
                        spacing: 4
                        anchors.verticalCenter: parent.verticalCenter

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Preset:"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Theme.fgDim
                        }

                        Repeater {
                            model: ["Minimal", "Standard", "Custom"]

                            Row {
                                spacing: 2
                                required property string modelData

                                DashChip {
                                    text: parent.modelData
                                    active: win.homePage && win.homePage.activePreset === parent.modelData
                                    implicitHeight: 22
                                    onClicked: {
                                        if (win.homePage) win.homePage.applyPreset(parent.modelData);
                                    }
                                }

                                DashChip {
                                    text: "💾"
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    onClicked: {
                                        if (win.homePage) win.homePage.saveCurrentAsPreset(parent.modelData);
                                    }
                                }
                            }
                        }
                    }

                    // Separator
                    Rectangle {
                        width: 1; height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.alpha(Theme.outlineVariant, 0.6)
                    }

                    // 3. Hidden Widgets Toggle Button
                    DashChip {
                        visible: win.homePage && win.homePage.hiddenWidgets.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Hidden (" + (win.homePage ? win.homePage.hiddenWidgets.length : 0) + ")"
                        active: win.showHiddenDrawer
                        implicitHeight: 22
                        onClicked: win.showHiddenDrawer = !win.showHiddenDrawer
                    }

                    // 4. Actions: Reset & Done
                    Row {
                        spacing: 6
                        anchors.verticalCenter: parent.verticalCenter

                        DashChip {
                            text: "Reset"
                            implicitHeight: 22
                            onClicked: {
                                if (win.homePage) win.homePage.resetLayout();
                            }
                        }

                        Rectangle {
                            width: 52; height: 22
                            radius: 11
                            color: Theme.accent(0)

                            Txt {
                                anchors.centerIn: parent
                                text: "Done"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Theme.on(Theme.accent(0))
                            }

                            Interactive {
                                radius: 11
                                onClicked: {
                                    if (win.homePage) win.homePage.editMode = false;
                                    win.showHiddenDrawer = false;
                                }
                            }
                        }
                    }
                }
            }

            // Fixed Resize Grip
            MouseArea {
                id: sizeGrip

                visible: win.tab === 0 && !!win.homePage && win.homePage.editMode

                anchors.right: parent.right
                anchors.bottom: parent.bottom

                width: 32
                height: 32
                z: 60

                cursorShape: Qt.SizeFDiagCursor

                property real startX: 0
                property real startY: 0
                property real startW: 0
                property real startH: 0

                onPressed: mouse => {
                    const p = mapToItem(null, mouse.x, mouse.y);
                    startX = p.x;
                    startY = p.y;
                    startW = DashPrefs.panelW;
                    startH = DashPrefs.panelH;
                }

                onPositionChanged: mouse => {
                    if (!pressed) return;

                    const p = mapToItem(null, mouse.x, mouse.y);
                    DashPrefs.setSize(
                        startW + (p.x - startX) * 2,
                        startH + (p.y - startY)
                    );
                }

                onReleased: DashPrefs.save()

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 6

                    width: 12
                    height: 12
                    radius: 4

                    color: Theme.alpha(Theme.fgDim, 0.6)
                }
            }
        }
    }
}
