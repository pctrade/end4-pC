import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// Now-playing card: blurred album-art backdrop, art, wavy progress, controls
// and a live spectrum along the bottom edge.
Card {
    id: root

    clip: true

    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.surfaceLow

        Image {
            id: bgArt
            anchors.fill: parent
            source: Media.art
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 128
            sourceSize.height: 128
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: bgArt
            blurEnabled: true
            blur: 1
            blurMax: 48
            saturation: 0.3
            opacity: Media.art !== "" ? 0.55 : 0
            Behavior on opacity { NumAnim {} }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.alpha(Theme.surfaceLowest, 0.2) }
                GradientStop { position: 1; color: Theme.alpha(Theme.surfaceLowest, 0.85) }
            }
        }

        Visualizer {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 45 // تقليل ارتفاع الـ visualizer عشان مياكلش الشاشة
            count: 40
            spacing: 3
            opacity: Media.playing ? 0.45 : 0
            visible: opacity > 0
            radius: 2
            Behavior on opacity { NumAnim {} }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 10 // تقليل الهوامش الخارجية عشان ندي مساحة للعناصر (كانت 18)
        spacing: 12

        // art with a glow ring that pulses with the bass
        Item {
            Layout.preferredWidth: 68 // تصغير حجم صورة الألبوم
            Layout.preferredHeight: 68
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.centerIn: parent
                width: 68 + Cava.bass * 18 // تظبيط النبض على الحجم الجديد
                height: width
                radius: 14
                color: Theme.alpha(Theme.accent(0), 0.25 + Cava.bass * 0.3)
                visible: Media.playing
            }
            ClippingRectangle {
                anchors.fill: parent
                radius: 10
                color: Theme.surfaceHigh
                Image {
                    anchors.fill: parent
                    source: Media.art
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 150
                    sourceSize.height: 150
                }
                Icon {
                    anchors.centerIn: parent
                    visible: Media.art === ""
                    icon: Media.hasPlayer ? "music" : "music_off"
                    size: 32 // تصغير الأيقونة البديلة
                    color: Theme.accent(0)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2 // تقليل المسافات بين النصوص والزراير (كانت 4)

            RowLayout {
                spacing: 4
                Icon {
                    icon: Media.sourceIcon
                    size: 12 // تصغير
                    color: Theme.accent(5)
                }
                Txt {
                    Layout.fillWidth: true
                    text: Media.hasPlayer ? Media.identity : "No players"
                    font.pixelSize: 10 // تصغير
                    font.weight: Font.Bold
                    color: Theme.accent(5)
                }
                IconBtn {
                    visible: Media.players.length > 1
                    icon: "swap_horizontal"
                    size: 22
                    iconSize: 12
                    tooltip: "Switch player"
                    onClicked: Media.cycle()
                }
            }
            Marquee {
                Layout.fillWidth: true
                text: Media.title || "Nothing playing"
                pixelSize: 15 // تصغير اسم الأغنية (كان 19)
                weight: Font.Black
                family: Theme.display
            }
            Txt {
                Layout.fillWidth: true
                text: Media.artist || (Media.hasPlayer ? "" : "Play something to see it here")
                font.pixelSize: 11 // تصغير اسم الفنان (كان 13)
                color: Theme.accent(1)
            }
            Item { Layout.fillHeight: true }
            WavyProgress {
                Layout.fillWidth: true
                value: Media.progress
                playing: Media.playing
                color: Theme.accent(0)
                onSeek: frac => Media.seek(frac)
            }
            RowLayout {
                Layout.fillWidth: true
                Txt {
                    text: Utils.mmss(Media.position)
                    font.pixelSize: 9
                    font.family: Theme.mono
                    color: Theme.fgDim
                }
                Item { Layout.fillWidth: true }
                
                // تصغير كل الزراير عشان متلمسش الحواف السفلية
                IconBtn {
                    icon: "shuffle"
                    size: 24 
                    iconSize: 13
                    visible: Media.active?.shuffleSupported ?? false
                    iconColor: Media.active?.shuffle ? Theme.accent(2) : Theme.fgDim
                    onClicked: Media.active.shuffle = !Media.active.shuffle
                }
                IconBtn {
                    icon: "skip_previous"
                    size: 28 
                    onClicked: Media.previous()
                }
                IconBtn {
                    icon: Media.playing ? "pause" : "play"
                    size: 36 // زرار الـ Play كان 48، خليناه 36 عشان يناسب المساحة
                    active: true
                    accent: Theme.accent(0)
                    onClicked: Media.toggle()
                }
                IconBtn {
                    icon: "skip_next"
                    size: 28 
                    onClicked: Media.next()
                }
                IconBtn {
                    icon: (Media.active?.loopState ?? 0) === 1 ? "repeat_once" : "repeat"
                    size: 24
                    iconSize: 13
                    visible: Media.active?.loopSupported ?? false
                    iconColor: (Media.active?.loopState ?? 0) !== 0 ? Theme.accent(2) : Theme.fgDim
                    onClicked: Media.active.loopState = ((Media.active.loopState + 1) % 3)
                }
                
                Item { Layout.fillWidth: true }
                Txt {
                    text: Utils.mmss(Media.length)
                    font.pixelSize: 9
                    font.family: Theme.mono
                    color: Theme.fgDim
                }
            }
        }
    }
}
