import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

SettingsDialog {
    title: Translation.tr("Preset already exists")
    text: Translation.tr("You already have a preset named \"%1\". Do you want to overwrite it with your current setup?").arg(Presets.overwriteName.replace(/_/g, " "))
    onCancel: Presets.cancelOverwrite()

    buttons: [
        DialogButton {
            buttonText: Translation.tr("Overwrite")
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            colEnabled: Appearance.colors.colOnPrimary
            onClicked: Presets.confirmOverwrite()
        },
        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: Presets.cancelOverwrite()
        }
    ]
}
