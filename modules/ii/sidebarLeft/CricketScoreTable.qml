import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ColumnLayout {
    id: root
    required property var players
    property bool bowling: false
    readonly property var columns: bowling
        ? [{ key: "overs", label: "O", size: 32 }, { key: "maidens", label: "M", size: 22 }, { key: "runs", label: "R", size: 26 }, { key: "wickets", label: "W", size: 22 }, { key: "economy", label: "Econ", size: 40 }]
        : [{ key: "runs", label: "R", size: 26 }, { key: "balls", label: "B", size: 26 }, { key: "fours", label: "4s", size: 22 }, { key: "sixes", label: "6s", size: 22 }, { key: "strikeRate", label: "SR", size: 40 }]
    spacing: 4

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        spacing: 4
        StyledText {
            Layout.fillWidth: true
            text: root.bowling ? Translation.tr("Bowling") : Translation.tr("Batting")
            font.weight: Font.Medium
            color: Appearance.colors.colOnLayer1
        }
        Repeater {
            model: root.columns
            delegate: StyledText {
                required property var modelData
                Layout.preferredWidth: modelData.size
                text: modelData.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                horizontalAlignment: Text.AlignRight
                color: Appearance.colors.colSubtext
            }
        }
    }
    Repeater {
        model: root.players
        delegate: Rectangle {
            id: playerRow
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: content.implicitHeight + 16
            radius: 10
            color: Appearance.colors.colLayer2
            ColumnLayout {
                id: content
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    StyledText {
                        Layout.fillWidth: true
                        text: playerRow.modelData.name
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer2
                    }
                    Repeater {
                        model: root.columns
                        delegate: StyledText {
                            required property var modelData
                            Layout.preferredWidth: modelData.size
                            text: String(playerRow.modelData[modelData.key] ?? "-")
                            horizontalAlignment: Text.AlignRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer2
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: !root.bowling && text !== ""
                    text: playerRow.modelData.dismissal ?? ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
