pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.colors
import qs.components
import qs.modules.lock
import qs.services
import qs.settings

// The wallpaper picker's settings (the gear in its head): the folder it
// lists, which Wallhaven downloads are saved to as well; a Wallhaven API
// key; and whether a card set grows into the wallpaper. Each field applies
// on Enter: a folder once it's found (or made), a key after Wallhaven is
// asked whether it knows it. The switch applies as it's clicked.
Rectangle {
    id: card

    property real u: 1
    // The picker's try-on colours.
    property color surface: Colors.surface_container_low
    property color ink: Colors.on_surface
    property color muted: Colors.on_surface_variant
    property color accent: Colors.primary
    property color accentInk: Colors.on_primary
    // Wallpapers listed from the folder now set.
    property int wallpaperCount: 0

    signal closeRequested

    // "", "checking", "missing", "relative", "failed" or "saved"
    property string folderStatus: ""
    property string pendingFolder: ""
    // "", "checking", "ok", "rejected" or "unreachable"
    property string keyStatus: ""
    property bool showKey: false

    readonly property bool folderEdited: folderField.text.trim().replace(/\/+$/, "") !== SettingsConfig.wallpaperDir
    readonly property bool keyEdited: keyField.text.trim() !== SettingsConfig.wallhavenApiKey
    readonly property bool usernameEdited: usernameField.text.trim().replace(/^@/, "") !== SettingsConfig.wallhavenUsername

    // Fresh fields each time it opens, the folder's ready to type over.
    function reset() {
        folderField.text = SettingsConfig.wallpaperDir;
        keyField.text = SettingsConfig.wallhavenApiKey;
        usernameField.text = SettingsConfig.wallhavenUsername;
        folderStatus = "";
        keyStatus = "";
        showKey = false;
        folderField.forceActiveFocus();
        folderField.selectAll();
    }

    function applyFolder() {
        const typed = folderField.text.trim().replace(/\/+$/, "");
        if (!typed || typed === SettingsConfig.wallpaperDir) {
            folderField.text = SettingsConfig.wallpaperDir;
            folderStatus = "";
            return;
        }
        const abs = WallpaperEngine.expandHome(typed);
        if (!abs.startsWith("/")) {
            folderStatus = "relative";
            return;
        }
        pendingFolder = typed;
        folderStatus = "checking";
        folderCheck.exec(["test", "-d", abs]);
    }

    function createFolder() {
        folderStatus = "checking";
        folderMake.exec(["mkdir", "-p", WallpaperEngine.expandHome(pendingFolder)]);
    }

    function useFolder() {
        SettingsConfig.wallpaperDir = pendingFolder;
        folderField.text = pendingFolder;
        folderStatus = "saved";
    }

    // Saved, then tried on the wallpaper on screen.
    function applyKey() {
        const key = keyField.text.trim();
        if (key !== SettingsConfig.wallhavenApiKey)
            SettingsConfig.wallhavenApiKey = key;
        keyField.text = key;
        if (!key) {
            keyStatus = "";
            return;
        }
        keyStatus = "checking";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || keyField.text.trim() !== key)
                return;
            keyStatus = xhr.status === 200 ? "ok" : xhr.status === 401 || xhr.status === 404 ? "rejected" : "unreachable";
        };
        // Wallhaven's account settings answer only to a valid key (an
        // unknown one gets a 404).
        xhr.open("GET", "https://wallhaven.cc/api/v1/settings?apikey=" + encodeURIComponent(key));
        xhr.send();
    }

    function applyUsername() {
        const user = usernameField.text.trim().replace(/^@/, "");
        SettingsConfig.wallhavenUsername = user;
        usernameField.text = user;
    }

    width: 460 * u
    height: body.implicitHeight + 40 * u
    radius: DesktopTheme.rad(20) * u
    color: Colors.withAlpha(surface, 0.95)
    border.width: 1
    border.color: Colors.withAlpha(ink, 0.12)

    Process {
        id: folderCheck
        onExited: code => {
            if (code === 0)
                card.useFolder();
            else
                card.folderStatus = "missing";
        }
    }

    Process {
        id: folderMake
        onExited: code => {
            if (code === 0)
                card.useFolder();
            else
                card.folderStatus = "failed";
        }
    }

    // Clicks stay on the card rather than reaching the deck under it.
    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = true
    }

    component Label: StyledText {
        font.pixelSize: 11 * card.u
        font.weight: Font.Bold
        font.letterSpacing: 1.2 * card.u
        color: card.muted
    }

    component Note: StyledText {
        width: parent.width
        wrapMode: Text.Wrap
        font.pixelSize: 12 * card.u
        color: card.muted
    }

    component Field: StyledTextField {
        width: parent.width
        height: 40 * card.u
        radius: DesktopTheme.rad(12) * card.u
        backgroundColor: Colors.withAlpha(card.ink, 0.06)
        borderColor: Colors.withAlpha(card.ink, 0.12)
        focusBorderColor: card.accent
        color: card.ink
        placeholderTextColor: Colors.withAlpha(card.muted, 0.7)
        selectionColor: Colors.withAlpha(card.accent, 0.4)
        selectedTextColor: card.ink
        font.pixelSize: 13 * card.u
        leftPadding: 14 * card.u
        rightPadding: 14 * card.u
        Keys.onEscapePressed: card.closeRequested()
    }

    component Chip: ClickableRect {
        id: chip

        property string label

        width: chipText.implicitWidth + 22 * card.u
        height: 28 * card.u
        radius: DesktopTheme.rad(14) * card.u
        color: chip.hovered ? Qt.lighter(card.accent, 1.08) : card.accent
        cursorShape: Qt.PointingHandCursor

        StyledText {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            font.pixelSize: 12 * card.u
            font.weight: Font.DemiBold
            color: card.accentInk
        }
    }

    Column {
        id: body

        x: 20 * card.u
        y: 20 * card.u
        width: parent.width - 40 * card.u
        spacing: 8 * card.u

        Item {
            width: parent.width
            height: 32 * card.u

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10 * card.u

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "settings"
                    filled: true
                    font.pixelSize: 20 * card.u
                    color: card.accent
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Picker settings"
                    font.pixelSize: 16 * card.u
                    font.weight: Font.Bold
                    color: card.ink
                }
            }

            ClickableRect {
                id: closeButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 32 * card.u
                height: 32 * card.u
                radius: height / 2
                color: closeButton.hovered ? Colors.withAlpha(card.ink, 0.1) : "transparent"
                cursorShape: Qt.PointingHandCursor
                onClicked: card.closeRequested()

                Glyph {
                    anchors.centerIn: parent
                    text: "close"
                    font.pixelSize: 18 * card.u
                    color: card.ink
                }
            }
        }

        Item {
            width: 1
            height: 4 * card.u
        }

        Label {
            text: "WALLPAPER FOLDER"
        }

        Field {
            id: folderField
            placeholderText: "~/Pictures/wallpapers"
            onAccepted: card.applyFolder()
            onTextEdited: card.folderStatus = ""
            KeyNavigation.tab: keyField
        }

        Note {
            text: card.folderStatus === "checking" ? "Looking for it…"
                : card.folderStatus === "missing" ? "There's no folder there yet."
                : card.folderStatus === "failed" ? "Couldn't create that folder."
                : card.folderStatus === "relative" ? "Use a full path, or one starting with ~/"
                : card.folderEdited ? "Enter to use this folder"
                : (card.wallpaperCount === 1 ? "1 wallpaper" : card.wallpaperCount + " wallpapers") + " here. Wallhaven downloads are saved here too."
            color: card.folderStatus === "missing" || card.folderStatus === "failed" || card.folderStatus === "relative" ? Colors.error : card.muted
        }

        Chip {
            visible: card.folderStatus === "missing"
            label: "Create it and use it"
            onClicked: card.createFolder()
        }

        Item {
            width: 1
            height: 8 * card.u
        }

        Label {
            text: "WALLHAVEN API KEY"
        }

        Item {
            width: parent.width
            height: keyField.height

            Field {
                id: keyField
                width: parent.width - eye.width - 8 * card.u
                placeholderText: "Optional"
                echoMode: card.showKey ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                onAccepted: card.applyKey()
                onTextEdited: card.keyStatus = ""
                KeyNavigation.tab: usernameField
            }

            ClickableRect {
                id: eye
                anchors.right: parent.right
                width: 40 * card.u
                height: 40 * card.u
                radius: DesktopTheme.rad(12) * card.u
                color: eye.hovered ? Colors.withAlpha(card.ink, 0.12) : Colors.withAlpha(card.ink, 0.06)
                cursorShape: Qt.PointingHandCursor
                onClicked: card.showKey = !card.showKey

                Glyph {
                    anchors.centerIn: parent
                    text: card.showKey ? "visibility_off" : "visibility"
                    font.pixelSize: 18 * card.u
                    color: card.ink
                }
            }
        }

        Note {
            text: card.keyStatus === "checking" ? "Asking Wallhaven…"
                : card.keyStatus === "ok" ? "Wallhaven knows this key: NSFW results are available."
                : card.keyStatus === "rejected" ? "Wallhaven doesn't accept this key."
                : card.keyStatus === "unreachable" ? "Saved, but Wallhaven couldn't be reached to check it."
                : card.keyEdited ? (keyField.text.trim() ? "Enter to save the key" : "Enter to remove the key")
                : "Optional. It unlocks NSFW results and your account's filters; find it at wallhaven.cc/settings/account"
            color: card.keyStatus === "ok" ? card.accent : card.keyStatus === "rejected" ? Colors.error : card.muted
        }

        Item {
            width: 1
            height: 8 * card.u
        }

        Label {
            text: "WALLHAVEN USERNAME"
        }

        Field {
            id: usernameField
            placeholderText: "Your wallhaven.cc username"
            onAccepted: card.applyUsername()
            KeyNavigation.tab: folderField
        }

        Note {
            text: card.usernameEdited ? "Enter to save the username"
                : "With the key, it opens your collections. Wallhaven's API doesn't expose liked favourites, only collections."
        }

        Item {
            width: 1
            height: 8 * card.u
        }

        Label {
            text: "SETTING A WALLPAPER"
        }

        // The whole row flips the switch.
        ClickableRect {
            id: animateRow

            readonly property bool checked: SettingsConfig.wallpaperAnimateChoice

            width: parent.width
            height: 40 * card.u
            radius: DesktopTheme.rad(12) * card.u
            color: animateRow.hovered ? Colors.withAlpha(card.ink, 0.1) : Colors.withAlpha(card.ink, 0.06)
            border.width: 1
            border.color: Colors.withAlpha(card.ink, 0.12)
            cursorShape: Qt.PointingHandCursor
            onClicked: SettingsConfig.wallpaperAnimateChoice = !SettingsConfig.wallpaperAnimateChoice

            StyledText {
                anchors.left: parent.left
                anchors.leftMargin: 14 * card.u
                anchors.right: track.left
                anchors.rightMargin: 12 * card.u
                anchors.verticalCenter: parent.verticalCenter
                text: "Grow the chosen card into the wallpaper"
                elide: Text.ElideRight
                font.pixelSize: 13 * card.u
                color: card.ink
            }

            // The switch, as round as the theme's controls.
            Rectangle {
                id: track
                anchors.right: parent.right
                anchors.rightMargin: 8 * card.u
                anchors.verticalCenter: parent.verticalCenter
                width: 42 * card.u
                height: 24 * card.u
                radius: Math.min(height / 2, animateRow.radius)
                color: animateRow.checked ? card.accent : Colors.withAlpha(card.ink, 0.16)

                Behavior on color {
                    ColorAnimation { duration: 160 }
                }

                Rectangle {
                    readonly property real inset: 3 * card.u

                    x: animateRow.checked ? parent.width - width - inset : inset
                    y: inset
                    width: parent.height - inset * 2
                    height: width
                    radius: Math.max(0, track.radius - inset)
                    color: animateRow.checked ? card.accentInk : card.ink

                    Behavior on x {
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Note {
            text: animateRow.checked ? "The card comes to the middle of the screen and grows into the wallpaper, then the picker closes."
                : "The wallpaper changes straight away and the deck stays open, for more browsing."
        }

        Item {
            width: 1
            height: 8 * card.u
        }

        Label {
            text: "WALLHAVEN PREVIEWS"
        }

        // The whole row flips the switch.
        ClickableRect {
            id: fullPreviewRow

            readonly property bool checked: SettingsConfig.wallhavenPreviewFull

            width: parent.width
            height: 40 * card.u
            radius: DesktopTheme.rad(12) * card.u
            color: fullPreviewRow.hovered ? Colors.withAlpha(card.ink, 0.1) : Colors.withAlpha(card.ink, 0.06)
            border.width: 1
            border.color: Colors.withAlpha(card.ink, 0.12)
            cursorShape: Qt.PointingHandCursor
            onClicked: SettingsConfig.wallhavenPreviewFull = !SettingsConfig.wallhavenPreviewFull

            StyledText {
                anchors.left: parent.left
                anchors.leftMargin: 14 * card.u
                anchors.right: fullTrack.left
                anchors.rightMargin: 12 * card.u
                anchors.verticalCenter: parent.verticalCenter
                text: "Full-resolution previews (preloaded)"
                elide: Text.ElideRight
                font.pixelSize: 13 * card.u
                color: card.ink
            }

            Rectangle {
                id: fullTrack
                anchors.right: parent.right
                anchors.rightMargin: 8 * card.u
                anchors.verticalCenter: parent.verticalCenter
                width: 42 * card.u
                height: 24 * card.u
                radius: Math.min(height / 2, fullPreviewRow.radius)
                color: fullPreviewRow.checked ? card.accent : Colors.withAlpha(card.ink, 0.16)

                Behavior on color {
                    ColorAnimation { duration: 160 }
                }

                Rectangle {
                    readonly property real inset: 3 * card.u

                    x: fullPreviewRow.checked ? parent.width - width - inset : inset
                    y: inset
                    width: parent.height - inset * 2
                    height: width
                    radius: Math.max(0, fullTrack.radius - inset)
                    color: fullPreviewRow.checked ? card.accentInk : card.ink

                    Behavior on x {
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Note {
            text: fullPreviewRow.checked ? "The full picture for the card in front and its neighbours downloads in the background and is kept on disk: flipping lands on sharp wallpapers, and ones you've seen before are instant."
                : "Like the shell's own Wallhaven browser: thumbnails while browsing, the whole file downloaded only when one is set."
        }
    }
}
