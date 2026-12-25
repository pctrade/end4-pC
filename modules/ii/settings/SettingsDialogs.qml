import QtQuick
import qs.services

// Questions the settings pages ask, shown over the whole settings window
Item {
    id: root

    property real scrimRadius: 0

    Loader {
        anchors.fill: parent
        active: Presets.overwriteName !== ""
        sourceComponent: OverwritePresetDialog { scrimRadius: root.scrimRadius }
        onActiveChanged: if (!active) root.parent.forceActiveFocus()
    }
}
