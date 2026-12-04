import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell.Hyprland


ContentPage {
    id: page
    forceWidth: true

    function displayPathFor(path) {
        return /\.(mp4|webm|mkv|avi|mov|gif)$/i.test(path)
            ? Config.options.background.thumbnailPath
            : path
    }

    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20
            
        ContentSection {
            icon: "panorama"
            title: Translation.tr("Wallpaper")
            shape: MaterialShape.Shape.Clover4Leaf

            Rectangle {
                Layout.fillWidth: true
                visible: WM.compositor !== "niri"
                implicitHeight: wrapperCol.implicitHeight + 16
                topLeftRadius: Appearance.rounding.verylarge
                topRightRadius: Appearance.rounding.verylarge
                bottomLeftRadius: Appearance.rounding.normal
                bottomRightRadius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                ColumnLayout {
                    id: wrapperCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Carousel {
                        Layout.fillWidth: true
                        implicitHeight: 280
                        largeItemWidthRatio: 0.5
                        mediumItemWidthRatio: 0.485
                        itemSpacing: 8
                        model: [
                            page.displayPathFor(Config.options.background.wallpaperPath),
                            page.displayPathFor(
                                Config.options.background.lockWall !== ""
                                    ? Config.options.background.lockWall
                                    : Config.options.background.wallpaperPath
                            )
                        ]
                        wheelEnabled: false
                        dragEnabled: false
                        clickAction: (index, modelData) => {
                            GlobalStates.wallpaperSelectorTarget = index === 1 ? "lockWall" : "wallpaper"
                            GlobalStates.wallpaperSelectorOpen = true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Appearance.rounding.normal
                            color: "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 8
                                MaterialSymbol {
                                    text: "desktop_windows"
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    text: Translation.tr("Desktop")
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Appearance.rounding.normal
                            color: "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 8
                                MaterialSymbol {
                                    text: "lock"
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    text: Translation.tr("Lockscreen")
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                visible: WM.compositor === "niri"
                implicitHeight: niriWrapperCol.implicitHeight + 16
                topLeftRadius: Appearance.rounding.verylarge
                topRightRadius: Appearance.rounding.verylarge
                bottomLeftRadius: Appearance.rounding.normal
                bottomRightRadius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                ColumnLayout {
                    id: niriWrapperCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Carousel {
                        Layout.fillWidth: true
                        implicitHeight: 280
                        largeItemWidthRatio: 1
                        mediumItemWidthRatio: 0
                        itemSpacing: 8
                        model: [page.displayPathFor(Config.options.background.wallpaperPath)]
                        wheelEnabled: false
                        dragEnabled: false
                        clickAction: (index, modelData) => {
                            GlobalStates.wallpaperSelectorTarget = "wallpaper"
                            GlobalStates.wallpaperSelectorOpen = true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Appearance.rounding.normal
                        color: "transparent"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            MaterialSymbol {
                                text: "image"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                text: Config.options.background.wallpaperPath.split("/").pop()
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer1
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }
            }

            GroupedList {
                Layout.topMargin: -2

                ConfigSwitch {
                    id: syncWallpaperSwitch
                    buttonIcon: "sync"
                    text: Translation.tr("Use same wallpaper for desktop and lock screen")
                    checked: Config.options.background.lockWall === ""
                    onCheckedChanged: {
                        if (checked) {
                            Config.options.background.lockWall = "";
                        }
                    }
                }

                ConfigSwitch {
                    buttonIcon: "preview"
                    text: Translation.tr("Preview wallpaper")
                    checked: Config.options.background.enableWallpaperPreview
                    onCheckedChanged: {
                        Config.options.background.enableWallpaperPreview = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "fullscreen"
                    text: Translation.tr("Hide wallpaper behind fullscreen windows")
                    checked: Config.options.background.hideWhenFullscreen
                    onCheckedChanged: {
                        Config.options.background.hideWhenFullscreen = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "blur_on"
                    text: Translation.tr("Blur desktop wallpaper")
                    checked: Config.options.background.showBlur
                    onCheckedChanged: {
                        Config.options.background.showBlur = checked;
                    }
                }

                ConfigSlider {
                    Layout.fillWidth: true
                    text: Translation.tr("Wallpaper blur size")
                    value: Config.options.background.blurRadius ?? 32
                    usePercentTooltip: false
                    buttonIcon: "aspect_ratio"
                    from: 1
                    to: 64
                    stopIndicatorValues: [32]
                    onValueChanged: Config.options.background.blurRadius = value
                }

                ConfigSelectionArray {
                    text: Translation.tr("Split blur amount")
                    icon: "split_scene"
                    currentValue: Config.options.background.splitRatio
                    options: [
                        { "displayName": "25%",  "icon": "thumbnail_bar",              "value": "25" },
                        { "displayName": "50%",  "icon": "side_navigation",              "value": "50" },
                        { "displayName": "100%", "icon": "fullscreen",    "value": "100" },
                    ]
                    onSelected: newValue => {
                        Config.options.background.splitRatio = newValue
                    }
                }

                ConfigSelectionArray {
                    text: Translation.tr("Split blur side")
                    icon: "align_horizontal_left"
                    currentValue: Config.options.background.splitSide
                    options: [
                        { "displayName": Translation.tr("Left"),  "icon": "align_horizontal_left",  "value": "left" },
                        { "displayName": Translation.tr("Right"), "icon": "align_horizontal_right", "value": "right" },
                    ]
                    onSelected: newValue => {
                        Config.options.background.splitSide = newValue
                    }
                }

                ConfigSpinBox {
                    icon: "timer"
                    text: Translation.tr("Wallpaper change interval (min)")
                    value: Config.options.wallpaperSelector.changeInterval / 60000
                    from: 0
                    to: 1440
                    stepSize: 5
                    onValueChanged: {
                        Config.options.wallpaperSelector.changeInterval = value * 60000;
                    }
                }

                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "texture"
                    text: Translation.tr("Wallpaper transitions")
                    fieldWidth: 50
                    model: [
                        { displayName: Translation.tr("None"), icon: "block", value: "" },
                        { displayName: Translation.tr("Circle"), icon: "circle", value: "circleSelect" },
                        { displayName: Translation.tr("Circle Pit"), icon: "blur_circular", value: "circlePit" },
                        { displayName: Translation.tr("Magic"), icon: "auto_awesome", value: "magic" },
                        { displayName: Translation.tr("Doom"), icon: "whatshot", value: "Doom" },
                        { displayName: Translation.tr("Peel"), icon: "layers", value: "Peel" },
                        { displayName: Translation.tr("Fade"), icon: "gradient", value: "transition" },
                        { displayName: Translation.tr("Pixelate"), icon: "grain", value: "pixelate" },
                        { displayName: Translation.tr("Stripes"), icon: "texture_minus", value: "stripes" },
                        { displayName: Translation.tr("CRT"), icon: "tv", value: "crt" },
                        { displayName: Translation.tr("Dissolve"), icon: "blur_on", value: "dissolve" },
                        { displayName: Translation.tr("Glitch"), icon: "bug_report", value: "glitch" },
                        { displayName: Translation.tr("Ripple"), icon: "water", value: "ripple" },
                        { displayName: Translation.tr("Shatter"), icon: "broken_image", value: "shatter" },
                        { displayName: Translation.tr("Random"), icon: "shuffle", value: "random" },
                    ]
                    currentValue: Config.options.background.wallpaperAnimation
                    onSelected: newValue => {
                        Config.options.background.wallpaperAnimation = newValue;
                    }
                }

                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "aspect_ratio"
                    text: Translation.tr("Wallpaper fit (all wallpapers)")
                    description: Translation.tr("Auto fills the screen unless that cuts off over 20% of the image, else shows it whole over a blur. Super+Alt+F changes it for one wallpaper.")
                    textRole: "display"
                    model: [
                        { display: Translation.tr("Auto"), value: "auto" },
                        { display: Translation.tr("Fill (crop to the screen)"), value: "fill" },
                        { display: Translation.tr("Fit (whole image)"), value: "fit" },
                        { display: Translation.tr("Center (original size)"), value: "center" },
                        { display: Translation.tr("Stretch"), value: "stretch" }
                    ]
                    currentValue: Config.options.background.fitMode
                    onSelected: newValue => { Config.options.background.fitMode = newValue }
                }
            }

            Connections {
                target: Config.options.background
                function onLockWallChanged() {
                    syncWallpaperSwitch.checked = Qt.binding(() => Config.options.background.lockWall === "")
                }
            }
        
            ContentSubsection {
                title: Translation.tr("Live wallpaper")
                Layout.fillWidth: true

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "battery_saver"
                        text: Translation.tr("Pause on battery")
                        checked: Config.options.background.liveWallpaper.pauseOnBattery
                        onClicked: {
                            Config.options.background.liveWallpaper.pauseOnBattery = !Config.options.background.liveWallpaper.pauseOnBattery;
                        }
                    }
                    ConfigSpinBox {
                        Layout.fillWidth: true
                        icon: "battery_android_alert"
                        text: Translation.tr("Pause below charge (%, 0 to ignore)")
                        value: Config.options.background.liveWallpaper.pauseBelowPercent
                        from: 0
                        to: 100
                        stepSize: 5
                        onValueChanged: {
                            Config.options.background.liveWallpaper.pauseBelowPercent = value;
                        }
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Centered wallpaper")
                Layout.fillWidth: true

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "check"
                        text: Translation.tr("Enable centered wallpaper")
                        checked: Config.options.background.centeredWallpaper
                        onClicked: {
                            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper;
                        }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "lock"
                        text: Translation.tr("Centered wallpaper only when locked")
                        checked: Config.options.background.centeredWallpaperOnlyWhenLocked
                        onCheckedChanged: {
                            Config.options.background.centeredWallpaperOnlyWhenLocked = checked;
                        }
                        enabled: Config.options.background.centeredWallpaper && WM.compositor !== "niri"
                    }
                }

                GroupedList {
                    Layout.topMargin: 0
                    visible: Config.options.background.centeredWallpaper
                    ConfigSelectionShapeArray {
                        currentValue: Config.options.background.centeredWallpaperShape
                        shapeColor: Appearance.colors.colPrimary
                        backgroundColor: Appearance.colors.colPrimaryContainer
                        options: [
                            "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
                            "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
                            "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
                            "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
                            "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
                        ]
                        onSelected: newValue => {
                            Config.options.background.centeredWallpaperShape = newValue
                        }
                    }
                    ColorSelectionArray {
                        visible: Config.options.background.centeredWallpaper
                        icon: "palette"
                        text: Translation.tr("Centered wallpaper background")
                        currentValue: Config.options.background.centeredWallpaperColor
                        onSelected: newValue => {
                            Config.options.background.centeredWallpaperColor = newValue
                        }
                    }
                    ConfigSlider {
                        visible: Config.options.background.centeredWallpaper
                        text: Translation.tr("Centered wallpaper size")
                        value: Config.options.background.centeredWallpaperSize
                        usePercentTooltip: false
                        buttonIcon: "aspect_ratio"
                        from: 400
                        to: 800
                        stopIndicatorValues: [400]
                        onValueChanged: {
                            Config.options.background.centeredWallpaperSize = value;
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "grid_view"
            shape: MaterialShape.Shape.Square
            title: Translation.tr("Multiple wallpapers")

            GroupedList {
                ConfigSwitch {
                    buttonIcon: "dashboard"
                    text: Translation.tr("Enable multiple wallpapers")
                    checked: Config.options.background.collage.enable
                    onCheckedChanged: {
                        if (checked && !Config.options.background.collage.enable) Collage.reset()
                        Config.options.background.collage.enable = checked
                    }
                }
                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "dashboard_customize"
                    text: Translation.tr("Tile layout")
                    fieldWidth: 220
                    fixedWidth: true
                    model: Collage.presetOptions
                    currentValue: Collage.currentPreset
                    onSelected: newValue => Collage.applyPresetByName(newValue)
                }
                ConfigSpinBox {
                    icon: "space_bar"
                    text: Translation.tr("Tile spacing")
                    value: Config.options.background.collage.gap
                    from: 0
                    to: 80
                    stepSize: 2
                    onValueChanged: Config.options.background.collage.gap = value
                }
                ConfigSpinBox {
                    icon: "crop_free"
                    text: Translation.tr("Tile outer margin")
                    value: Config.options.background.collage.margin
                    from: 0
                    to: 120
                    stepSize: 2
                    onValueChanged: Config.options.background.collage.margin = value
                }
                ConfigSpinBox {
                    icon: "rounded_corner"
                    text: Translation.tr("Tile corner radius")
                    value: Config.options.background.collage.radius
                    from: 0
                    to: 80
                    stepSize: 2
                    onValueChanged: Config.options.background.collage.radius = value
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: Appearance.colors.colSubtext
                        text: Translation.tr("Arrange the tiles from the desktop while widgets are unlocked: split, remove, change the image and drag the borders. The starred tile sets the colors and the blurred backdrop.")
                    }
                    RippleButton {
                        implicitWidth: resetLabel.implicitWidth + 24
                        implicitHeight: 36
                        buttonRadius: Appearance.rounding.full
                        onClicked: Collage.reset()
                        contentItem: StyledText {
                            id: resetLabel
                            anchors.centerIn: parent
                            text: Translation.tr("Reset layout")
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Puffy
            icon: "panorama"
            title: Translation.tr("Wallpaper selector")

            GroupedList {
                ConfigSwitch {
                    buttonIcon: "ad"
                    text: Translation.tr('Use system file picker')
                    checked: Config.options.wallpaperSelector.useSystemFileDialog
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.useSystemFileDialog = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "home"
                    text: Translation.tr('Show home directory in quick access')
                    checked: Config.options.wallpaperSelector.showHomePath
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.showHomePath = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "done"
                    text: Translation.tr('Close after selection')
                    checked: Config.options.wallpaperSelector.closeAfterSelection
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.closeAfterSelection = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "blur_on"
                    text: Translation.tr('Show blur background')
                    checked: Config.options.wallpaperSelector.showBlurBackground
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.showBlurBackground = checked;
                    }
                }

                ConfigSpinBox {
                    icon: "grid_on"
                    text: Translation.tr("Columns in grid view")
                    value: Config.options.wallpaperSelector.columns
                    from: 3
                    to: 10
                    stepSize: 1
                    onValueChanged: {
                        Config.options.wallpaperSelector.columns = value;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "search"
                    text: Translation.tr('Always show search bar')
                    checked: Config.options.wallpaperSelector.showSearchbar
                    onCheckedChanged: {
                        Config.options.wallpaperSelector.showSearchbar = checked;
                    }
                }
                ConfigTextArea {
                    id: userPathField
                    Layout.fillWidth: true
                    buttonIcon: "folder"
                    text: Translation.tr("Custom Wallpaper Folder")
                    placeholderText: Translation.tr("e.g., /home/user/Pictures")
                    fieldWidth: 300
                    value: Config.options.wallpaperSelector.userPath ?? ""

                    onValueChanged: {
                        userPathDebounceTimer.restart()
                    }

                    Timer {
                        id: userPathDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.wallpaperSelector.userPath = userPathField.value
                        }
                    }
                }
                ConfigTextArea {
                    id: liveWallpapersPathField
                    Layout.fillWidth: true
                    buttonIcon: "video_template"
                    text: Translation.tr("Live Wallpaper Folder")
                    placeholderText: Translation.tr("e.g., /home/user/Videos/Wallpapers")
                    fieldWidth: 300
                    value: Config.options.wallpaperSelector.liveWallpapersPath ?? ""

                    onValueChanged: {
                        liveWallpapersPathDebounceTimer.restart()
                    }

                    Timer {
                        id: liveWallpapersPathDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.wallpaperSelector.liveWallpapersPath = liveWallpapersPathField.value
                        }
                    }
                } 
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Puffy
            icon: "smart_display"
            title: Translation.tr("Kpopping & YouTube wallpapers")

            GroupedList {
                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "high_quality"
                    text: Translation.tr("YouTube wallpaper quality")
                    description: Translation.tr("Auto fetches at most your screen's resolution; VP9 / H.264 are preferred over AV1 for hardware decoding.")
                    textRole: "display"
                    model: [
                        { display: Translation.tr("Auto (match the screen)"), value: "auto" },
                        { display: Translation.tr("Best available"), value: "best" },
                        { display: "2160p (4K)", value: "2160" },
                        { display: "1440p", value: "1440" },
                        { display: "1080p", value: "1080" },
                        { display: "720p", value: "720" }
                    ]
                    currentValue: Config.options.wallpaperSelector.kpoppingYtQuality
                    onSelected: newValue => { Config.options.wallpaperSelector.kpoppingYtQuality = newValue }
                }
                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "storage"
                    text: Translation.tr("YouTube cache size")
                    description: Translation.tr("Downloaded videos in ~/.cache/quickshell/kpopping/yt, least recently played deleted first.")
                    textRole: "display"
                    model: [1, 2, 5, 10].map(gb => ({ display: gb + " GB", value: gb }))
                    currentValue: Config.options.wallpaperSelector.kpoppingYtCacheGb
                    onSelected: newValue => { Config.options.wallpaperSelector.kpoppingYtCacheGb = newValue }
                }
                ConfigSwitch {
                    buttonIcon: "volume_up"
                    text: Translation.tr("YouTube wallpaper sound")
                    checked: !Kpopping.ytMuted
                    onCheckedChanged: if (checked === Kpopping.ytMuted) Kpopping.ytToggleMute()
                }
            }
        }

        ContentSection {
            id: settingsClock
            icon: "clock_loader_40"
            shape: MaterialShape.Shape.Bun
            title: Translation.tr("Clock")

            function stylePresent(styleName) {
                if (!Config.options.background.widgets.clock.showOnlyWhenLocked && Config.options.background.widgets.clock.style === styleName) {
                    return true;
                }
                if (Config.options.background.widgets.clock.styleLocked === styleName) {
                    return true;
                }
                return false;
            }

            readonly property bool digitalPresent: stylePresent("digital")
            readonly property bool cookiePresent: stylePresent("cookie")

            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: false
                    buttonIcon: "check"
                    text: Translation.tr("Enable desktop clock")
                    checked: Config.options.background.widgets.clock.enable
                    onCheckedChanged: {
                        Config.options.background.widgets.clock.enable = checked;
                    }
                }

                ConfigSwitch {
                    buttonIcon: "lock_clock"
                    text: Translation.tr("Clock only when locked")
                    enabled: WM.compositor !== "niri"
                    checked: Config.options.background.widgets.clock.showOnlyWhenLocked
                    onCheckedChanged: {
                        Config.options.background.widgets.clock.showOnlyWhenLocked = checked;
                    }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Placement strategy")
                    icon: "move"
                    Layout.fillWidth: false
                    currentValue: Config.options.background.widgets.clock.placementStrategy
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.placementStrategy = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Draggable"),
                            icon: "drag_pan",
                            value: "free"
                        },
                        {
                            displayName: Translation.tr("Least busy"),
                            icon: "category",
                            value: "leastBusy"
                        },
                        {
                            displayName: Translation.tr("Most busy"),
                            icon: "shapes",
                            value: "mostBusy"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Clock style")
                    icon: "nest_clock_farsight_analog"
                    currentValue: Config.options.background.widgets.clock.style
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.style = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Digital"),
                            icon: "timer_10",
                            value: "digital"
                        },
                        {
                            displayName: Translation.tr("Cookie"),
                            icon: "cookie",
                            value: "cookie"
                        },
                        {
                            displayName: Translation.tr("Daily"),
                            icon: "today",
                            value: "daily"
                        },
                        {
                            displayName: Translation.tr("Pixel"),
                            icon: "grid_view",
                            value: "pixel"
                        }
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Clock style (locked)")
                    icon: "shield_watch"
                    currentValue: Config.options.background.widgets.clock.styleLocked
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.styleLocked = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Digital"),
                            icon: "timer_10",
                            value: "digital"
                        },
                        {
                            displayName: Translation.tr("Cookie"),
                            icon: "cookie",
                            value: "cookie"
                        },
                        {
                            displayName: Translation.tr("Daily"),
                            icon: "today",
                            value: "daily"
                        },
                        {
                            displayName: Translation.tr("Pixel"),
                            icon: "grid_view",
                            value: "pixel"
                        }
                    ]
                }
            }

            ContentSubsection {
                visible: settingsClock.digitalPresent
                title: Translation.tr("Digital clock settings")

                GroupedList {
                    ConfigRow {
                        uniform: true
                        ConfigSwitch {
                            buttonIcon: "vertical_distribute"
                            text: Translation.tr("Vertical clock")
                            checked: Config.options.background.widgets.clock.digital.vertical
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.vertical = checked }
                        }
                        ConfigSwitch {
                            buttonIcon: "animation"
                            text: Translation.tr("Animate time change")
                            checked: Config.options.background.widgets.clock.digital.animateChange
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.animateChange = checked }
                        }
                    }
                    ConfigRow {
                        uniform: true
                        ConfigSwitch {
                            buttonIcon: "date_range"
                            text: Translation.tr("Show date")
                            checked: Config.options.background.widgets.clock.digital.showDate
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.showDate = checked }
                        }
                        ConfigSwitch {
                            buttonIcon: "activity_zone"
                            text: Translation.tr("Use adaptive alignment")
                            checked: Config.options.background.widgets.clock.digital.adaptiveAlignment
                            onCheckedChanged: { Config.options.background.widgets.clock.digital.adaptiveAlignment = checked }
                        }
                    }
                }

                GroupedList {
                    ConfigSwitch {
                        id: autoColorSwitch
                        buttonIcon: "auto_awesome"
                        text: Translation.tr("Automatic clock colors")
                        checked: Config.options.background.widgets.clock.color === ""
                        onCheckedChanged: {
                            if (checked) {
                                Config.options.background.widgets.clock.color = ""
                            }
                        }
                    }

                    ColorSelectionArray {
                        icon: "palette"
                        text: Translation.tr("Clock color")
                        currentValue: Config.options.background.widgets.clock.color
                        onSelected: newValue => {
                            Config.options.background.widgets.clock.color = newValue
                            autoColorSwitch.checked = false
                        }
                    }
                }

                GroupedList {
                    ConfigComboBox {
                        Layout.fillWidth: true
                        buttonIcon: "font_download"
                        text: Translation.tr("Font family")
                        fieldWidth: 260
                        fixedWidth: true
                        searchable: true
                        model: SystemAppearance.fontOptions(Config.options.background.widgets.clock.digital.font.family)
                        currentValue: Config.options.background.widgets.clock.digital.font.family
                        onSelected: newValue => { Config.options.background.widgets.clock.digital.font.family = newValue }
                    }
                    ConfigSlider {
                        text: Translation.tr("Font weight")
                        value: Config.options.background.widgets.clock.digital.font.weight
                        usePercentTooltip: false
                        buttonIcon: "format_bold"
                        from: 1
                        to: 1000
                        stopIndicatorValues: [350]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.weight = value;
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Font size")
                        value: Config.options.background.widgets.clock.digital.font.size
                        usePercentTooltip: false
                        buttonIcon: "format_size"
                        from: 50
                        to: 700
                        stopIndicatorValues: [90]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.size = value;
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Font width")
                        value: Config.options.background.widgets.clock.digital.font.width
                        usePercentTooltip: false
                        buttonIcon: "fit_width"
                        from: 25
                        to: 125
                        stopIndicatorValues: [100]
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.width = value;
                        }
                    }
                    ConfigSlider {
                        text: Translation.tr("Font roundness")
                        value: Config.options.background.widgets.clock.digital.font.roundness
                        usePercentTooltip: false
                        buttonIcon: "line_curve"
                        from: 0
                        to: 100
                        onValueChanged: {
                            Config.options.background.widgets.clock.digital.font.roundness = value;
                        }
                    }
                }
            }

            ContentSubsection {
                visible: settingsClock.cookiePresent
                title: Translation.tr("Cookie clock settings")
                GroupedList {   
                    ConfigSwitch {  
                        buttonIcon: "wand_stars"
                        text: Translation.tr("Auto styling with Gemini")
                        checked: Config.options.background.widgets.clock.cookie.aiStyling
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.aiStyling = checked;
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "airwave"
                        text: Translation.tr("Use old sine wave cookie implementation")
                        checked: Config.options.background.widgets.clock.cookie.useSineCookie
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.useSineCookie = checked;
                        }
                    }

                    ConfigSpinBox {
                        icon: "add_triangle"
                        text: Translation.tr("Cookie clock sides")
                        value: Config.options.background.widgets.clock.cookie.sides
                        from: 0
                        to: 40
                        stepSize: 1
                        onValueChanged: {
                            Config.options.background.widgets.clock.cookie.sides = value;
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "autoplay"
                        text: Translation.tr("Constantly rotate")
                        checked: Config.options.background.widgets.clock.cookie.constantlyRotate
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.cookie.constantlyRotate = checked;
                        }
                    }

                    ConfigRow {

                        ConfigSwitch {
                            enabled: Config.options.background.widgets.clock.cookie.dialNumberStyle === "dots" || Config.options.background.widgets.clock.cookie.dialNumberStyle === "full"
                            buttonIcon: "brightness_7"
                            text: Translation.tr("Hour marks")
                            checked: Config.options.background.widgets.clock.cookie.hourMarks
                            onEnabledChanged: {
                                checked = Config.options.background.widgets.clock.cookie.hourMarks;
                            }
                            onCheckedChanged: {
                                Config.options.background.widgets.clock.cookie.hourMarks = checked;
                            }
                        }

                        ConfigSwitch {
                            enabled: Config.options.background.widgets.clock.cookie.dialNumberStyle !== "numbers"
                            buttonIcon: "timer_10"
                            text: Translation.tr("Digits in the middle")
                            checked: Config.options.background.widgets.clock.cookie.timeIndicators
                            onEnabledChanged: {
                                checked = Config.options.background.widgets.clock.cookie.timeIndicators;
                            }
                            onCheckedChanged: {
                                Config.options.background.widgets.clock.cookie.timeIndicators = checked;
                            }
                        }
                    }
                }
            }

            GroupedList {
                Layout.topMargin: 10
                visible: settingsClock.cookiePresent
                ConfigSelectionArray {
                    text: "Dial Style"
                    icon: "graph_6"
                    currentValue: Config.options.background.widgets.clock.cookie.dialNumberStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.dialNumberStyle = newValue;
                        if (newValue !== "dots" && newValue !== "full") {
                            Config.options.background.widgets.clock.cookie.hourMarks = false;
                        }
                        if (newValue === "numbers") {
                            Config.options.background.widgets.clock.cookie.timeIndicators = false;
                        }
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "none"
                        },
                        {
                            displayName: Translation.tr("Dots"),
                            icon: "graph_6",
                            value: "dots"
                        },
                        {
                            displayName: Translation.tr("Full"),
                            icon: "history_toggle_off",
                            value: "full"
                        },
                        {
                            displayName: Translation.tr("Numbers"),
                            icon: "counter_1",
                            value: "numbers"
                        }
                    ]
                }
                ConfigSelectionArray {
                    icon: "highlighter_size_2"
                    text: Translation.tr("Hour hand")
                    currentValue: Config.options.background.widgets.clock.cookie.hourHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.hourHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Hollow"),
                            icon: "circle",
                            value: "hollow"
                        },
                        {
                            displayName: Translation.tr("Fill"),
                            icon: "eraser_size_5",
                            value: "fill"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Minute hand")
                    icon: "eraser_size_1" 
                    currentValue: Config.options.background.widgets.clock.cookie.minuteHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.minuteHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Thin"),
                            icon: "line_end",
                            value: "thin"
                        },
                        {
                            displayName: Translation.tr("Medium"),
                            icon: "eraser_size_2",
                            value: "medium"
                        },
                        {
                            displayName: Translation.tr("Bold"),
                            icon: "eraser_size_4",
                            value: "bold"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Second hand")
                    icon: "pen_size_1"
                    currentValue: Config.options.background.widgets.clock.cookie.secondHandStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.secondHandStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "radio",
                            value: "classic"
                        },
                        {
                            displayName: Translation.tr("Line"),
                            icon: "line_end",
                            value: "line"
                        },
                        {
                            displayName: Translation.tr("Dot"),
                            icon: "adjust",
                            value: "dot"
                        },
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Date style")
                    icon: "date_range"
                    currentValue: Config.options.background.widgets.clock.cookie.dateStyle
                    onSelected: newValue => {
                        Config.options.background.widgets.clock.cookie.dateStyle = newValue;
                    }
                    options: [
                        {
                            displayName: "",
                            icon: "block",
                            value: "hide"
                        },
                        {
                            displayName: Translation.tr("Bubble"),
                            icon: "bubble_chart",
                            value: "bubble"
                        },
                        {
                            displayName: Translation.tr("Border"),
                            icon: "rotate_right",
                            value: "border"
                        },
                        {
                            displayName: Translation.tr("Rect"),
                            icon: "rectangle",
                            value: "rect"
                        }
                    ]
                }
            }
            
            ContentSubsection {
                visible: Config.options.background.widgets.clock.style === "pixel"
                title: Translation.tr("Pixel Clock Settings")
                GroupedList {
                    visible: Config.options.background.widgets.clock.style === "pixel"
                    ConfigSelectionArray {
                        text: Translation.tr("Pixel clock orientation")
                        visible: Config.options.background.widgets.clock.style === "pixel"
                        icon: "screen_rotation"
                        currentValue: Config.options.background.widgets.clock.pixel.orientation
                        onSelected: newValue => {
                            Config.options.background.widgets.clock.pixel.orientation = newValue;
                        }
                        options: [
                            {
                                displayName: Translation.tr("Horizontal"),
                                icon: "swap_horiz",
                                value: "horizontal"
                            },
                            {
                                displayName: Translation.tr("Vertical"),
                                icon: "swap_vert",
                                value: "vertical"
                            }
                        ]
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Quote")
                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "check"
                        text: Translation.tr("Enable quote")
                        checked: Config.options.background.widgets.clock.quote.enable
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.quote.enable = checked;
                        }
                    }
                    ConfigSwitch {
                        buttonIcon: "font_download"
                        text: Translation.tr("Follow Clock Font")
                        enabled: Config.options.background.widgets.clock.style !== "pixel"
                        checked: Config.options.background.widgets.clock.quote.followClock
                        onCheckedChanged: {
                            Config.options.background.widgets.clock.quote.followClock = checked;
                        }
                    }
                    ConfigTextArea {
                        id: quoteField
                        Layout.fillWidth: true
                        fieldWidth: 300
                        buttonIcon: "format_quote"
                        text: Translation.tr("Quote text")
                        placeholderText: Translation.tr("Quote")
                        value: Config.options.background.widgets.clock.quote.text
                        onValueChanged: {
                            quoteDebounceTimer.restart();
                        }

                        Timer {
                            id: quoteDebounceTimer
                            interval: 600
                            repeat: false
                            onTriggered: {
                                Config.options.background.widgets.clock.quote.text = quoteField.value;
                            }
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "panorama"
            shape: MaterialShape.Shape.SoftBoom 
            title: Translation.tr("Custom Image")
            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "check"
                    text: Translation.tr("Enable custom image")
                    checked: Config.options.background.widgets.customImage.enable
                    onCheckedChanged: {
                        Config.options.background.widgets.customImage.enable = checked;
                    }
                }
                ConfigTextArea {
                    id: customImagePathField
                    Layout.fillWidth: true
                    fieldWidth: 300
                    buttonIcon: "image"
                    text: Translation.tr("Custom image file")
                    placeholderText: Translation.tr("e.g., /home/user/Pictures/photo.png")
                    value: Config.options.background.widgets.customImage.path
                    onValueChanged: customImagePathTimer.restart()

                    Timer {
                        id: customImagePathTimer
                        interval: 1000
                        onTriggered: Config.options.background.widgets.customImage.path = customImagePathField.value.trim()
                    }
                }
                ConfigSelectionShapeArray {
                    currentValue: Config.options.background.widgets.customImage.shape
                    shapeColor: Appearance.colors.colPrimary
                    backgroundColor: Appearance.colors.colPrimaryContainer
                    options: [
                        "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
                        "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
                        "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
                        "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
                        "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
                    ]
                    onSelected: newValue => {
                        Config.options.background.widgets.customImage.shape = newValue
                    }
                }
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "photo_size_select_large"
                    text: Translation.tr("Image card")
                    checked: Config.options.background.widgets.imageCard.enable
                    onCheckedChanged: {
                        Config.options.background.widgets.imageCard.enable = checked;
                    }
                }
                ConfigSelectionArray {
                    enabled: Config.options.background.widgets.imageCard.enable
                    text: Translation.tr("Image card layout")
                    icon: "grid_view"
                    currentValue: Config.options.background.widgets.imageCard.sizeMode
                    options: [
                        { displayName: "1x1", icon: "crop_square", value: "1x1" },
                        { displayName: "1x2", icon: "crop_landscape", value: "1x2" },
                        { displayName: "1x3", icon: "crop_16_9", value: "1x3" },
                        { displayName: "2x2", icon: "grid_view", value: "2x2" },
                        { displayName: "2x3", icon: "view_module", value: "2x3" }
                    ]
                    onSelected: newValue => {
                        Config.options.background.widgets.imageCard.sizeMode = newValue
                    }
                }
            }
        }

                ContentSection {
            id: settingsVisualizer
            icon: "graphic_eq"
            shape: MaterialShape.Shape.Burst
            title: Translation.tr("Visualizer")

            readonly property var entry: Config.options.background.widgets.visualizer
            readonly property bool bandStyle: ["mirror", "aurora", "dots"].includes(entry.style)

            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "check"
                    text: Translation.tr("Enable visualizer")
                    checked: settingsVisualizer.entry.enable
                    onCheckedChanged: {
                        settingsVisualizer.entry.enable = checked;
                    }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Visualizer style")
                    icon: "style"
                    currentValue: settingsVisualizer.entry.style
                    onSelected: newValue => {
                        settingsVisualizer.entry.style = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Classic"),
                            icon: "bar_chart",
                            value: "bars"
                        },
                        {
                            displayName: Translation.tr("Mirror"),
                            icon: "equalizer",
                            value: "mirror"
                        },
                        {
                            displayName: Translation.tr("Aurora"),
                            icon: "waves",
                            value: "aurora"
                        },
                        {
                            displayName: Translation.tr("Ring"),
                            icon: "album",
                            value: "ring"
                        },
                        {
                            displayName: Translation.tr("Dots"),
                            icon: "grid_on",
                            value: "dots"
                        }
                    ]
                }

                ConfigSelectionArray {
                    text: Translation.tr("Visualizer colors")
                    icon: "palette"
                    enabled: settingsVisualizer.entry.style !== "bars"
                    currentValue: settingsVisualizer.entry.colorSource
                    onSelected: newValue => {
                        settingsVisualizer.entry.colorSource = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Theme"),
                            icon: "palette",
                            value: "theme"
                        },
                        {
                            displayName: Translation.tr("Album cover"),
                            icon: "album",
                            value: "cover"
                        }
                    ]
                }
        
                ConfigSlider {
                    text: Translation.tr("Visualizer sensitivity (%)")
                    buttonIcon: "tune"
                    usePercentTooltip: false
                    enabled: settingsVisualizer.entry.style !== "bars"
                    value: settingsVisualizer.entry.sensitivity * 100
                    from: 50
                    to: 300
                    stopIndicatorValues: [100]
                    onValueChanged: {
                        settingsVisualizer.entry.sensitivity = Math.round(value) / 100;
                    }
                }
                ConfigSlider {
                    text: Translation.tr("Visualizer height")
                    buttonIcon: "height"
                    usePercentTooltip: false
                    enabled: settingsVisualizer.entry.style !== "bars" && settingsVisualizer.bandStyle
                    value: settingsVisualizer.entry.height
                    from: 120
                    to: 600
                    stopIndicatorValues: [260]
                    onValueChanged: {
                        settingsVisualizer.entry.height = Math.round(value);
                    }
                }
                ConfigSlider {
                    text: Translation.tr("Visualizer size")
                    buttonIcon: "aspect_ratio"
                    usePercentTooltip: false
                    enabled: settingsVisualizer.entry.style === "ring"
                    value: settingsVisualizer.entry.ringSize
                    from: 200
                    to: 900
                    stopIndicatorValues: [380]
                    onValueChanged: {
                        settingsVisualizer.entry.ringSize = Math.round(value);
                    }
                }
            }
        }

        ContentSection {
            id: settingsCustomText
            icon: "text_fields"
            shape: MaterialShape.Shape.Cookie4Sided
            title: Translation.tr("Text")

            readonly property var entry: Config.options.background.widgets.customText

            GroupedList {
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "check"
                    text: Translation.tr("Enable desktop text")
                    checked: settingsCustomText.entry.enable
                    onCheckedChanged: {
                        settingsCustomText.entry.enable = checked;
                    }
                }
                ConfigSwitch {
                    Layout.fillWidth: true
                    buttonIcon: "shadow"
                    text: Translation.tr("Text shadow")
                    checked: settingsCustomText.entry.shadow
                    onCheckedChanged: {
                        settingsCustomText.entry.shadow = checked;
                    }
                }
                ConfigTextArea {
                    id: customTextContentField
                    Layout.fillWidth: true
                    buttonIcon: "edit_note"
                    text: Translation.tr("Text to display")
                    description: Translation.tr("Double-click the text on your desktop to edit it, drag its corner to resize it")
                    placeholderText: Translation.tr("Text to display")
                    multiline: true
                    fieldWidth: 280
                    fieldHeight: 76
                    value: settingsCustomText.entry.content
                    onValueChanged: customTextContentDebounce.restart()

                    Timer {
                        id: customTextContentDebounce
                        interval: 500
                        onTriggered: {
                            if (customTextContentField.value !== settingsCustomText.entry.content)
                                settingsCustomText.entry.content = customTextContentField.value
                        }
                    }
                }
            }

            ContentSubsection {
                Layout.topMargin: 10
                title: Translation.tr("Font")

                GroupedList {
                    ConfigComboBox {
                        Layout.fillWidth: true
                        buttonIcon: "font_download"
                        fieldWidth: 50
                        text: Translation.tr("Font family")
                        textRole: "displayName"
                        model: Fonts.handwritingFamilies.map(family => ({
                            displayName: family,
                            value: family
                        }))
                        currentValue: settingsCustomText.entry.fontFamily
                        onSelected: newValue => { settingsCustomText.entry.fontFamily = newValue; }
                    }
                    ConfigTextArea {
                        id: settingsCustomFontField
                        buttonIcon: "custom_typography"
                        text: Translation.tr("Custom Font")
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        placeholderText: Translation.tr("Any installed font family")
                        value: Fonts.handwritingFamilies.includes(settingsCustomText.entry.fontFamily) ? "" : settingsCustomText.entry.fontFamily

                        onValueChanged: {
                            customTextFontDebounce.restart();
                        }

                        Timer {
                            id: customTextFontDebounce
                            interval: 500
                            repeat: false
                            onTriggered: {
                                if (settingsCustomFontField.value.trim() !== "")
                                    settingsCustomText.entry.fontFamily = settingsCustomFontField.value.trim()
                            }
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Font size")
                        value: settingsCustomText.entry.fontSize
                        usePercentTooltip: false
                        buttonIcon: "format_size"
                        from: 12
                        to: 400
                        stopIndicatorValues: [72]
                        onValueChanged: {
                            settingsCustomText.entry.fontSize = Math.round(value);
                        }
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Text alignment")
                        icon: "format_align_center"
                        currentValue: settingsCustomText.entry.alignment
                        onSelected: newValue => {
                            settingsCustomText.entry.alignment = newValue;
                        }
                        options: [
                            {
                                displayName: Translation.tr("Left"),
                                icon: "format_align_left",
                                value: "left"
                            },
                            {
                                displayName: Translation.tr("Center"),
                                icon: "format_align_center",
                                value: "center"
                            },
                            {
                                displayName: Translation.tr("Right"),
                                icon: "format_align_right",
                                value: "right"
                            }
                        ]
                    }
                }
            }

            ContentSubsection {
                Layout.topMargin: 10
                title: Translation.tr("Colors")
                
                GroupedList {
                    ConfigSwitch {
                        id: customTextAutoColorSwitch
                        buttonIcon: "auto_awesome"
                        text: Translation.tr("Automatic text colors")
                        checked: settingsCustomText.entry.color === ""
                        onCheckedChanged: {
                            if (checked) {
                                settingsCustomText.entry.color = ""
                            }
                        }
                    }

                    ColorSelectionArray {
                        icon: "palette"
                        text: Translation.tr("Text color")
                        currentValue: settingsCustomText.entry.color
                        onSelected: newValue => {
                            settingsCustomText.entry.color = newValue
                            customTextAutoColorSwitch.checked = false
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "widgets"
            shape: MaterialShape.Shape.Pill
            title: Translation.tr("Widgets")
            hint: Translation.tr("Widgets with a star are shown in the desktop menu")
            hintIcon: "info"

            ContentSubsection {
                title: Translation.tr("Show widgets on")
                visible: Hyprland.monitors.values.length > 1
                Layout.bottomMargin: 10

                WidgetsMonitorSelector {
                    configEntry: Config.options.background
                }
            }
            
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: [
                        {
                            icon: "weather_mix",
                            key: "weather",
                            name: Translation.tr("Weather"),
                            enabled: Config.options.background.widgets.weather.enable
                        },
                        {
                            icon: "image",
                            key: "images",
                            name: Translation.tr("Image converter"),
                            enabled: Config.options.background.widgets.images.enable
                        },
                        {
                            icon: "music_note",
                            key: "media",
                            name: Translation.tr("Media Player"),
                            enabled: Config.options.background.widgets.media.enable
                        },
                        {
                            icon: "memory",
                            key: "resources",
                            name: Translation.tr("Resources"),
                            enabled: Config.options.background.widgets.resources.enable
                        },
                        {
                            icon: "calendar_month",
                            key: "calendar",
                            name: Translation.tr("Calendar"),
                            enabled: Config.options.background.widgets.calendar.enable
                        },
                        {
                            icon: "public",
                            key: "worldClock",
                            name: Translation.tr("World Clock"),
                            enabled: Config.options.background.widgets.worldClock.enable
                        },
                        {
                            icon: "person",
                            key: "userCard",
                            name: Translation.tr("User Card"),
                            enabled: Config.options.background.widgets.userCard.enable
                        },
                        {
                            icon: "note_stack_add",
                            key: "notes",
                            name: Translation.tr("Notes"),
                            enabled: Config.options.background.widgets.notes.enable
                        },
                        {
                            icon: "add_task",
                            key: "todo",
                            name: Translation.tr("To-Do"),
                            enabled: Config.options.background.widgets.todo.enable
                        },
                        {
                            icon: "timer",
                            key: "timers",
                            name: Translation.tr("Timers"),
                            enabled: Config.options.background.widgets.timers.enable
                        },
                        {
                            icon: "sticker",
                            key: "sticker",
                            name: Translation.tr("Sticker"),
                            enabled: Config.options.background.widgets.sticker.enable
                        },
                        
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 105
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1
                        border.width: 1
                        border.color: Appearance.colors.colLayer0Border
                        ColumnLayout {
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                                margins: 12
                            }
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                MaterialSymbol {
                                    text: modelData.icon
                                    iconSize: Appearance.font.pixelSize.normal + 5
                                    color: Appearance.colors.colPrimary
                                }
                                Item { Layout.fillWidth: true }
                                ConfigSwitch {
                                    Layout.fillWidth: false
                                    checked: modelData.enabled
                                    onCheckedChanged: {
                                        if (modelData.icon === "weather_mix")
                                            Config.options.background.widgets.weather.enable = checked
                                        else if (modelData.icon === "image")
                                            Config.options.background.widgets.images.enable = checked
                                        else if (modelData.icon === "music_note")
                                            Config.options.background.widgets.media.enable = checked
                                        else if (modelData.icon === "memory")
                                            Config.options.background.widgets.resources.enable = checked
                                        else if (modelData.icon === "calendar_month")
                                            Config.options.background.widgets.calendar.enable = checked
                                        else if (modelData.icon === "public")
                                            Config.options.background.widgets.worldClock.enable = checked
                                        else if (modelData.icon === "person")
                                            Config.options.background.widgets.userCard.enable = checked
                                        else if (modelData.icon === "note_stack_add")
                                            Config.options.background.widgets.notes.enable = checked
                                        else if (modelData.icon === "add_task")
                                            Config.options.background.widgets.todo.enable = checked
                                        else if (modelData.icon === "timer")
                                            Config.options.background.widgets.timers.enable = checked
                                        else if (modelData.icon === "sticker")
                                            Config.options.background.widgets.sticker.enable = checked
                                    }
                                }
                            }
                            StyledText {
                                text: modelData.name
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                text: modelData.enabled ? Translation.tr("Enabled") : Translation.tr("Disabled")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                        RippleButton {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 8
                            implicitWidth: 30
                            implicitHeight: 30
                            buttonRadius: 15
                            colBackground: "transparent"
                            downAction: () => DesktopWidgets.toggleStar(modelData.key)
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: "star"
                                fill: DesktopWidgets.isStarred(modelData.key) ? 1 : 0
                                iconSize: Appearance.font.pixelSize.larger
                                color: DesktopWidgets.isStarred(modelData.key) ? Appearance.colors.colTertiary : Appearance.colors.colSubtext
                            }
                            StyledToolTip {
                                text: DesktopWidgets.isStarred(modelData.key) ? Translation.tr("Shown in the desktop menu") : Translation.tr("Hidden from the desktop menu")
                            }
                        }
                    }
                }
            }
            ContentSubsection {
                title: Translation.tr("Also in the desktop menu")
                Layout.bottomMargin: 10

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "schedule"
                        text: Translation.tr("Clock")
                        checked: DesktopWidgets.isStarred("clock")
                        onCheckedChanged: DesktopWidgets.setStarred("clock", checked)
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "graphic_eq"
                        text: Translation.tr("Visualizer")
                        checked: DesktopWidgets.isStarred("visualizer")
                        onCheckedChanged: DesktopWidgets.setStarred("visualizer", checked)
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "image"
                        text: Translation.tr("Custom Image")
                        checked: DesktopWidgets.isStarred("customImage")
                        onCheckedChanged: DesktopWidgets.setStarred("customImage", checked)
                    }
                }
            }
            ContentSubsection {
                title: Translation.tr("World clock")
                Layout.bottomMargin: 10

                GroupedList {
                    ConfigSpinBox {
                        enabled: Config.options.background.widgets.worldClock.enable
                        icon: "public"
                        text: Translation.tr("World clocks shown")
                        value: Config.options.background.widgets.worldClock.clockCount
                        from: 1; to: 4; stepSize: 1
                        onValueChanged: { Config.options.background.widgets.worldClock.clockCount = value }
                    }
                    ColumnLayout {
                        enabled: Config.options.background.widgets.worldClock.enable
                        spacing: 8
                        Repeater {
                            model: 4
                            delegate: ConfigComboBox {
                                required property int index
                                Layout.fillWidth: true
                                enabled: index < Config.options.background.widgets.worldClock.clockCount
                                buttonIcon: "schedule"
                                text: Translation.tr("World clock %1 time zone").arg(index + 1)
                                fieldWidth: 260
                                fixedWidth: true
                                searchable: true
                                model: WorldClock.comboModel.map(m => ({ displayName: m.label, value: m.tz }))
                                currentValue: WorldClock.timezones[index]
                                onSelected: newValue => WorldClock.setTimezone(index, newValue)
                            }
                        }
                    }
                }
            }
            ContentSubsection {
                title: Translation.tr("Canvas")
                Layout.bottomMargin: 10

                GroupedList {
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "grid_4x4"
                        text: Translation.tr("Show alignment grid while dragging")
                        checked: Config.options.background.showGrid
                        onCheckedChanged: {
                            Config.options.background.showGrid = checked;
                        }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "align_horizontal_center"
                        text: Translation.tr("Show snap lines when dropping")
                        checked: Config.options.background.showSnapLines
                        onCheckedChanged: {
                            Config.options.background.showSnapLines = checked;
                        }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "lock"
                        text: Translation.tr("Lock widget positions")
                        checked: Config.options.background.widgetsLocked
                        onCheckedChanged: { Config.options.background.widgetsLocked = checked }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "shadow"
                        text: Translation.tr("Widget shadows")
                        checked: Config.options.background.widgets.shadow
                        onCheckedChanged: { Config.options.background.widgets.shadow = checked }
                    }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        buttonIcon: "blur_on"
                        text: Translation.tr("Blur behind widgets")
                        checked: Config.options.background.widgets.blurWidgets
                        onCheckedChanged: { Config.options.background.widgets.blurWidgets = checked }
                    }
                    ConfigSlider {
                        enabled: Config.options.background.widgets.blurWidgets
                        text: Translation.tr("Widget blur size")
                        value: Config.options.background.widgets.blurRadius ?? 32
                        usePercentTooltip: false
                        buttonIcon: "aspect_ratio"
                        from: 1
                        to: 64
                        stopIndicatorValues: [32]
                        onValueChanged: Config.options.background.widgets.blurRadius = value
                    }
                }
            }
        }
    }
}
