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
    readonly property var scorecard: Cricket.scorecards[root.match.id] ?? null
    readonly property var innings: root.scorecard?.innings[root.selectedInnings] ?? null
    color: Appearance.colors.colLayer1Base
    focus: true
    Keys.onEscapePressed: root.closed()
    Component.onCompleted: Cricket.loadScorecard(root.match.id)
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
                text: Translation.tr("Scorecard")
                font.pixelSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer1
            }
            RippleButton {
                implicitWidth: 40
                implicitHeight: 40
                buttonRadius: 20
                Accessible.name: Translation.tr("Open scorecard on Cricbuzz")
                onClicked: Qt.openUrlExternally(root.match.url)
                contentItem: MaterialSymbol { text: "open_in_new"; iconSize: 20; horizontalAlignment: Text.AlignHCenter; color: Appearance.colors.colSubtext }
                StyledToolTip { text: Translation.tr("Open scorecard on Cricbuzz") }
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
                    onOpenRequested: Qt.openUrlExternally(root.match.url)
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.scorecard?.venue || root.match.venue
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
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
            }
        }
    }
}
