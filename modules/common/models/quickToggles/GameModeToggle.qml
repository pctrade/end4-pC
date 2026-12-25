import QtQuick
import qs.services

QuickToggleModel {
    id: root
    name: Translation.tr("Game mode")
    toggled: HyprlandConfig.gameMode
    icon: "gamepad"

    mainAction: () => HyprlandConfig.setGameMode(!HyprlandConfig.gameMode)

    tooltipText: Translation.tr("Game mode")
}
