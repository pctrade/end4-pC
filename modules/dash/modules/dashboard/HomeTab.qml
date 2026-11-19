pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets
import Quickshell.Io

Item {
    id: root
    property alias editMode: homeGrid.editMode

readonly property var hiddenWidgets: homeGrid.hiddenCards

function resetLayout() {
    homeGrid.reset();
}

function widgetLabel(id) {
    const labels = {
        hero: "Welcome",
        quicktiles: "Quick Tiles",
        media: "Media",
        sounds: "Sounds",
        weather: "Weather",
        phone: "Phone",
        screentime: "Screen Time",
        stats: "System Stats",
        showcase: "Media Showcase"
    };

    return labels[id] || id;
}

function restoreWidget(id) {
    homeGrid.restoreCard(id);
}

function restoreAllWidgets() {
    homeGrid.restoreAll();
}
   FileView {
        id: presetsStore
        path: Quickshell.statePath("dashboard-presets.json")
        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    property var customPresets: ({})
    property string activePreset: ""
    property string toastMessage: ""

    Timer {
        id: toastTimer
        interval: 2200
        onTriggered: toastMessage = ""
    }

    function showToast(msg) {
        toastMessage = msg;
        toastTimer.restart();
    }

function loadPresets() {
    try {
        const data = JSON.parse(presetsStore.text());

        customPresets = data && typeof data === "object"
            && !Array.isArray(data)
            ? data
            : {};
    } catch (e) {
        customPresets = {};
    }
}

function saveCurrentAsPreset(name) {
    const snapshot = {
        version: 1,

        dashboard: {
            panelW: DashPrefs.panelW,
            panelH: DashPrefs.panelH,
            railPos: DashPrefs.railPos,
            railLabels: DashPrefs.railLabels
        },

        home: homeGrid.exportState()
    };

    // Create a new object instead of mutating the old one.
    const updated = Object.assign({}, customPresets);

    updated[name] = snapshot;

    customPresets = updated;

    presetsStore.setText(
        JSON.stringify(updated, null, 2)
    );

    activePreset = name;
    showToast("Saved complete layout: " + name + " ✓");
}

function applyPreset(name) {
    const p = customPresets[name];

    if (!p) {
        showToast("Preset not found: " + name);
        return;
    }

    // Support both the new format and previously saved presets.
    const dashboard = p.dashboard || p;

    const home = p.home || {
        layout: p.layout || {},
        hidden: p.hidden || [],
        scrollY: 0
    };

    if (
        typeof dashboard.panelW !== "number"
        || typeof dashboard.panelH !== "number"
    ) {
        showToast("Invalid preset data");
        return;
    }

    DashPrefs.setSize(
        dashboard.panelW,
        dashboard.panelH
    );

    if (dashboard.railPos)
        DashPrefs.setRail(dashboard.railPos);

    if (typeof dashboard.railLabels === "boolean")
        DashPrefs.setLabels(dashboard.railLabels);

    DashPrefs.save();

    if (!homeGrid.applyState(home)) {
        showToast("Could not apply grid layout");
        return;
    }

    activePreset = name;
    showHiddenDrawer = false;

    showToast("Restored complete layout: " + name + " ✓");
  }
  property bool active: false
    readonly property string avatarSource:
    Config.end4AvatarPath !== "" && Config.end4AvatarPicture !== ""
        ? Config.end4AvatarPicture
        : Config.home + "/.face"
    // Grid: 12 columns x 16 rows. Each cell below is a default position/size
    // (gx, gy = position / gw, gh = size). You can drag/resize them in edit mode.
    EditableGrid {
        id: homeGrid
        anchors.fill: parent
        layoutId: "home"
        cols: 12
        rows: 16
        gap: 8

        // ================= HERO =================
        EditableCard {
            cardId: "hero"
            baseW: 1132; baseH: 150
            gx: 0; gy: 0; gw: 12; gh: 4
            minW: 6; minH: 3

            Card {
                anchors.fill: parent
                shown: root.active
                clip: true

                ClippingRectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"

                    Aurora {
                        anchors.fill: parent
                        intensity: 1
                        speed: 1
                        bg: Theme.surfaceLowest
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 22
                    spacing: 20

                Avatar {
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 96
                    ring: 3.5

                    source: root.avatarSource !== ""
                    ? "file://" + root.avatarSource
                    : ""

                }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Txt {
                            text: Utils.greeting() + ", " + Config.user.name
                            font.pixelSize: 28
                            font.weight: Font.Black
                            font.family: Theme.display
                            color: Theme.fg
                        }

                        Txt {
                            text: Qt.formatDate(clock.date, "dddd, d MMMM") + "  ·  up " + Utils.human(SysStats.uptime)
                            font.pixelSize: 13
                            color: Theme.alpha(Theme.fg, 0.8)
                        }

                        RowLayout {
                            spacing: 8

                            Repeater {
                                model: [
                                    { icon: Power.icon, text: Power.percent + "%", c: 3 },
                                    { icon: Net.icon, text: Net.name, c: 5 },
                                    { icon: Power.profileIcon, text: Power.profileName, c: 1 },
                                    { icon: "bell", text: Notifs.count + "", c: 7 }
                                ]

                                Rectangle {
                                    id: chipRoot

                                    required property var modelData

                                    implicitHeight: 26
                                    implicitWidth: chip.implicitWidth + 18
                                    radius: 13
                                    color: Theme.alpha(Theme.surface, 0.55)
                                    border.width: 1
                                    border.color: Theme.alpha(Theme.accent(chipRoot.modelData.c), 0.5)

                                    RowLayout {
                                        id: chip
                                        anchors.centerIn: parent
                                        spacing: 5

                                        Icon {
                                            icon: chipRoot.modelData.icon
                                            size: 13
                                            color: Theme.accent(chipRoot.modelData.c)
                                        }

                                        Txt {
                                            text: chipRoot.modelData.text
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: Theme.fg
                                            Layout.maximumWidth: 140
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        spacing: 0

                        Txt {
                            Layout.alignment: Qt.AlignRight
                            text: Qt.formatTime(clock.date, "HH:mm")
                            font.pixelSize: 64
                            font.weight: Font.Thin
                            font.family: Theme.display
                            color: Theme.fg
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            visible: Weather.ready
                            spacing: 6

                            Icon {
                                icon: Weather.icon
                                size: 18
                                color: Weather.tint
                            }

                            Txt {
                                text: Weather.tempText + "  " + Weather.desc
                                font.pixelSize: 13
                                color: Theme.alpha(Theme.fg, 0.85)
                            }
                        }
                    }
                }
            }
        }

        // ================= QUICK TILES =================
        EditableCard {
            cardId: "quicktiles"
            baseW: 350; baseH: 400
            gx: 0; gy: 4; gw: 4; gh: 8
            minW: 3; minH: 4

            Card {
                anchors.fill: parent
                shown: root.active
                delay: 60

                GridLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    columns: 3
                    rowSpacing: 6
                    columnSpacing: 6

                    QuickTile {
                            Layout.fillWidth: true
                            icon: Net.icon
                            label: "Wi-Fi"
                            sub: Net.wifiEnabled ? (Net.active?.name ?? "On") : "Off"
                            checked: Net.wifiEnabled
                            accent: Theme.accent(0)
                            onClicked: Net.toggleWifi()
                            onRightClicked: Panels.openDashboard(4)
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: BT.icon
                            label: "Bluetooth"
                            sub: BT.summary
                            checked: BT.enabled
                            accent: Theme.accent(1)
                            onClicked: BT.toggle()
                            onRightClicked: Panels.openDashboard(4)
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: Notifs.dnd ? "bell_sleep" : "bell"
                            label: "Do not disturb"
                            sub: Notifs.dnd ? "Silenced" : "Off"
                            checked: Notifs.dnd
                            accent: Theme.accent(2)
                            onClicked: Notifs.dnd = !Notifs.dnd
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: Toggles.caffeine ? "coffee" : "coffee_outline"
                            label: "Caffeine"
                            sub: Toggles.caffeine ? "Awake" : "Off"
                            checked: Toggles.caffeine
                            accent: Theme.accent(3)
                            onClicked: Toggles.toggleCaffeine()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "waves"
                            label: "Study noise"
                            sub: Utils.capitalize(Toggles.noise)
                            checked: Toggles.noise !== "off"
                            accent: Theme.accent(4)
                            onClicked: Toggles.cycleNoise()
                            onRightClicked: Toggles.setNoise("off")
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: Audio.micIcon
                            label: "Microphone"
                            sub: Audio.micMuted ? "Muted" : "Live"
                            checked: !Audio.micMuted
                            accent: Theme.accent(5)
                            onClicked: Audio.toggleMic()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: Power.profileIcon
                            label: "Power"
                            sub: Power.profileName
                            checked: Power.profile !== 1
                            accent: Theme.accent(6)
                            onClicked: Power.cycleProfile()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "gamepad_variant"
                            label: "Game mode"
                            sub: Toggles.gameMode ? "Eye-candy off" : "Off"
                            checked: Toggles.gameMode
                            accent: Theme.accent(7)
                            onClicked: Toggles.toggleGameMode()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "weather_night"
                            label: "Warm screen"
                            sub: Toggles.warm ? "On" : "Off"
                            checked: Toggles.warm
                            accent: Theme.accent(8)
                            onClicked: Toggles.toggleWarm()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "equalizer"
                            label: "GLava"
                            sub: Toggles.glava ? "Running" : "Off"
                            checked: Toggles.glava
                            accent: Theme.accent(9)
                            onClicked: Toggles.toggleGlava()
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "record_rec"
                            label: "Record"
                            sub: Toggles.recording ? "Recording…" : "Region"
                            checked: Toggles.recording
                            accent: "#ff5a6a"
                            onClicked: {
                                Panels.dashboard = false;
                                Toggles.toggleRecording();
                            }
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            icon: "monitor_screenshot"
                            label: "Screenshot"
                            sub: "Menu"
                            accent: Theme.accent(1)
                            onClicked: Shot.capture("region", "both", 0)
                        }
                }
            }
        }

        // ================= MEDIA =================
        EditableCard {
            cardId: "media"
            baseW: 350; baseH: 150
            gx: 0; gy: 12; gw: 4; gh: 4
            minW: 3; minH: 3

            MediaCard {
                anchors.fill: parent
                shown: root.active
                delay: 90
            }
        }

        // ================= SOUNDS (CENTER) =================
        EditableCard {
            cardId: "sounds"
            baseW: 404; baseH: 550
            gx: 4; gy: 4; gw: 4; gh: 12
            minW: 3; minH: 4

            SoundsPanel {
                anchors.fill: parent
                active: root.active
            }
        }

        // ================= WEATHER =================
        EditableCard {
            cardId: "weather"
            baseW: 350; baseH: 180
            gx: 8; gy: 4; gw: 4; gh: 4
            minW: 3; minH: 3

            WeatherCard {
                anchors.fill: parent
                shown: root.active
                delay: 120
            }
        }

        // ================= PHONE =================
        EditableCard {
            cardId: "phone"
            baseW: 350; baseH: 95
            gx: 8; gy: 8; gw: 4; gh: 2
            minW: 3; minH: 2

            PhoneCard {
                anchors.fill: parent
                shown: root.active
                delay: 180
            }
        }

        // ================= SCREEN TIME =================
        EditableCard {
            cardId: "screentime"
            baseW: 350; baseH: 155
            gx: 8; gy: 10; gw: 4; gh: 4
            minW: 3; minH: 3

            Card {
                anchors.fill: parent
                shown: root.active
                delay: 150

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true

                        SectionTitle {
                            Layout.fillWidth: true
                            icon: "timer_outline"
                            text: "Screen time today"
                            accent: Theme.accent(4)
                        }

                        Txt {
                            text: ScreenTime.available ? Utils.human(ScreenTime.today) : "—"
                            font.pixelSize: 20
                            font.weight: Font.Black
                            font.family: Theme.display
                            color: Theme.accent(4)
                        }
                    }

                    Repeater {
                        model: ScreenTime.apps.slice(0, 3)

                        ColumnLayout {
                            id: stRow

                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true

                                AppIcon {
                                    size: 16
                                    source: Hypr.iconFor(stRow.modelData.name.toLowerCase())
                                    fallbackColor: Theme.accent(stRow.index * 2)
                                }

                                Txt {
                                    Layout.fillWidth: true
                                    text: stRow.modelData.name + "  ·  " + (stRow.modelData.details[0]?.name ?? "")
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }

                                Txt {
                                    text: Utils.human(stRow.modelData.total)
                                    font.pixelSize: 11
                                    font.family: Theme.mono
                                    color: Theme.fgDim
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 6
                                radius: 3
                                color: Theme.alpha(Theme.fg, 0.07)

                                Rectangle {
                                    height: parent.height
                                    radius: 3
                                    width: root.active ? parent.width * stRow.modelData.total / Math.max(1, ScreenTime.apps[0]?.total ?? 1) : 0
                                    color: ScreenTime.colorFor(stRow.modelData.name)

                                    Behavior on width {
                                        NumAnim {
                                            duration: Motion.slower
                                            easing.bezierCurve: Motion.spatial
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Txt {
                        visible: !ScreenTime.available
                        text: "Screen time tracker data not found"
                        color: Theme.fgDim
                        font.pixelSize: 12
                    }
                }

                TapHandler {
                    onTapped: Panels.openDashboard(3)
                }
            }
        }

// ================= SYSTEM STATS =================
        EditableCard {
            cardId: "stats"
            baseW: 350; baseH: 92
            gx: 8; gy: 14; gw: 4; gh: 2
            minW: 3; minH: 2

            Card {
                anchors.fill: parent
                shown: root.active
                delay: 210

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "CPU", v: SysStats.cpu, t: Math.round(SysStats.cpu * 100) + "%", c: 0 },
                            { label: "RAM", v: SysStats.mem, t: Math.round(SysStats.mem * 100) + "%", c: 3 },
                            { label: "TEMP", v: SysStats.cpuTemp / 100, t: Math.round(SysStats.cpuTemp) + "°", c: 6 },
                            { label: "DISK", v: SysStats.diskTotal > 0 ? SysStats.diskUsed / SysStats.diskTotal : 0, t: Math.round(SysStats.diskTotal > 0 ? SysStats.diskUsed / SysStats.diskTotal * 100 : 0) + "%", c: 8 }
                        ]

                        ColumnLayout {
                            id: statCol

                            required property var modelData

                            Layout.fillWidth: true
                            spacing: 2

                            Ring {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 48
                                Layout.preferredHeight: 48
                                value: statCol.modelData.v
                                thickness: 5
                                color: Theme.accent(statCol.modelData.c)

                                Txt {
                                    anchors.centerIn: parent
                                    text: statCol.modelData.t
                                    font.pixelSize: 11
                                    font.weight: Font.Black
                                    font.family: Theme.mono
                                }
                            }

                            Txt {
                                Layout.alignment: Qt.AlignHCenter
                                text: statCol.modelData.label
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Theme.fgDim
                            }
                        }
                    }
                }

                TapHandler {
                    onTapped: Panels.openDashboard(2)
                }
            }
        }

        // ================= MEDIA SHOWCASE =================
        EditableCard {
            cardId: "showcase"
            baseW: 350; baseH: 200
            gx: 0; gy: 16; gw: 4; gh: 4
            minW: 2; minH: 2

            ShowcaseCard {
                anchors.fill: parent
                shown: root.active
                delay: 240
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
}
