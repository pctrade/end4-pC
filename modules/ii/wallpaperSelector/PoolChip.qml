import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Chip in the wallpaper picker's Random panel
RippleButton {
    id: poolChip
    property string label
    implicitHeight: 32
    implicitWidth: poolChipText.implicitWidth + 28
    buttonRadius: height / 2
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    contentItem: StyledText {
        id: poolChipText
        anchors.centerIn: parent
        text: poolChip.label
        font.pixelSize: Appearance.font.pixelSize.small
        color: poolChip.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
    }
}
