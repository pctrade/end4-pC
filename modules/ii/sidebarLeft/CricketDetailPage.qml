import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Rectangle {
    id: root
    required property var match
    signal closed()
    property int selectedInnings: 0
    property string section: root.match.state === "pre" ? "prediction" : "scorecard"
    readonly property var scorecard: Cricket.scorecards[root.match.id] ?? null
    readonly property var innings: root.scorecard?.innings[root.selectedInnings] ?? null
    color: Appearance.colors.colLayer1Base
    focus: true
    Keys.onEscapePressed: root.closed()
    Component.onCompleted: Cricket.loadScorecard(root.match.id)
    onSectionChanged: flick.contentY = 0
    Timer {
        interval: 60000
        repeat: true
        running: root.visible && GlobalStates.sidebarLeftOpen && root.match.state === "in"
        onTriggered: Cricket.loadScorecard(root.match.id)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            RippleButton {
                implicitWidth: 40
                implicitHeight: 40
                buttonRadius: 20
                Accessible.name: Translation.tr("Back to cricket")
                onClicked: root.closed()
                contentItem: MaterialSymbol { text: "arrow_back"; iconSize: 22; horizontalAlignment: Text.AlignHCenter; color: Appearance.colors.colOnLayer1 }
            }
            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("Match details")
                font.pixelSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer1
            }
            RippleButton {
                implicitWidth: 40
                implicitHeight: 40
                buttonRadius: 20
                enabled: !Cricket.detailLoading
                Accessible.name: Translation.tr("Refresh scorecard")
                onClicked: Cricket.loadScorecard(root.match.id, true)
                contentItem: MaterialSymbol { text: "refresh"; iconSize: 20; horizontalAlignment: Text.AlignHCenter; color: Appearance.colors.colSubtext }
                StyledToolTip { text: Translation.tr("Refresh scorecard") }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { id: "scorecard", label: Translation.tr("Scorecard") },
                    { id: "stats", label: Translation.tr("Stats") },
                    { id: "prediction", label: Translation.tr("Prediction") }
                ]
                delegate: SportsFilterChip {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    label: modelData.label
                    toggled: root.section === modelData.id
                    onClicked: root.section = modelData.id
                }
            }
        }
        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: details.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ColumnLayout {
                id: details
                width: flick.width
                spacing: 14
                StyledText {
                    Layout.fillWidth: true
                    text: root.match.series.name
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
                CricketMatchCard {
                    Layout.fillWidth: true
                    match: root.match
                    insights: root.scorecard?.insights ?? root.match.insights ?? null
                    interactive: false
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.scorecard?.venue || root.match.venue
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                }
                CricketInsights {
                    Layout.fillWidth: true
                    visible: root.section !== "scorecard"
                    match: root.match
                    insights: root.scorecard?.insights ?? root.match.insights ?? null
                    predictionOnly: root.section === "prediction"
                }
                MaterialLoadingIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: Cricket.detailLoading && !root.scorecard
                    loading: visible
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: Cricket.detailFailedId === root.match.id || root.scorecard?.stale === true
                    text: Translation.tr("Could not refresh this scorecard. Try again.")
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
                SportsFilterChip {
                    visible: Cricket.detailFailedId === root.match.id || root.scorecard?.stale === true
                    label: Translation.tr("Try again")
                    enabled: !Cricket.detailLoading
                    onClicked: Cricket.loadScorecard(root.match.id)
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && !!root.scorecard?.tossWinner
                    text: root.scorecard ? Translation.tr("Toss: %1, %2").arg(root.scorecard.tossWinner).arg(root.scorecard.tossDecision) : ""
                    color: Appearance.colors.colOnLayer1
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && (root.scorecard?.playersOfTheMatch.length ?? 0) > 0
                    text: Translation.tr("Player of the match: %1").arg(root.scorecard?.playersOfTheMatch.join(", ") ?? "")
                    color: Appearance.colors.colOnLayer1
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && root.scorecard !== null && root.scorecard.innings.length === 0
                    text: Translation.tr("Batting and bowling figures will appear when the scorecard is available.")
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
                Flickable {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && (root.scorecard?.innings.length ?? 0) > 1
                    implicitHeight: 36
                    contentWidth: inningTabs.implicitWidth
                    contentHeight: 36
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: inningTabs
                        spacing: 8
                        Repeater {
                            model: root.scorecard?.innings ?? []
                            delegate: SportsFilterChip {
                                required property var modelData
                                required property int index
                                label: modelData.abbr + " · " + Translation.tr("Innings %1").arg(index + 1)
                                toggled: root.selectedInnings === index
                                onClicked: root.selectedInnings = index
                            }
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && root.innings !== null
                    implicitHeight: totals.implicitHeight + 28
                    radius: Appearance.rounding.large
                    color: Appearance.colors.colPrimaryContainer
                    ColumnLayout {
                        id: totals
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                        spacing: 6
                        StyledText {
                            Layout.fillWidth: true
                            text: root.innings?.team ?? ""
                            color: Appearance.colors.colOnPrimaryContainer
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            text: root.innings ? `${root.innings.runs ?? "-"}/${root.innings.wickets ?? "-"}${root.innings.declared ? "d" : ""}` : ""
                            font.pixelSize: Appearance.font.pixelSize.title
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: root.innings ? Translation.tr("%1 overs · Run rate %2 · Extras %3").arg(root.innings.overs).arg(root.innings.runRate ?? "-").arg(root.innings.extras ?? "-") : ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnPrimaryContainer
                            wrapMode: Text.Wrap
                        }
                    }
                }
                CricketScoreTable {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && root.innings !== null
                    players: root.innings?.batters ?? []
                }
                CricketScoreTable {
                    Layout.fillWidth: true
                    visible: root.section === "scorecard" && root.innings !== null
                    bowling: true
                    players: root.innings?.bowlers ?? []
                }
            }
        }
    }
}
