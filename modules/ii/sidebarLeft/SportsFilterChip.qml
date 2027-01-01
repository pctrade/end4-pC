import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

RippleButton {
    id: root
    property string label: ""
    property string symbol: ""
    property string badge: ""
    implicitHeight: 36
    implicitWidth: contents.implicitWidth + 24
    buttonRadius: 11
    border: !toggled
    colBorder: Appearance.colors.colOutlineVariant
    colBackground: "transparent"
    colBackgroundHover: Appearance.colors.colLayer2Hover
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRipple: Appearance.colors.colLayer2Active
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    Accessible.name: root.badge ? root.label + ": " + root.badge : root.label
    Accessible.role: Accessible.Button
    Accessible.checkable: true
    Accessible.checked: root.toggled
    contentItem: RowLayout {
        id: contents
        spacing: 6
        MaterialSymbol {
            visible: root.symbol !== ""
            text: root.symbol
            iconSize: 18
            color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.fillWidth: true
            text: root.label
            horizontalAlignment: Text.AlignHCenter
            font.weight: root.toggled ? Font.Medium : Font.Normal
            color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
        }
        StyledText {
            visible: root.badge !== ""
            text: root.badge
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
        }
    }
}
