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
                : root.prediction.draw > Math.max(root.prediction.home, root.prediction.away) ? Translation.tr("A draw has the highest form estimate")
                : Math.abs(root.prediction.home - root.prediction.away) < 0.005 ? Translation.tr("Evenly matched on recent form")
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
        Repeater {
            model: !root.predictionOnly && root.insights ? ["home", "away"] : []
            delegate: ColumnLayout {
                id: teamForm
                required property string modelData
                readonly property var team: root.match[modelData]
                readonly property var summary: root.insights[modelData]
                Layout.fillWidth: true
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    SportsTeamBadge { team: teamForm.team }
                    StyledText {
                        Layout.fillWidth: true
                        text: teamForm.team.name
                        wrapMode: Text.Wrap
                        font.weight: Font.Medium
                        color: root.foreground
                    }
                    StyledText {
                        text: teamForm.summary.wins + "W " + teamForm.summary.losses + "L " + teamForm.summary.draws + "D"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: root.foreground
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: teamForm.summary.games
                        delegate: Rectangle {
                            required property var modelData
                            width: 24
                            height: 24
                            radius: 8
                            color: modelData.result === "W" ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
                            StyledText {
                                anchors.centerIn: parent
                                text: modelData.result
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: modelData.result === "W" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: teamForm.summary.games.length === 0
                    text: Translation.tr("No recent results available for this format")
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
                Repeater {
                    model: teamForm.summary.games
                    delegate: StyledText {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.result + " · " + modelData.opponent + " · " + modelData.score + "\n" + modelData.status
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
        RowLayout {
            visible: !root.predictionOnly && root.insights !== null
            Layout.fillWidth: true
            StyledText { text: root.match.home.abbr; color: root.foreground }
            Item { Layout.fillWidth: true }
            StyledText { text: root.match.away.abbr; color: root.foreground }
        }
        Repeater {
            model: !root.predictionOnly && root.insights ? [
                { key: "avgRuns", label: Translation.tr("Average innings runs") },
                { key: "avgWickets", label: Translation.tr("Average wickets lost") },
                { key: "avgTaken", label: Translation.tr("Average wickets taken") },
                { key: "runRate", label: Translation.tr("Run rate") }
            ] : []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                StyledText { Layout.preferredWidth: 44; text: String(root.insights.home[modelData.key] ?? "-"); color: root.foreground; horizontalAlignment: Text.AlignHCenter }
                StyledText { Layout.fillWidth: true; text: modelData.label; color: Appearance.colors.colSubtext; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter }
                StyledText { Layout.preferredWidth: 44; text: String(root.insights.away[modelData.key] ?? "-"); color: root.foreground; horizontalAlignment: Text.AlignHCenter }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: !root.predictionOnly && (root.insights?.headToHead.length ?? 0) > 0
            text: Translation.tr("Recent head-to-head") + "\n" + (root.insights?.headToHead ?? []).map(game => game.status).join("\n")
            textFormat: Text.PlainText
            color: root.foreground
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            visible: !root.predictionOnly && root.insights !== null
            text: Translation.tr("Newest first. W: win, L: loss, D: draw, T: tie, N: no result.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            wrapMode: Text.Wrap
        }
    }
}
