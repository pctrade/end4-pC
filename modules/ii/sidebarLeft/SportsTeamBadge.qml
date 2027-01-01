import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: badge
    property var team: ({})
    property bool favorite: false
    readonly property bool logoLoaded: logo.status === Image.Ready
    implicitWidth: 48
    implicitHeight: 48

    MaterialShape {
        anchors.fill: parent
        shape: MaterialShape.Shape.Cookie9Sided
        implicitSize: badge.implicitWidth
        color: badge.favorite ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colLayer2, 0.55) : Appearance.colors.colSecondaryContainer
    }
    StyledText {
        anchors.centerIn: parent
        visible: !badge.logoLoaded
        text: (badge.team.abbr ?? "?").substring(0, 3)
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.Medium
        color: Appearance.colors.colOnSecondaryContainer
    }
    Image {
        id: logo
        anchors.fill: parent
        anchors.margins: 9
        source: badge.team.logo ?? ""
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
        antialiasing: true
        sourceSize: Qt.size(256, 256)
    }
}
