import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Rectangle {
    id: root
    required property var match
    property var insights: match.insights ?? null
    property bool interactive: true
    readonly property var prediction: root.insights?.prediction ?? null
    signal openRequested()
    readonly property bool live: match.state === "in" && !Cricket.stale && !Cricket.failed
    implicitHeight: contents.implicitHeight + 28
    radius: Appearance.rounding.normal
    color: cardHover.hovered ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
    activeFocusOnTab: root.interactive
    border.width: activeFocus ? 1 : 0
    border.color: Appearance.colors.colPrimary
    Accessible.name: match.home.name + ", " + match.home.score + ", " + match.away.name + ", " + match.away.score + ". " + match.status
    Accessible.role: root.interactive ? Accessible.Button : Accessible.StaticText
    Accessible.description: Translation.tr("Open scorecard")
    Accessible.onPressAction: root.openRequested()
    Keys.onReturnPressed: root.openRequested()
    Keys.onSpacePressed: root.openRequested()
    HoverHandler { id: cardHover; enabled: root.interactive; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: root.interactive; onTapped: root.openRequested() }

    ColumnLayout {
        id: contents
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                implicitWidth: kickoff.implicitWidth + 20
                implicitHeight: 26
                radius: 13
                color: root.live ? Appearance.colors.colTertiary : Appearance.colors.colSecondaryContainer
                StyledText {
                    id: kickoff
                    anchors.centerIn: parent
                    text: root.live ? Translation.tr("Live") : root.match.state === "post" ? Translation.tr("Final") : Qt.formatDateTime(new Date(root.match.date), "HH:mm")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                    color: root.live ? Appearance.colors.colOnTertiary : Appearance.colors.colOnSecondaryContainer
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: root.match.description
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledText { text: root.match.format; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
            MaterialSymbol { text: "leaderboard"; iconSize: 20; color: Appearance.colors.colSubtext }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 10
                SportsTeamBadge { team: root.match.home; favorite: root.live && team.batting }
                StyledText {
                    Layout.fillWidth: true
                    text: root.match.home.name
                    textFormat: Text.PlainText
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer2
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                }
            }
            StyledText { text: "vs"; font.weight: Font.DemiBold; color: Appearance.colors.colSubtext }
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 10
                StyledText {
                    Layout.fillWidth: true
                    text: root.match.away.name
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignRight
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer2
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                }
                SportsTeamBadge { team: root.match.away; favorite: root.live && team.batting }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: root.match.home.score !== "" || root.match.away.score !== ""
            spacing: 6
            Repeater {
                model: [root.match.home, root.match.away]
                delegate: Rectangle {
                    id: scoreBox
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: scores.implicitHeight + 16
                    radius: 13
                    color: Appearance.colors.colSecondaryContainer
                    ColumnLayout {
                        id: scores
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            text: scoreBox.modelData.score || Translation.tr("Yet to bat")
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnSecondaryContainer
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: scoreBox.modelData.overs !== ""
                            text: Translation.tr("%1 overs").arg(scoreBox.modelData.overs)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnSecondaryContainer
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: root.prediction !== null && root.match.state !== "post"
            spacing: 3
            Repeater {
                model: root.prediction ? [
                    { name: root.match.home.abbr, value: root.prediction.home, bg: Appearance.colors.colPrimary, fg: Appearance.colors.colOnPrimary },
                    ...(root.prediction.draw > 0 ? [{ name: Translation.tr("Draw"), value: root.prediction.draw, bg: Appearance.colors.colSurfaceContainerHighest, fg: Appearance.colors.colOnLayer2 }] : []),
                    { name: root.match.away.abbr, value: root.prediction.away, bg: Appearance.colors.colTertiary, fg: Appearance.colors.colOnTertiary }
                ] : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: Math.max(0.18, modelData.value) * 100
                    implicitHeight: 28
                    radius: 10
                    color: modelData.bg
                    StyledText {
                        anchors.centerIn: parent
                        text: modelData.name + " · " + Math.round(modelData.value * 100) + "%"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.Medium
                        color: modelData.fg
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.match.state !== "post" && root.insights !== null
            text: !root.prediction ? Translation.tr("Not enough recent form for a prediction")
                : root.prediction.limited ? Translation.tr("Pre-match form estimate · Limited data") : Translation.tr("Pre-match form estimate")
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            text: root.match.state === "pre" ? root.match.venue : root.match.status
            textFormat: Text.PlainText
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            text: Qt.formatDateTime(new Date(root.match.date), "ddd d MMM")
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
