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
    
    // 1. جعل Wallhaven هو الافتراضي
    property string source: "local"
    property string selectedResolution: "1080p"
    property string selectedColorGroup: ""
    property bool wallhavenFavorites: false
    property bool showWallhavenColors: false
    
    // 2. خصائص الفرز الافتراضية
    property string selectedSortMethod: "toplist"
    property string selectedSortOrder: "desc"
    property string selectedTopRange: "1M"
    
    property bool toolbarVisible: showControls || Config.options.wallpaperSelector.showSearchbar
    property bool filterFieldFocused: false
    property Item activeFilterField: null

    property var quickDirs: [
        { icon: "home",       name: "Home   ",       path: Directories.home,                alwaysVisible: Config.options.wallpaperSelector.showHomePath },
        { icon: "wallpaper",  name: "Wallpapers   ", path: Config.options.wallpaperSelector.userPath, alwaysVisible: true },
        { icon: "imagesmode", name: "Homework   ",   path: Directories.pictures + "/homework",   alwaysVisible: Config.options.policies.weeb },
        { icon: "casino",     name: "Random   ",     path: Directories.pictures + "/Random",     alwaysVisible: true },
    ]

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
        Wallpapers.setDirectory(Directories.pictures + "/Wallpapers");
        Qt.callLater(() => Wallpapers.generateThumbnail(thumbnailSizeName));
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
        } else if (event.key === Qt.KeyReturn || event.key === Qt.KeyEnter) {
            if (!root.filterFieldFocused) gridLoader.item?.activateCurrent();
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

    StyledRectangularShadow { target: wallpaperGridBackground }

    Rectangle {
        id: wallpaperGridBackground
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
                visible: !Config.options.wallpaperSelector.showBlurBackground
            }

            StyledImage {
                id: wallpaperBgImage
                anchors.fill: parent
                visible: Config.options.wallpaperSelector.showBlurBackground
                fillMode: Image.PreserveAspectCrop
                source: Config.options.wallpaperSelector.showBlurBackground ? Config.options.background.wallpaperPath : ""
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
                        visible: root.source !== "blapples" && root.source !== "naive" && root.source !== "wallhaven"
                        colBackground: Appearance.colors.colLayer1
                        outerShadow: true

                        Loader {
                            active: root.source === "local"
                            visible: active
                            sourceComponent: RowLayout {
                                spacing: 4
                                Repeater {
                                    model: root.quickDirs
                                    delegate: RippleButton {
                                        id: dirBtn
                                        required property var modelData
                                        implicitHeight: 38
                                        buttonRadius: height / 2
                                        visible: modelData.alwaysVisible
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
                            }
                        }

                        Loader {
                            active: root.source !== "local" && root.source !== "blapples" && root.source !== "naive" && root.source !== "wallhaven"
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
                                            color: parent.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Loader {
                        active: root.source === "naive" || root.source === "blapples" || (root.source === "wallhaven" && root.showWallhavenColors && !root.wallhavenFavorites)
                        visible: active
                        anchors.centerIn: parent
                        sourceComponent: CustomColorSelectionArray {
                            currentValue: root.selectedColorGroup
                            options: root.source === "wallhaven"
                                ? [{ value: "", displayName: Translation.tr("All colors"), color: "transparent", rainbow: true }].concat(root.wallhavenColorGroups.map(g => ({ value: g.q, displayName: g.name, color: "#" + g.hex })))
                                : [
                                    { value: "",       displayName: Translation.tr("All colors"), color: "transparent", rainbow: true },
                                    { value: "red",    displayName: Translation.tr("Red"),        color: "#E0483E" },
                                    { value: "orange", displayName: Translation.tr("Orange"),     color: "#E08A3E" },
                                    { value: "yellow", displayName: Translation.tr("Yellow"),     color: "#E0C93E" },
                                    { value: "green",  displayName: Translation.tr("Green"),      color: "#6CBF5C" },
                                    { value: "blue",   displayName: Translation.tr("Blue"),       color: "#4C7FE0" },
                                    { value: "purple", displayName: Translation.tr("Purple"),     color: "#8A5CE0" },
                                ]
                            onSelected: newValue => { root.selectedColorGroup = newValue }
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
                            implicitWidth: 120
                            model: [
                                { value: "local",     displayName: Translation.tr("Local") },
                                { value: "wallhaven", displayName: Translation.tr("Wallhaven") },
                                { value: "blapples",  displayName: Translation.tr("Blapples") },
                                { value: "naive",     displayName: Translation.tr("NA-ive") },
                                { value: "unsplash",  displayName: Translation.tr("Unsplash") },
                                { value: "pexels",    displayName: Translation.tr("Pexels") },
                            ]
                            textRole: "displayName"
                            currentIndex: 1 // Wallhaven default
                            onCurrentIndexChanged: {
                                root.source = model[currentIndex].value
                                root.forceActiveFocus()
                            }
                        }

                        // 3. قوائم الفرز المتكاملة لـ Wallhaven
                        StyledComboBox {
                            id: onlineSortCombo
                            visible: root.source === "wallhaven" && !root.wallhavenFavorites
                            implicitWidth: 110
                            model: [
                                { value: "random",     displayName: Translation.tr("Random") },
                                { value: "relevance",  displayName: Translation.tr("Relevance") },
                                { value: "date_added", displayName: Translation.tr("Date Added") },
                                { value: "views",      displayName: Translation.tr("Views") },
                                { value: "favorites",  displayName: Translation.tr("Favorites") },
                                { value: "toplist",    displayName: Translation.tr("Toplist") }
                            ]
                            textRole: "displayName"
                            currentIndex: 5 // Toplist default
                            onCurrentIndexChanged: root.selectedSortMethod = model[currentIndex].value
                        }

                        StyledComboBox {
                            id: orderCombo
                            visible: root.source === "wallhaven" && !root.wallhavenFavorites && root.selectedSortMethod !== "random" && root.selectedSortMethod !== "toplist"
                            implicitWidth: 100
                            model: [
                                { value: "desc", displayName: Translation.tr("Newest/Top") },
                                { value: "asc",  displayName: Translation.tr("Oldest/Low") }
                            ]
                            textRole: "displayName"
                            currentIndex: 0
                            onCurrentIndexChanged: root.selectedSortOrder = model[currentIndex].value
                        }

                        StyledComboBox {
                            id: topRangeCombo
                            visible: root.source === "wallhaven" && !root.wallhavenFavorites && root.selectedSortMethod === "toplist"
                            implicitWidth: 100
                            model: [
                                { value: "1d", displayName: "1 Day" },
                                { value: "3d", displayName: "3 Days" },
                                { value: "1w", displayName: "1 Week" },
                                { value: "1M", displayName: "1 Month" },
                                { value: "3M", displayName: "3 Months" },
                                { value: "6M", displayName: "6 Months" },
                                { value: "1y", displayName: "1 Year" }
                            ]
                            textRole: "displayName"
                            currentIndex: 3 // 1 Month default
                            onCurrentIndexChanged: root.selectedTopRange = model[currentIndex].value
                        }

                        RippleButton {
                            visible: root.source === "wallhaven"
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: height / 2
                            toggled: root.wallhavenFavorites
                            colBackground: Appearance.colors.colSecondaryContainer
                            onClicked: root.wallhavenFavorites = !root.wallhavenFavorites
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "favorite"
                                fill: root.wallhavenFavorites ? 1 : 0
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.wallhavenFavorites ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                            StyledToolTip { text: Translation.tr("My Wallhaven favorites") }
                        }

                        RippleButton {
                            visible: root.source === "wallhaven" && !root.wallhavenFavorites
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: height / 2
                            toggled: root.showWallhavenColors
                            colBackground: Appearance.colors.colSecondaryContainer
                            onClicked: {
                                if (root.showWallhavenColors && root.selectedColorGroup !== "")
                                    root.selectedColorGroup = ""
                                root.showWallhavenColors = !root.showWallhavenColors
                            }
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "palette"
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.showWallhavenColors ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                            StyledToolTip { text: Translation.tr("Color filter") }
                        }

                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: height / 2
                            toggled: root.toolbarVisible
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
                                text: "search"
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.toolbarVisible ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                            StyledToolTip { text: Translation.tr("Toggle search toolbar (Ctrl+F)") }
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
                        // 4. دمج الـ Grid بالكامل لتفادي المشاكل
                        sourceComponent: root.source === "local" ? localGridComponent : onlineGridComponent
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
                        id: onlineGridComponent
                        OnlineWallpaperGrid {
                            // التوجيه الديناميكي المباشر للمزود بناءً على إعداداتك
                            provider: root.source === "wallhaven" ? (root.wallhavenFavorites ? "wallhaven_collection" : "wallhaven") : root.source
                            resolution: root.selectedResolution
                            colorGroup: root.selectedColorGroup
                            sortMethod: root.selectedSortMethod
                            sortOrder: root.selectedSortOrder
                            topRange: root.selectedTopRange
                            onWallpaperSelected: path => root.selectWallpaperPath(path)
                            onUpdateThumbnailsRequested: root.updateThumbnails()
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
                        // (باقي كود قائمة الفرز للملفات المحلية كما هو)
                        transformOrigin: Item.Bottom
                        z: 10
                        anchors.bottom: extraOptions.top
                        anchors.horizontalCenter: extraOptions.horizontalCenter
                        anchors.bottomMargin: 8
                        implicitWidth: sortMenuContent.implicitWidth + 24
                        implicitHeight: sortMenuContent.implicitHeight + 20

                        StyledRectangularShadow { target: sortMenuBackground }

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
                                        { id: "name",     name: Translation.tr("Name (A to Z)"), icon: "sortbyalpha" },
                                        { id: "namerev",  name: Translation.tr("Name (Z to A)"), icon: "sortby_alpha" },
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
                            Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                        Loader {
                            active: root.source === "local"
                            visible: active
                            sourceComponent: Toolbar {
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
                                    text: "openinnew"
                                    StyledToolTip { text: Translation.tr("Use the system file picker instead\nRight-click to make this the default behavior") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: Wallpapers.randomFromCurrentFolder()
                                    text: "ifl"
                                    StyledToolTip { text: Translation.tr("Random wallpaper from current folder") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: root.useDarkMode = !root.useDarkMode
                                    text: root.useDarkMode ? "darkmode" : "lightmode"
                                    StyledToolTip { text: root.useDarkMode ? Translation.tr("Switch to light mode") : Translation.tr("Switch to dark mode") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    onClicked: root.updateThumbnails()
                                    text: "reset_image"
                                    StyledToolTip { text: Translation.tr("Update thumbnails") }
                                }
                                IconToolbarButton {
                                    implicitWidth: height
                                    toggled: sortMenuPopup.open
                                    onClicked: sortMenuPopup.open = !sortMenuPopup.open
                                    text: "sort"
                                    StyledToolTip { text: Translation.tr("Sort wallpapers") }
                                }
                                ToolbarTextField {
                                    id: filterField
                                    Component.onCompleted: {
                                        root.activeFilterField = filterField
                                        Wallpapers.searchQuery = text
                                    }
                                    Component.onDestruction: if (root.activeFilterField === filterField) root.activeFilterField = null
                                    placeholderText: focus ? Translation.tr("Search wallpapers") : Translation.tr("Search wallpapers")
                                    clip: true
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    onTextChanged: Wallpapers.searchQuery = text
                                    onActiveFocusChanged: root.filterFieldFocused = activeFocus
                                    Keys.onPressed: event => {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
                                            root.handleFilePasting(event);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.KeyReturn || event.key === Qt.KeyEnter) {
                                            event.accepted = true;
                                            return;
                                        }
                                        if (text.length !== 0) {
                                            if (event.key === Qt.Key_Down) { event.accepted = true; return; }
                                            if (event.key === Qt.Key_Up)   { event.accepted = true; return; }
                                        }
                                        event.accepted = false;
                                    }
                                }
                            }
                        }

                        // توحيد شريط البحث لكل المصادر الأونلاين بما فيها Wallhaven
                        Loader {
                            active: root.source !== "local" && (!root.wallhavenFavorites || root.source !== "wallhaven")
                            visible: active
                            sourceComponent: Toolbar {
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
                                        if (event.key === Qt.KeyReturn || event.key === Qt.KeyEnter) {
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

                        ToolbarPairedFab {
                            iconText: "close"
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
                if (root.source === "local")
                    root.activeFilterField?.forceActiveFocus()
                else
                    root.forceActiveFocus()
            } else if (!GlobalStates.wallpaperSelectorOpen) {
                sortMenuPopup.open = false;
                Wallpapers.stopPreview();
                OnlineWallpapers.query = "";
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
