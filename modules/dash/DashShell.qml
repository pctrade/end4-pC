import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets
import qs.modules.dash.modules.dashboard

Scope {
    PanelWindow {
        anchors { top: true; bottom: false; left: false; right: false }
        implicitWidth: 300
        implicitHeight: 5
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.namespace: "Dashboard"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onEntered: Panels.dashboard = true
        }
    }

    LazyPanel {
        want: Panels.dashboard
        Dashboard {}
    }

    Ipc {}

    Component.onCompleted: {
        Panels.dashboard = false;
        Weather.ready;
        ScreenTime.available;
        Phone.available;
        Keybinds.sections;
        Emojis.all;
    }
}
