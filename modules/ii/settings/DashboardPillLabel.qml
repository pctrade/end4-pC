import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * Centered icon + label for pill buttons. Never paints outside its button:
 * when space runs out the text shrinks first. The icon is only
 * dropped when the text would not fit beside it at its smallest size.
 */
Item {
    id: root

    property string icon: ""
    property string text: ""
    property color color: Appearance.colors.colOnLayer1
    property real iconSize: 18
    property real iconFill: 0
    property real spacing: 6
    property real pixelSize: Appearance.font.pixelSize.small
    property int minimumPixelSize: 11
    property int weight: Font.Medium

    readonly property bool hasIcon: icon !== ""
    readonly property real naturalWidth: Math.ceil(label.implicitWidth) + (hasIcon ? symbol.implicitWidth + spacing : 0)
    readonly property bool iconFits: width >= naturalWidth - label.implicitWidth * (1 - minimumPixelSize / pixelSize)

    implicitWidth: naturalWidth
    implicitHeight: Math.max(label.implicitHeight, hasIcon ? symbol.implicitHeight : 0)

    RowLayout {
        anchors.centerIn: parent
        width: Math.min(root.width, root.naturalWidth)
        spacing: root.spacing

        MaterialSymbol {
            id: symbol
            visible: root.hasIcon && root.iconFits
            text: root.icon
            iconSize: root.iconSize
            fill: root.iconFill
            color: root.color
        }
        StyledText {
            id: label
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.text
            font.pixelSize: root.pixelSize
            font.weight: root.weight
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: root.minimumPixelSize
            elide: Text.ElideRight
            color: root.color
        }
    }
}
