import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Title, text and buttons over a scrim. Clicking outside or Escape cancels.
Rectangle {
    id: root

    property string title: ""
    property string text: ""
    property real scrimRadius: 0
    default property alias content: extraColumn.data
    property alias buttons: buttonFlow.data

    signal cancel()

    color: Appearance.colors.colScrim
    radius: root.scrimRadius
    opacity: 0

    Component.onCompleted: {
        opacity = 1;
        forceActiveFocus();
    }

    Behavior on opacity {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // Keep every key away from the page behind the dialog
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) root.cancel();
        event.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onClicked: root.cancel()
        onWheel: event => event.accepted = true
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(460, root.width - 32)
        height: column.implicitHeight + 48
        radius: Appearance.rounding.large
        color: Appearance.m3colors.m3surfaceContainerHigh

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            WindowDialogTitle {
                Layout.fillWidth: true
                text: root.title
            }

            WindowDialogParagraph {
                Layout.fillWidth: true
                text: root.text
            }

            ColumnLayout {
                id: extraColumn
                Layout.fillWidth: true
                visible: children.length > 0
                spacing: 6
            }

            // Main button first: rightmost, and on top when they don't fit in one row
            Flow {
                id: buttonFlow
                Layout.fillWidth: true
                Layout.topMargin: 4
                layoutDirection: Qt.RightToLeft
                spacing: 8
            }
        }
    }
}
