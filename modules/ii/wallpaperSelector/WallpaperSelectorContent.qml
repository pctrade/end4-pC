import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io

MouseArea {
    id: root
    property int columns: Config.options.wallpaperSelector.columns || 4
    property real previewCellAspectRatio: 4 / 3
    property bool useDarkMode: Appearance.m3colors.darkmode
    property bool showControls: false
    property string source: "local"
    readonly property bool kpSource: source === "kpopping" || source === "youtube"
    property string selectedResolution: "1080p"
    property string selectedColorGroup: ""
    property bool toolbarVisible: showControls || Config.options.wallpaperSelector.showSearchbar
    property bool filterFieldFocused: false
    property Item activeFilterField: null

    property var quickDirs: [
        { icon: "home",       name: "Home   ",       path: `${Directories.home}`,                alwaysVisible: Config.options.wallpaperSelector.showHomePath },
        { icon: "wallpaper",  name: "Wallpapers   ", path: `${Directories.pictures}/Wallpapers`, alwaysVisible: true },
        { 
            icon: "image",     
            name: Config.options.wallpaperSelector.userPath?.trim().length > 0 
                ? Config.options.wallpaperSelector.userPath.split("/").filter(s => s.length > 0).pop() + "   "
                : "Custom   ",
            path: Config.options.wallpaperSelector.userPath, 
            alwaysVisible: Config.options.wallpaperSelector.userPath?.trim().length > 0 
        }
    ]

    // Wallhaven 9-color filter groups — surfaced in the header array like blapples' picker.
    readonly property var wallhavenColorGroups: [
        { hex: "cc0000", name: Translation.tr("Red"),       q: "660000,990000,cc0000,cc3333" },
        { hex: "ff6600", name: Translation.tr("Orange"),    q: "ffcc33,ff9900,ff6600" },
        { hex: "cccc33", name: Translation.tr("Yellow"),    q: "666600,999900,cccc33,ffff00" },
        { hex: "669900", name: Translation.tr("Green"),     q: "77cc33,669900,336600" },
        { hex: "66cccc", name: Translation.tr("Cyan"),      q: "66cccc,0099cc" },
        { hex: "0066cc", name: Translation.tr("Blue"),      q: "0066cc,0099cc,333399" },
        { hex: "663399", name: Translation.tr("Purple"),    q: "ea4c88,993399,663399,333399" },
        { hex: "996633", name: Translation.tr("Brown"),     q: "cc6633,996633,663300" },
        { hex: "999999", name: Translation.tr("Grayscale"), q: "000000,999999,cccccc,ffffff,424153" }
    ]

    function updateThumbnails() {
        const item = gridLoader.item;
        const totalImageMargin = (Appearance.sizes.wallpaperSelectorItemMargins + Appearance.sizes.wallpaperSelectorItemPadding) * 2;
        const cellW = item?.cellWidth ?? (wallpaperGridBackground.width / root.columns);
        const cellH = item?.cellHeight ?? (cellW / root.previewCellAspectRatio);
        const thumbnailSizeName = Images.thumbnailSizeNameForDimensions(cellW - totalImageMargin, cellH - totalImageMargin);
        Qt.callLater(() => Wallpapers.generateThumbnail(thumbnailSizeName));
    }

    // As in stock ii: generate thumbnails for each folder as it is opened.
    Connections {
        target: Wallpapers
        function onDirectoryChanged() {
            root.updateThumbnails();
        }
    }

    function handleFilePasting(event) {
        const currentClipboardEntry = Cliphist.entries[0];
        if (/^\d+\tfile:\/\/\S+/.test(currentClipboardEntry)) {
            const url = StringUtils.cleanCliphistEntry(currentClipboardEntry);
            Wallpapers.setDirectory(FileUtils.trimFileProtocol(decodeURIComponent(url)));
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }

    function selectWallpaperPath(filePath) {
        if (filePath && filePath.length > 0) {
            if (GlobalStates.wallpaperSelectorTarget === "lockWall") {
                Wallpapers.select(filePath, root.useDarkMode, finalPath => {
                    Config.options.background.lockWall = finalPath;
                    GlobalStates.wallpaperSelectorTarget = "wallpaper";
                    GlobalStates.wallpaperSelectorOpen = false;
                });
            } else {
                // Stop preview FIRST so wallpaperPath reverts to the old wallpaper,
                // then select() sets confirmedPath to the new one — this causes
                // onWallpaperPathChanged to fire with the real transition animation.
                if (Config.options.background.enableWallpaperPreview)
                    Wallpapers.stopPreview();
                Wallpapers.select(filePath, root.useDarkMode);
            }
        }
    }

    acceptedButtons: Qt.BackButton | Qt.ForwardButton
    onPressed: event => {
        if (event.button === Qt.BackButton) {
            Wallpapers.navigateBack();
        } else if (event.button === Qt.ForwardButton) {
            Wallpapers.navigateForward();
        }
    }

    Keys.onPressed: event => {
        if (root.kpSource && (event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_P || event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
            if (event.key === Qt.Key_P) gridLoader.item?.queueCurrent();
            else gridLoader.item?.reorderCurrent(event.key === Qt.Key_Up ? -1 : 1);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape) {
            Wallpapers.stopPreview();
            GlobalStates.wallpaperSelectorOpen = false;
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
            root.handleFilePasting(event);
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
            if (Config.options.wallpaperSelector.showSearchbar) {
                Config.options.wallpaperSelector.showSearchbar = false
                showControls = false
            } else {
                showControls = !showControls
            }
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Up) {
            Wallpapers.navigateUp();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left) {
            Wallpapers.navigateBack();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Right) {
            Wallpapers.navigateForward();
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            if (!root.filterFieldFocused) gridLoader.item?.moveSelection(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            if (!root.filterFieldFocused) gridLoader.item?.moveSelection(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            if (!root.filterFieldFocused) gridLoader.item?.moveSelection(-root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            if (!root.filterFieldFocused) gridLoader.item?.moveSelection(root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!root.filterFieldFocused) gridLoader.item?.activateCurrent(event.modifiers);
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            if (!root.filterFieldFocused) {
                root.activeFilterField?.forceActiveFocus();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Slash) {
            root.activeFilterField?.forceActiveFocus();
            event.accepted = true;
        } else {
            const field = root.activeFilterField;
            if (field && event.text.length > 0 && !root.filterFieldFocused) {
                field.text += event.text;
                field.cursorPosition = field.text.length;
                field.forceActiveFocus();
            }
            event.accepted = true;
        }
    }

    implicitHeight: mainLayout.implicitHeight
    implicitWidth: mainLayout.implicitWidth

    StyledRectangularShadow {
        target: wallpaperGridBackground
    }

    Rectangle {
        id: wallpaperGridBackground
        WindowGlass {
            anchors.fill: parent
            glassEnabled: (parent?.color.a ?? 0) > 0
            cardRadius: parent?.radius ?? 0
            tint: parent?.color ?? 'transparent'
        }
        anchors {
            fill: parent
            margins: Appearance.sizes.elevationMargin
        }
        focus: true
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        color: ColorSchemes.current !== "" ? Qt.rgba(Appearance.colors.colUiBackground.r, Appearance.colors.colUiBackground.g, Appearance.colors.colUiBackground.b, 1) : Appearance.colors.colUiBackground
        radius: Appearance.rounding.screenRounding + 5

        implicitWidth: gridColumnLayout.implicitWidth
        implicitHeight: gridColumnLayout.implicitHeight

        Item {
            anchors { fill: parent; margins: 8 }
            z: 0

            Rectangle {
                anchors.fill: parent
                radius: wallpaperGridBackground.radius - 4
                color: ColorSchemes.current !== "" ? wallpaperGridBackground.color : Appearance.colors.colLayer2
                visible: !Config.options.wallpaperSelector.showBlurBackground && !Config.options.background.widgets.glass.enable
            }

            StyledImage {
                id: wallpaperBgImage
                anchors.fill: parent
                visible: Config.options.wallpaperSelector.showBlurBackground
                fillMode: Image.PreserveAspectCrop
                source: Config.options.wallpaperSelector.showBlurBackground ? Config.options.background.wallpaperPath : ""
                // Only shown under a radius 48 blur, so a small decode looks the same
                // and stays small enough for the pixmap cache to keep it between openings
                sourceSize: Qt.size(480, 480)
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: wallpaperGridBackground.width - 16
                        height: wallpaperGridBackground.height - 16
                        radius: wallpaperGridBackground.radius - 4
                    }
                }
            }

            FastBlur {
                anchors.fill: parent
                z: 0
                visible: Config.options.wallpaperSelector.showBlurBackground
                source: wallpaperBgImage
                radius: 48
                layer.enabled: visible
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: wallpaperGridBackground.width - 16
                        height: wallpaperGridBackground.height - 16
                        radius: wallpaperGridBackground.radius - 4
                    }
                }
            }
        }

        RowLayout {
            id: mainLayout
            anchors.fill: parent
            anchors.topMargin: 0
            anchors.bottomMargin: 8
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: -4
            z: 1

            ColumnLayout {
                id: gridColumnLayout
                Layout.fillWidth: true
                Layout.fillHeight: true

                Item {
                    id: topBar
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.leftMargin: 20
                    implicitHeight: 56

                    RowLayout {
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        MaterialShapeWrappedMaterialSymbol {
                            wrappedShape: MaterialShape.Shape.Gem
                            text: "image"
                            iconSize: Appearance.font.pixelSize.larger
                        }

                        StyledText {
                            text: Translation.tr("Wallpaper Selector")
                            font.pixelSize: Appearance.font.pixelSize.large
                        }
                    }

                    Toolbar {
                        anchors.centerIn: parent
                        visible: root.source !== "blapples" && root.source !== "naive" && root.source !== "wallhaven" && !root.kpSource
                        colBackground: Appearance.colors.colLayer1
                        outerShadow: true
                        glass: true

                        Loader {
                            active: root.source === "local"
                            visible: active
                            // Folder buttons + Random; replaced by the search box while there's search text
                            // (typing anywhere in the picker types here).
                            sourceComponent: RowLayout {
                                spacing: 4
                                Repeater {
                                    model: root.quickDirs
                                    delegate: RippleButton {
                                        id: dirBtn
                                        required property var modelData
                                        implicitHeight: 38
                                        buttonRadius: height / 2
                                        visible: modelData.alwaysVisible && !filterField.visible
                                        toggled: Wallpapers.directory === Qt.resolvedUrl(modelData.path)
                                        colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                        colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                        onClicked: Wallpapers.setDirectory(modelData.path)
                                        contentItem: RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 6
                                            MaterialSymbol {
                                                text: dirBtn.modelData.icon
                                                iconSize: Appearance.font.pixelSize.larger
                                                color: dirBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                                fill: dirBtn.toggled ? 1 : 0
                                            }
                                            StyledText {
                                                text: dirBtn.modelData.name
                                                color: dirBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }
                                        }
                                    }
                                }
                                RippleButton {
                                    id: randomBtn
                                    visible: !filterField.visible
                                    implicitHeight: 38
                                    buttonRadius: height / 2
                                    toggled: randomPanel.open
                                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                    onClicked: Wallpapers.randomFromPool()
                                    altAction: () => {
                                        randomPanel.open = !randomPanel.open;
                                        if (randomPanel.open) Wallpapers.scanPool();
                                    }
                                    contentItem: RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 6
                                        MaterialSymbol {
                                            text: "casino"
                                            iconSize: Appearance.font.pixelSize.larger
                                            color: randomBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            fill: randomBtn.toggled ? 1 : 0
                                        }
                                        StyledText {
                                            text: Translation.tr("Random")
                                            color: randomBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                        }
                                    }
                                    StyledToolTip {
                                        text: Translation.tr("Random wallpaper\nRight-click: choose folders and file types")
                                    }
                                }
                                ToolbarTextField {
                                    id: filterField
                                    visible: text.length > 0
                                    Layout.preferredWidth: 360
                                    Component.onCompleted: {
                                        root.activeFilterField = filterField
                                        Wallpapers.searchQuery = text
                                    }
                                    Component.onDestruction: if (root.activeFilterField === filterField) root.activeFilterField = null
                                    placeholderText: Translation.tr("Search wallpapers")
                                    clip: true
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    onTextChanged: Wallpapers.searchQuery = text
                                    onActiveFocusChanged: root.filterFieldFocused = activeFocus
                                    // emptied: the folder buttons come back, keys go to the grid again
                                    onVisibleChanged: if (!visible && activeFocus) wallpaperGridBackground.forceActiveFocus()
                                    Keys.onPressed: event => {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
                                            root.handleFilePasting(event);
                                            event.accepted = true;
                                            return;
                                        }
                                        // type-to-search keeps focus here, so arrows and Enter drive the grid
                                        // (Enter picks the selected wallpaper; the search text stays)
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            gridLoader.item?.activateCurrent(event.modifiers);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (!(event.modifiers & Qt.AltModifier)) {
                                            const step = event.key === Qt.Key_Up ? -root.columns : event.key === Qt.Key_Down ? root.columns
                                                : event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0;
                                            if (step !== 0) {
                                                gridLoader.item?.moveSelection(step);
                                                event.accepted = true;
                                                return;
                                            }
                                        }
                                        event.accepted = false;
                                    }
                                }
                            }
                        }

                        Loader {
                            active: root.source !== "local" && root.source !== "blapples" && root.source !== "naive" && root.source !== "wallhaven" && !root.kpSource
                            visible: active
                            sourceComponent: RowLayout {
                                spacing: 4
                                Repeater {
                                    model: ["1080p", "2K", "4K"]
                                    delegate: RippleButton {
                                        required property string modelData
                                        implicitHeight: 38
                                        buttonRadius: height / 2
                                        toggled: root.selectedResolution === modelData
                                        colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                        colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                        onClicked: root.selectedResolution = modelData
                                        contentItem: StyledText {
                                            anchors.centerIn: parent
                                            text: modelData
                                            color: parent.toggled
                                                ? Appearance.colors.colOnSecondaryContainer
                                                : Appearance.colors.colOnLayer2
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Loader {
                        active: root.source === "naive" || root.source === "blapples" || root.source === "wallhaven"
                        visible: active
                        anchors.centerIn: parent
                        sourceComponent: CustomColorSelectionArray {
                            currentValue: root.source === "wallhaven" ? WallhavenSearch.colors : root.selectedColorGroup
                            options: root.source === "wallhaven"
                                ? [{ value: "", displayName: Translation.tr("All colors"), color: "transparent", rainbow: true }]
                                    .concat(root.wallhavenColorGroups.map(g => ({ value: g.q, displayName: g.name, color: "#" + g.hex })))
                                : [
                                    { value: "",       displayName: Translation.tr("All colors"), color: "transparent", rainbow: true },
                                    { value: "red",    displayName: Translation.tr("Red"),        color: "#E0483E" },
                                    { value: "orange", displayName: Translation.tr("Orange"),     color: "#E08A3E" },
                                    { value: "yellow", displayName: Translation.tr("Yellow"),     color: "#E0C93E" },
                                    { value: "green",  displayName: Translation.tr("Green"),      color: "#6CBF5C" },
                                    { value: "blue",   displayName: Translation.tr("Blue"),       color: "#4C7FE0" },
                                    { value: "purple", displayName: Translation.tr("Purple"),     color: "#8A5CE0" },
                                ]
                            onSelected: newValue => {
                                if (root.source === "wallhaven") {
                                    // setColor toggles: picking the active color clears it.
                                    // Skip only the no-op "All colors" while already clear.
                                    if (newValue === "" && WallhavenSearch.colors === "") return
                                    WallhavenSearch.setColor(newValue)
                                } else {
                                    root.selectedColorGroup = newValue
                                }
                            }
                        }
                    }

                    RowLayout {
                        anchors {
                            right: parent.right
                            rightMargin: 8
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 6

                        StyledComboBox {
                            id: sourceCombo
                            glass: true
                            implicitWidth: 120
                            model: [
                                { value: "local",     displayName: Translation.tr("Local") },
                                { value: "wallhaven", displayName: Translation.tr("Wallhaven") },
                                { value: "kpopping",  displayName: Translation.tr("Kpopping") },
                                { value: "youtube",   displayName: Translation.tr("YouTube") },
                                { value: "blapples",  displayName: Translation.tr("Blapples") },
                                { value: "naive",     displayName: Translation.tr("NA-ive") },
                                { value: "unsplash",  displayName: Translation.tr("Unsplash") },
                                { value: "pexels",    displayName: Translation.tr("Pexels") },
                            ]
                            textRole: "displayName"
                            function pick(src) {
                                const i = model.findIndex(m => m.value === src);
                                if (i >= 0) currentIndex = i;
                            }
                            Component.onCompleted: pick(Kpopping.initialPickerSource())
                            Connections {
                                target: Kpopping
                                function onPickerSourceRequested(src) { sourceCombo.pick(src) }
                            }
                            onCurrentIndexChanged: {
                                root.source = model[currentIndex].value
                                Kpopping.pickerSource = root.source
                                if (root.kpSource) Kpopping.setSource(root.source)
                                root.forceActiveFocus()
                            }
                        }

                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: height / 2
                            toggled: root.toolbarVisible
                            glass: true
                            colBackground: Appearance.colors.colSecondaryContainer
                            onClicked: {
                                if (Config.options.wallpaperSelector.showSearchbar) {
                                    Config.options.wallpaperSelector.showSearchbar = false
                                    showControls = false
                                } else {
                                    showControls = !showControls
                                }
                            }
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.source === "local" ? "more_horiz" : "search"
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.toolbarVisible
                                    ? Appearance.colors.colOnPrimary
                                    : Appearance.colors.colOnSecondaryContainer
                            }
                            StyledToolTip {
                                text: root.source === "local" ? Translation.tr("More tools: system file picker, random, light/dark, thumbnails, sort (Ctrl+F)")
                                    : Translation.tr("Toggle search toolbar (Ctrl+F)")
                            }
                        }
                    }
                }

                Item {
                    id: gridDisplayRegion
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Loader {
                        id: gridLoader
                        anchors.fill: parent
                        sourceComponent: root.source === "local" ? localGridComponent
                            : root.kpSource ? kpoppingGridComponent
                            : root.source === "wallhaven" ? wallhavenGridComponent
                            : onlineGridComponent
                    }

                    Component {
                        id: localGridComponent
                        LocalWallpaperGrid {
                            columns: root.columns
                            previewCellAspectRatio: root.previewCellAspectRatio
                            onWallpaperSelected: path => root.selectWallpaperPath(path)
                        }
                    }

                    Component {
                        id: kpoppingGridComponent
                        KpoppingGrid {
                            columns: root.columns
                        }
                    }

                    Component {
                        id: wallhavenGridComponent
                        WallhavenSearchGrid {
                            columns: root.columns
                            previewCellAspectRatio: root.previewCellAspectRatio
                            useDarkMode: root.useDarkMode
                            onWallpaperApplied: {
                                if (Config.options.wallpaperSelector.closeAfterSelection)
                                    GlobalStates.wallpaperSelectorOpen = false;
                            }
                        }
                    }

                    Component {
                        id: onlineGridComponent
                        OnlineWallpaperGrid {
                            provider: root.source
                            resolution: root.selectedResolution
                            colorGroup: root.selectedColorGroup
                            onWallpaperSelected: path => root.selectWallpaperPath(path)
                            onUpdateThumbnailsRequested: root.updateThumbnails()
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        visible: randomPanel.open
                        z: 9
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: randomPanel.open = false
                    }

                    BouncyPopup {
                        id: randomPanel
                        transformOrigin: Item.Top
                        z: 10
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.topMargin: 4
                        implicitWidth: 460
                        implicitHeight: randomContent.implicitHeight + 28
                        onOpenChanged: if (!open) wallpaperGridBackground.forceActiveFocus()

                        StyledRectangularShadow {
                            target: randomBackground
                        }

                        Rectangle {
                            id: randomBackground
                            anchors.fill: parent
                            radius: Appearance.rounding.normal
                            color: Appearance.m3colors.m3surfaceContainer
                            border.width: 1
                            border.color: Appearance.colors.colLayer0Border

                            ColumnLayout {
                                id: randomContent
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: 14
                                }
                                spacing: 8

                                StyledText {
                                    text: Translation.tr("Random wallpapers come from")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    PoolChip {
                                        label: Translation.tr("All types")
                                        toggled: Persistent.states.wallpaperRandom.types.length === 0
                                        onClicked: Wallpapers.togglePoolType("")
                                    }
                                    Repeater {
                                        model: [
                                            { value: "image", label: Translation.tr("Images") },
                                            { value: "gif",   label: Translation.tr("GIFs") },
                                            { value: "video", label: Translation.tr("Videos") },
                                        ]
                                        delegate: PoolChip {
                                            required property var modelData
                                            label: modelData.label
                                            toggled: Persistent.states.wallpaperRandom.types.includes(modelData.value)
                                            onClicked: Wallpapers.togglePoolType(modelData.value)
                                        }
                                    }
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    PoolChip {
                                        label: Translation.tr("All folders")
                                        toggled: Wallpapers.poolDirs.length === 0
                                        onClicked: Wallpapers.togglePoolDir("")
                                    }
                                    // Wallpapers' top-level folders, then any other chosen folder (click to remove)
                                    Repeater {
                                        model: Wallpapers.poolTopFolders.map(f => `${Wallpapers.poolRoot}/${f}`)
                                            .concat(Wallpapers.poolDirs.filter(d => !Wallpapers.poolTopFolders.map(f => `${Wallpapers.poolRoot}/${f}`).includes(d)))
                                        delegate: PoolChip {
                                            required property string modelData
                                            label: Wallpapers.poolLabel(modelData)
                                            toggled: Wallpapers.poolDirs.includes(modelData)
                                            onClicked: Wallpapers.togglePoolDir(modelData)
                                        }
                                    }
                                    PoolChip {
                                        // any folder: open it in the picker, then add it here (subfolders included)
                                        readonly property string openDir: { try { return decodeURIComponent(Wallpapers.effectiveDirectory); } catch (e) { return Wallpapers.effectiveDirectory; } }
                                        visible: openDir !== Wallpapers.poolRoot && !Wallpapers.poolDirs.includes(openDir)
                                        label: "+ " + Translation.tr("Add the open folder (%1)").arg(Wallpapers.poolLabel(openDir))
                                        onClicked: Wallpapers.togglePoolDir(openDir)
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Translation.tr("%1 wallpapers · Random button and Super+Shift+W").arg(Wallpapers.poolCount)
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                    RippleButton {
                                        id: pickRandomBtn
                                        implicitHeight: 36
                                        implicitWidth: pickRandomRow.implicitWidth + 28
                                        buttonRadius: height / 2
                                        enabled: Wallpapers.poolCount > 0
                                        colBackground: Appearance.colors.colPrimary
                                        colBackgroundHover: Appearance.colors.colPrimaryHover
                                        colRipple: Appearance.colors.colPrimaryActive
                                        onClicked: Wallpapers.randomFromPool()
                                        contentItem: RowLayout {
                                            id: pickRandomRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            MaterialSymbol {
                                                text: "casino"
                                                iconSize: Appearance.font.pixelSize.larger
                                                color: Appearance.colors.colOnPrimary
                                            }
                                            StyledText {
                                                text: Translation.tr("Pick random")
                                                color: Appearance.colors.colOnPrimary
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: sortMenuDismissArea
                        anchors.fill: parent
                        visible: sortMenuPopup.open
                        z: 9
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: sortMenuPopup.open = false
                    }

                    BouncyPopup {
                        id: sortMenuPopup
                        transformOrigin: Item.Bottom
                        z: 10
                        anchors.bottom: extraOptions.top
                        anchors.horizontalCenter: extraOptions.horizontalCenter
                        anchors.bottomMargin: 8
                        implicitWidth: sortMenuContent.implicitWidth + 24
                        implicitHeight: sortMenuContent.implicitHeight + 20

                        StyledRectangularShadow {
                            target: sortMenuBackground
                        }

                        Rectangle {
                            id: sortMenuBackground
                            anchors.fill: parent
                            radius: Appearance.rounding.normal
                            color: Appearance.m3colors.m3surfaceContainer
                            border.width: 1
                            border.color: Appearance.colors.colLayer0Border

                            ColumnLayout {
                                id: sortMenuContent
                                anchors.centerIn: parent
                                spacing: 3

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 10
                                    Layout.rightMargin: 10
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 2
                                    text: Translation.tr("Sort wallpapers")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }

                                Repeater {
                                    model: [
                                        { id: "custom",   name: Translation.tr("Custom (manual order)"), icon: "dashboard_customize" },
                                        { id: "time",     name: Translation.tr("Date added (newest first)"), icon: "schedule" },
                                        { id: "time_rev", name: Translation.tr("Date added (oldest first)"), icon: "history" },
                                        { id: "name",     name: Translation.tr("Name (A to Z)"), icon: "sort_by_alpha" },
                                        { id: "name_rev", name: Translation.tr("Name (Z to A)"), icon: "sort_by_alpha" },
                                        { id: "size",     name: Translation.tr("Size (largest first)"), icon: "straighten" },
                                        { id: "size_rev", name: Translation.tr("Size (smallest first)"), icon: "straighten" },
                                    ]

                                    delegate: RippleButton {
                                        id: sortItemBtn
                                        required property var modelData
                                        implicitHeight: 32
                                        implicitWidth: 230
                                        buttonRadius: Appearance.rounding.small
                                        toggled: Wallpapers.sortMode === modelData.id
                                        colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                        colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                        onClicked: {
                                            Wallpapers.setSortMode(modelData.id);
                                            sortMenuPopup.open = false;
                                        }

                                        contentItem: RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            MaterialSymbol {
                                                text: sortItemBtn.modelData.icon
                                                iconSize: Appearance.font.pixelSize.normal
                                                color: sortItemBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: sortItemBtn.modelData.name
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                color: sortItemBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }

                                            MaterialSymbol {
                                                visible: sortItemBtn.toggled
                                                text: "check"
                                                iconSize: Appearance.font.pixelSize.small
                                                color: Appearance.colors.colPrimary
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        id: extraOptions
                        anchors {
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                            bottomMargin: 8
                        }
                        spacing: 6
                        z: root.toolbarVisible ? 2 : -1
                        opacity: root.toolbarVisible ? 1 : 0
                        transform: Translate {
                            y: root.toolbarVisible ? 0 : 20
                            Behavior on y {
                                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }

                        Loader {
                            active: root.source === "local"
                            visible: active
                            sourceComponent: Toolbar {
                                glass: true
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: {
                                        Wallpapers.openFallbackPicker(root.useDarkMode);
                                        GlobalStates.wallpaperSelectorOpen = false;
                                    }
                                    altAction: () => {
                                        Wallpapers.openFallbackPicker(root.useDarkMode);
                                        GlobalStates.wallpaperSelectorOpen = false;
                                        Config.options.wallpaperSelector.useSystemFileDialog = true;
                                    }
                                    text: "open_in_new"
                                    StyledToolTip {
                                        text: Translation.tr("Use the system file picker instead\nRight-click to make this the default behavior")
                                    }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: Wallpapers.randomFromPool()
                                    text: "ifl"
                                    StyledToolTip {
                                        text: Translation.tr("Random wallpaper (from the Random choices)")
                                    }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: root.useDarkMode = !root.useDarkMode
                                    text: root.useDarkMode ? "dark_mode" : "light_mode"
                                    StyledToolTip {
                                        text: root.useDarkMode
                                            ? Translation.tr("Switch to light mode")
                                            : Translation.tr("Switch to dark mode")
                                    }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: root.updateThumbnails()
                                    text: "reset_image"
                                    StyledToolTip {
                                        text: Translation.tr("Update thumbnails")
                                    }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    toggled: sortMenuPopup.open
                                    onClicked: sortMenuPopup.open = !sortMenuPopup.open
                                    text: "sort"
                                    StyledToolTip {
                                        text: Translation.tr("Sort wallpapers")
                                    }
                                }
                            }
                        }

                        Loader {
                            active: root.source !== "local" && root.source !== "wallhaven" && !root.kpSource
                            visible: active
                            sourceComponent: Toolbar {
                                glass: true
                                ToolbarTextField {
                                    id: onlineSearchField
                                    Component.onCompleted: {
                                        root.activeFilterField = onlineSearchField
                                        OnlineWallpapers.query = text
                                    }
                                    Component.onDestruction: if (root.activeFilterField === onlineSearchField) root.activeFilterField = null
                                    placeholderText: Translation.tr("Search online wallpapers")
                                    clip: true
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    onTextChanged: OnlineWallpapers.query = text
                                    onAccepted: OnlineWallpapers.fetch()
                                    onActiveFocusChanged: root.filterFieldFocused = activeFocus
                                    Connections {
                                        target: GlobalStates
                                        function onWallpaperSelectorOpenChanged() {
                                            if (!GlobalStates.wallpaperSelectorOpen) onlineSearchField.text = ""
                                        }
                                    }
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            event.accepted = true;
                                            return;
                                        }
                                        event.accepted = false;
                                    }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    text: "refresh"
                                    onClicked: OnlineWallpapers.fetch()
                                }
                            }
                        }

                        Loader {
                            active: root.kpSource
                            visible: active
                            sourceComponent: Toolbar {
                                glass: true
                                ToolbarTextField {
                                    id: kpSearchField
                                    Layout.preferredWidth: 300
                                    placeholderText: Kpopping.source === "youtube" ? Translation.tr("Search YouTube or paste a link") : Translation.tr("Idol, group, or a kpopping.com link")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    onTextChanged: Kpopping.search(text)
                                    onActiveFocusChanged: root.filterFieldFocused = activeFocus
                                    Component.onCompleted: {
                                        text = Kpopping.lastQuery;   // not a binding: typing changes lastQuery
                                        root.activeFilterField = kpSearchField;
                                    }
                                    Component.onDestruction: if (root.activeFilterField === kpSearchField) root.activeFilterField = null
                                    Keys.onPressed: event => {
                                        // Enter / arrows go to the grid (Shift+Enter: save, Ctrl+Enter: Up next)
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Down) {
                                            root.forceActiveFocus();
                                            if (event.key === Qt.Key_Down) gridLoader.item?.moveSelection(0);
                                            else gridLoader.item?.activateCurrent(event.modifiers);
                                            event.accepted = true;
                                            return;
                                        }
                                        event.accepted = false;
                                    }
                                    Connections {
                                        target: Kpopping
                                        function onQueryRequested(query) { kpSearchField.text = query; }
                                        function onSourceChanged() { kpSearchField.text = Kpopping.lastQuery; }
                                    }
                                }
                                // the YouTube wallpaper: controls while it plays (also media keys / the bar's media widget)
                                IconToolbarButton {
                                    implicitWidth: height
                                    visible: Kpopping.ytPlaying
                                    text: Kpopping.ytPaused ? "play_arrow" : "pause"
                                    onClicked: Kpopping.ytTogglePause()
                                    StyledToolTip { text: Kpopping.ytTitle }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    visible: Kpopping.ytPlaying
                                    text: "skip_next"
                                    onClicked: Kpopping.ytNext()
                                    StyledToolTip { text: Translation.tr("Next video") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    visible: Kpopping.ytPlaying || Kpopping.ytLoading
                                    text: "stop"
                                    onClicked: Kpopping.ytStop()
                                    StyledToolTip { text: Translation.tr("Stop the YouTube wallpaper (Resume brings it back)") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    visible: Kpopping.source === "youtube"
                                    text: Kpopping.ytMuted ? "volume_off" : "volume_up"
                                    onClicked: Kpopping.ytToggleMute()
                                    StyledToolTip { text: Kpopping.ytMuted ? Translation.tr("Unmute the YouTube wallpaper") : Translation.tr("Mute the YouTube wallpaper") }
                                }
                            }
                        }

                        Loader {
                            active: root.source === "wallhaven"
                            visible: active
                            sourceComponent: Toolbar {
                                glass: true
                                id: wallhavenToolbar

                                property bool _searchFieldReady: false

                                Timer {
                                    id: searchDebounce
                                    interval: 500
                                    onTriggered: WallhavenSearch.search(wallhavenSearchField.text, 1)
                                }

                                ToolbarTextField {
                                    id: wallhavenSearchField
                                    Component.onDestruction: if (root.activeFilterField === wallhavenSearchField) root.activeFilterField = null
                                    text: WallhavenSearch.currentQuery
                                    placeholderText: Translation.tr("Search Wallhaven...")
                                    Layout.preferredWidth: 220
                                    onTextChanged: {
                                        if (wallhavenToolbar._searchFieldReady)
                                            searchDebounce.restart()
                                    }
                                    onAccepted: {
                                        searchDebounce.stop()
                                        WallhavenSearch.search(text, 1)
                                    }
                                    onActiveFocusChanged: root.filterFieldFocused = activeFocus
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            event.accepted = true
                                            return
                                        }
                                        event.accepted = false
                                    }
                                    Component.onCompleted: {
                                        root.activeFilterField = wallhavenSearchField
                                        Qt.callLater(() => wallhavenToolbar._searchFieldReady = true)
                                    }
                                }

                                RowLayout {
                                    visible: WallhavenSearch.currentResults.length > 0
                                    spacing: 4

                                    IconToolbarButton {
                                        implicitWidth: height
                                        enabled: !WallhavenSearch.fetching && WallhavenSearch.currentPage > 1
                                        text: "chevron_left"
                                        onClicked: WallhavenSearch.previousPage()
                                    }

                                    ToolbarTextField {
                                        id: wallhavenPageField
                                        implicitWidth: Math.max(40, wallhavenPageField.contentWidth + 24)
                                        horizontalAlignment: Text.AlignHCenter
                                        text: WallhavenSearch.currentPage.toString()
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        inputMethodHints: Qt.ImhDigitsOnly
                                        validator: IntValidator { bottom: 1; top: WallhavenSearch.lastPage }
                                        onAccepted: {
                                            const p = parseInt(text);
                                            if (p > 0 && p <= WallhavenSearch.lastPage) {
                                                WallhavenSearch.search(WallhavenSearch.currentQuery, p);
                                            } else {
                                                text = WallhavenSearch.currentPage.toString();
                                            }
                                        }
                                        Connections {
                                            target: WallhavenSearch
                                            function onSearchCompleted() {
                                                wallhavenPageField.text = WallhavenSearch.currentPage.toString();
                                            }
                                        }
                                    }

                                    StyledText {
                                        text: "/ " + WallhavenSearch.lastPage
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colSubtext
                                    }

                                    IconToolbarButton {
                                        implicitWidth: height
                                        enabled: !WallhavenSearch.fetching && WallhavenSearch.currentPage < WallhavenSearch.lastPage
                                        text: "chevron_right"
                                        onClicked: WallhavenSearch.nextPage()
                                    }
                                }

                                IconToolbarButton {
                                    implicitWidth: height
                                    text: "tune"
                                    toggled: gridLoader.item?.showSettings
                                    onClicked: { if (gridLoader.item) gridLoader.item.toggleSettings() }
                                    StyledToolTip {
                                        text: Translation.tr("Wallhaven search settings")
                                    }
                                }

                                IconToolbarButton {
                                    implicitWidth: height
                                    text: root.useDarkMode ? "dark_mode" : "light_mode"
                                    onClicked: root.useDarkMode = !root.useDarkMode
                                    StyledToolTip {
                                        text: Translation.tr("Toggle light/dark mode for applied wallpaper")
                                    }
                                }

                                IconToolbarButton {
                                    implicitWidth: height
                                    text: "refresh"
                                    onClicked: WallhavenSearch.search(WallhavenSearch.currentQuery, 1)
                                    StyledToolTip {
                                        text: Translation.tr("Refresh search results")
                                    }
                                }
                            }
                        }

                        ToolbarPairedFab {
                            iconText: "close"
                            glass: true
                            onClicked: {
                                Wallpapers.stopPreview();
                                GlobalStates.wallpaperSelectorOpen = false;
                            }
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (GlobalStates.wallpaperSelectorOpen && monitorIsFocused) {
                if (root.source === "local" || root.kpSource)
                    root.activeFilterField?.forceActiveFocus()
                else
                    root.forceActiveFocus()
            } else if (!GlobalStates.wallpaperSelectorOpen) {
                sortMenuPopup.open = false;
                Wallpapers.stopPreview();
                WallhavenSearch.clearQuery();
            }
        }
    }

    Connections {
        target: Wallpapers
        function onChanged() {
            if (Config.options.wallpaperSelector.closeAfterSelection)
                GlobalStates.wallpaperSelectorOpen = false;
        }
    }
}
