import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

Item {
    id: root
    readonly property var sports: [
        ...(Config.options.sidebar.cricket.enable ? [{ id: "cricket", label: Translation.tr("Cricket"), icon: "sports_cricket" }] : []),
        ...(Config.options.sidebar.football.enable ? [{ id: "football", label: Translation.tr("Football"), icon: "sports_soccer" }] : [])
    ]
    readonly property string selectedSport: root.sports.some(sport => sport.id === Config.options.sidebar.sportsLastSport)
        ? Config.options.sidebar.sportsLastSport : root.sports[0]?.id ?? ""
    property bool cricketVisited: false
    property bool footballVisited: false

    function visitSelected() {
        if (root.selectedSport === "cricket") root.cricketVisited = true;
        if (root.selectedSport === "football") root.footballVisited = true;
    }
    Component.onCompleted: root.visitSelected()
    onSelectedSportChanged: root.visitSelected()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 12
            spacing: 8
            Repeater {
                model: root.sports
                delegate: SportsFilterChip {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 40
                    label: modelData.label
                    symbol: modelData.icon
                    toggled: root.selectedSport === modelData.id
                    onClicked: Config.options.sidebar.sportsLastSport = modelData.id
                }
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Loader {
                anchors.fill: parent
                active: root.cricketVisited && Config.options.sidebar.cricket.enable
                visible: root.selectedSport === "cricket"
                sourceComponent: CricketPage {}
            }
            Loader {
                anchors.fill: parent
                active: root.footballVisited && Config.options.sidebar.football.enable
                visible: root.selectedSport === "football"
                sourceComponent: FootballPage {}
            }
        }
    }
}
