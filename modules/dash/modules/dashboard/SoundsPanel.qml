pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// العمود الأوسط في Home: فوق اختيار الخدمة، تحت خصائص الخدمة المختارة
Item {
    id: root

    property bool active: false
    property string current: "sounds"

    // ضيف خدماتك هنا. ready:false = لسه مفيش لها واجهة
    readonly property var services: [
        { key: "sounds", label: "Sounds", icon: "waves", ready: true },
        { key: "focus", label: "Focus", icon: "timer_outline", ready: false },
        { key: "notes", label: "Notes", icon: "note_text_outline", ready: false },
        { key: "api", label: "API", icon: "api", ready: false }
    ]

    // ---------- مكونات صغيرة ----------
    component Btn: Item {
        id: b
        property string icon
        property bool filled: false
        property bool dim: false
        property int size: 34
        property color tint: Theme.accent(4)
        signal clicked

        implicitWidth: size
        implicitHeight: size
        opacity: dim ? 0.3 : 1

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: b.filled ? b.tint : Theme.alpha(Theme.fg, 0.07)
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        Icon {
            anchors.centerIn: parent
            icon: b.icon
            size: b.size > 30 ? 16 : 14
            color: b.filled ? Theme.on(b.tint) : Theme.fg
        }
        Interactive {
            radius: b.size / 2
            enabled: !b.dim
            onClicked: b.clicked()
        }
    }

    component VSlider: Item {
        id: s
        property real value: 0
        property color tint: Theme.accent(4)
        signal moved(real v)

        implicitHeight: 20

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 6
            radius: 3
            color: Theme.alpha(Theme.fg, 0.1)

            Rectangle {
                height: parent.height
                radius: 3
                width: knob.x + knob.width / 2
                color: s.tint
            }
        }
        Rectangle {
            id: knob
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: s.tint
            x: s.value * (s.width - width)
        }
        MouseArea {
            anchors.fill: parent
            function set(mx) {
                s.moved(Math.max(0, Math.min(1, (mx - knob.width / 2) / (s.width - knob.width))));
            }
            onPressed: m => set(m.x)
            onPositionChanged: m => {
                if (pressed)
                    set(m.x);
            }
        }
    }

    // ================= المنطقة 1: اختيار الخدمة =================
    Card {
        id: picker
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 68
        shown: root.active
        delay: 90

        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 12
            spacing: 8

            Repeater {
                model: root.services

                Item {
                    id: chip

                    required property var modelData
                    required property int index
                    readonly property bool sel: root.current === modelData.key

                    height: 44
                    width: sel ? chipRow.implicitWidth + 32 : 48
                    Behavior on width { NumAnim { easing.bezierCurve: Motion.spatialFast } }

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: Theme.alpha(Theme.fg, 0.06)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        opacity: chip.sel ? 1 : 0
                        Behavior on opacity { NumAnim { duration: Motion.normal } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent(chip.index * 2) }
                            GradientStop { position: 1; color: Theme.accent(chip.index * 2 + 2) }
                        }
                    }

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: chip.modelData.icon
                            size: 20
                            color: chip.sel ? Theme.on(Theme.accent(chip.index * 2)) : Theme.fgDim
                        }
                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: chip.sel
                            text: chip.modelData.label
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Theme.on(Theme.accent(chip.index * 2))
                        }
                    }

                    Interactive {
                        radius: 16
                        onClicked: root.current = chip.modelData.key
                    }
                }
            }
        }
    }

    // ================= المنطقة 2: خصائص الخدمة =================
    Card {
        anchors.top: picker.bottom
        anchors.topMargin: 14
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        shown: root.active
        delay: 150

        Loader {
            anchors.fill: parent
            anchors.margins: 16
            sourceComponent: root.current === "sounds" ? soundsView : comingSoon
        }
    }

    Component {
        id: comingSoon

        Item {
            Txt {
                anchors.centerIn: parent
                text: "Coming soon"
                color: Theme.fgDim
                font.pixelSize: 14
            }
        }
    }

    Component {
        id: soundsView

        Item {
            // الهيدر: العنوان + الصوت الكلي + شغّل/اقفل الكل + إضافة
            RowLayout {
                id: header
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 8

                SectionTitle {
                    Layout.fillWidth: true
                    icon: "waves"
                    text: "Sounds"
                    accent: Theme.accent(4)
                }
                Icon {
                    icon: Sounds.master > 0.01 ? "volume_high" : "volume_off"
                    size: 16
                    color: Theme.fgDim
                }
                VSlider {
                    Layout.preferredWidth: 84
                    value: Sounds.master
                    tint: Theme.accent(6)
                    onMoved: v => Sounds.setMaster(v)
                }
                Btn {
                    icon: Sounds.allActive ? "stop" : "play"
                    filled: true
                    tint: Theme.accent(4)
                    onClicked: Sounds.toggleAll()
                }
                Btn {
                    icon: "plus"
                    onClicked: Sounds.openFolder()
                }
            }

            // القائمة (فيها scroll)
            ListView {
                id: lv
                anchors.top: header.bottom
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                spacing: 8
                model: Sounds.items
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                delegate: Rectangle {
                    id: row

                    required property int index
                    required property string fname
                    required property real fvol
                    required property bool fon
                    readonly property color tint: Theme.accent(index)

                    width: ListView.view.width - 10
                    height: 68
                    radius: Theme.r.lg
                    color: fon ? Theme.alpha(tint, 0.14) : Theme.alpha(Theme.fg, 0.05)
                    border.width: 1
                    border.color: fon ? Theme.alpha(tint, 0.55) : "transparent"
                    Behavior on color { ColorAnimation { duration: 150 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 10

                        Btn {
                            icon: row.fon ? "pause" : "play"
                            filled: row.fon
                            tint: row.tint
                            onClicked: Sounds.toggle(row.index)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true

                                Txt {
                                    Layout.fillWidth: true
                                    text: Sounds.pretty(row.fname)
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Txt {
                                    text: Math.round(row.fvol * 100) + "%"
                                    font.pixelSize: 11
                                    font.family: Theme.mono
                                    color: Theme.fgDim
                                }
                            }

                            VSlider {
                                Layout.fillWidth: true
                                value: row.fvol
                                tint: row.tint
                                onMoved: v => Sounds.setVol(row.index, v)
                            }
                        }

                        // ترتيب الأصوات
                        ColumnLayout {
                            spacing: 2

                            Btn {
                                size: 24
                                icon: "chevron_up"
                                dim: row.index === 0
                                onClicked: Sounds.move(row.index, -1)
                            }
                            Btn {
                                size: 24
                                icon: "chevron_down"
                                dim: row.index === Sounds.count - 1
                                onClicked: Sounds.move(row.index, 1)
                            }
                        }
                    }
                }

                Txt {
                    anchors.centerIn: parent
                    visible: Sounds.count === 0
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.fgDim
                    font.pixelSize: 12
                    text: "No sounds yet\nPress + and drop audio files in the folder"
                }
            }
        }
    }
}
