import qs.modules.common.widgets
import qs.services

QuickToggleButton {
    id: root
    buttonIcon: "gamepad"
    toggled: HyprlandConfig.gameMode

    onClicked: HyprlandConfig.setGameMode(!HyprlandConfig.gameMode)

    StyledToolTip {
        text: Translation.tr("Game mode")
    }
}
