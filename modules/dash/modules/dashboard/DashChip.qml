import QtQuick
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

// Small pill button used by the dashboard controls panel.
Rectangle {
    id: chip

    property string text: ""
    property bool active: false

    signal clicked()

    implicitWidth: label.implicitWidth + 22
    implicitHeight: 26

    radius: 13

    color: active
        ? Theme.accent(0)
        : Theme.alpha(Theme.outlineVariant, 0.25)

    Txt {
        id: label

        anchors.centerIn: parent

        text: chip.text
        font.pixelSize: 11
        font.weight: Font.Bold

        color: chip.active
            ? Theme.on(Theme.accent(0))
            : Theme.fg
    }

    Interactive {
        anchors.fill: parent
        radius: 13
        onClicked: chip.clicked()
    }
}
