import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

RippleButton {
    id: root
    required property var match
    property bool featured: false
    readonly property color foreground: featured ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer1
    readonly property bool live: match.state === "in" && !Cricket.stale && !Cricket.failed
    implicitHeight: contents.implicitHeight + 28
    padding: 14
    buttonRadius: Appearance.rounding.large
    colBackground: featured ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2
    colBackgroundHover: featured ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer2Hover
    colRipple: Appearance.colors.colLayer2Active
    Accessible.name: match.home.name + ", " + match.home.score + ", " + match.away.name + ", " + match.away.score + ". " + match.status
    Accessible.description: Translation.tr("Open scorecard on Cricbuzz")
    onClicked: Qt.openUrlExternally(root.match.url)

    contentItem: ColumnLayout {
        id: contents
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StyledText {
                Layout.fillWidth: true
                text: root.match.series.name
                textFormat: Text.PlainText
                font.weight: Font.Medium
                color: root.foreground
                elide: Text.ElideRight
            }
            StyledText {
                text: root.live ? Translation.tr("Live") : root.match.format
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: root.foreground
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: [root.match.description, Qt.formatDateTime(new Date(root.match.date), "ddd d MMM, HH:mm")].filter(Boolean).join(" · ")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.foreground
            opacity: 0.7
            wrapMode: Text.Wrap
        }
        Repeater {
            model: [root.match.home, root.match.away]
            delegate: RowLayout {
                id: teamRow
                required property var modelData
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: 18
                    color: Appearance.colors.colSecondaryContainer
                    StyledText {
                        anchors.centerIn: parent
                        text: teamRow.modelData.abbr.substring(0, 4)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: teamRow.modelData.name + (root.live && teamRow.modelData.batting ? " *" : "")
                    textFormat: Text.PlainText
                    color: root.foreground
                    wrapMode: Text.Wrap
                }
                ColumnLayout {
                    Layout.maximumWidth: contents.width * 0.48
                    spacing: 2
                    StyledText {
                        Layout.fillWidth: true
                        text: teamRow.modelData.score || (root.match.state === "pre" ? "" : Translation.tr("Yet to bat"))
                        font.pixelSize: teamRow.modelData.innings.length > 1 ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.larger
                        font.weight: Font.DemiBold
                        color: root.foreground
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: teamRow.modelData.overs !== ""
                        text: Translation.tr("%1 overs").arg(teamRow.modelData.overs)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: root.foreground
                        opacity: 0.7
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.match.state === "pre" ? root.match.venue : root.match.status
            textFormat: Text.PlainText
            color: root.foreground
            font.pixelSize: Appearance.font.pixelSize.smaller
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("Open scorecard")
                color: root.foreground
                font.pixelSize: Appearance.font.pixelSize.smaller
                opacity: 0.7
            }
            MaterialSymbol {
                text: "arrow_outward"
                iconSize: 16
                color: root.foreground
            }
        }
    }
}
