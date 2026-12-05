pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * A nice wrapper for date and time strings.
 */
Singleton {
    id: root

    property alias inhibit: idleInhibitor.enabled
    inhibit: false

    // Restored at startup/reload, the inhibitor showed as on but didn't stop idle (lock, suspend): it only
    // takes effect when enabled after its window is mapped. So restore it a moment later.
    function restore() {
        root.inhibit = false;
        restoreTimer.restart();
    }
    Timer {
        id: restoreTimer
        interval: 1000
        onTriggered: root.inhibit = Persistent.states.idle.inhibit
    }
    Connections {
        target: Persistent
        function onReadyChanged() {
            if (Persistent.ready) root.restore();
        }
    }
    Component.onCompleted: if (Persistent.ready) root.restore()

    function toggleInhibit(active = null) {
        if (active !== null) {
            root.inhibit = active;
        } else {
            root.inhibit = !root.inhibit;
        }
        Persistent.states.idle.inhibit = root.inhibit;
    }

    IdleInhibitor {
        id: idleInhibitor
        window: PanelWindow {
            // Inhibitor requires a "visible" surface
            // Actually not lol
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            // Just in case...
            anchors {
                right: true
                bottom: true
            }
            // Make it not interactable
            mask: Region {
                item: null
            }
        }
    }
}