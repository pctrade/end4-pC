import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Rectangle {
    id: root
    required property var match
    property var insights: null
    property bool predictionOnly: false
    readonly property var prediction: insights?.prediction ?? null
    readonly property color foreground: predictionOnly ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer1
    implicitHeight: content.implicitHeight + 28
    radius: Appearance.rounding.large
    color: predictionOnly ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            MaterialSymbol { text: root.predictionOnly ? "query_stats" : "leaderboard"; iconSize: 24; color: root.foreground }
            StyledText {
                Layout.fillWidth: true
                text: root.predictionOnly ? Translation.tr("Match prediction") : Translation.tr("Recent %1 form").arg(root.match.format)
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.Medium
                color: root.foreground
                wrapMode: Text.Wrap
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.predictionOnly
            text: !root.insights ? Translation.tr("Loading team statistics…")
                : root.insights.stale ? Translation.tr("Team statistics are out of date. Refresh to update the prediction.")
                : !root.prediction ? Translation.tr("At least 2 completed matches in this format are needed for each team.")
                : Translation.tr("%1 is the form favourite").arg(root.prediction.home >= root.prediction.away ? root.match.home.name : root.match.away.name)
            color: root.foreground
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true
            visible: root.predictionOnly && root.prediction !== null
            spacing: 8
            Repeater {
                model: root.prediction ? [
                    { name: root.match.home.abbr, value: root.prediction.home },
                    ...(root.prediction.draw > 0 ? [{ name: Translation.tr("Draw"), value: root.prediction.draw }] : []),
                    { name: root.match.away.abbr, value: root.prediction.away }
                ] : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 72
                    radius: 13
                    color: Appearance.colors.colPrimary
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2
                        StyledText { Layout.alignment: Qt.AlignHCenter; text: modelData.name; color: Appearance.colors.colOnPrimary }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: Math.round(modelData.value * 100) + "%"
                            font.pixelSize: Appearance.font.pixelSize.title
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.predictionOnly && root.prediction !== null
            text: root.prediction ? Translation.tr("Based on %1 and %2 recent %3 results.").arg(root.prediction.homeSample).arg(root.prediction.awaySample).arg(root.match.format)
                + " " + Translation.tr("Pre-match form estimate, not a live win probability.")
                + (root.prediction.limited ? " " + Translation.tr("Limited data.") : "") : ""
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.foreground
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            visible: !root.predictionOnly && !root.insights
            text: Translation.tr("Loading team statistics…")
            color: root.foreground
        }
    }
}
