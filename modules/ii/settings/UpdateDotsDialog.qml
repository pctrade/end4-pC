import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

SettingsDialog {
    id: root

    property bool naming: false
    property string error: ""
    readonly property string backupName: nameField.text.trim().replace(/[\s\/]+/g, "_").replace(/^\.+/, "")

    title: naming ? Translation.tr("Name your backup") : Translation.tr("Back up before updating?")
    text: naming
        ? Translation.tr("Your current shell is saved in %1").arg("~/.config/quickshell/backups")
        : Translation.tr("The update replaces the whole shell folder. Changes you made to its files are lost unless you back them up. Your settings and presets are not affected.")
    onCancel: DotsUpdater.askingBackup = false

    function backUpAndUpdate() {
        if (root.backupName === "" || existsProc.running) return;
        existsProc.command = ["test", "-e", `${DotsUpdater.backupsDir}/${root.backupName}`];
        existsProc.running = true;
    }

    Process {
        id: existsProc
        onExited: code => {
            if (code === 0) root.error = Translation.tr("A backup with this name already exists");
            else DotsUpdater.runUpdateDots(root.backupName);
        }
    }

    MaterialTextField {
        id: nameField
        Layout.fillWidth: true
        visible: root.naming
        placeholderText: Translation.tr("Backup name")
        text: `end4-pC-${Qt.formatDateTime(new Date(), "yyyy-MM-dd")}`
        onTextChanged: root.error = ""
        onAccepted: root.backUpAndUpdate()
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.error !== ""
        text: root.error
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colError
        wrapMode: Text.Wrap
    }

    buttons: [
        DialogButton {
            visible: root.naming
            enabled: root.backupName !== ""
            buttonText: Translation.tr("Back up and update")
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            colEnabled: Appearance.colors.colOnPrimary
            onClicked: root.backUpAndUpdate()
        },
        DialogButton {
            visible: !root.naming
            buttonText: Translation.tr("Back up")
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            colEnabled: Appearance.colors.colOnPrimary
            onClicked: {
                root.naming = true;
                nameField.forceActiveFocus();
                nameField.selectAll();
            }
        },
        DialogButton {
            visible: !root.naming
            buttonText: Translation.tr("Update without backup")
            onClicked: DotsUpdater.runUpdateDots()
        },
        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: root.cancel()
        }
    ]
}
