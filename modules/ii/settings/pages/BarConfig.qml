import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Quickshell.Hyprland

ContentPage {
    id: page
    readonly property bool defaultWorkspacesDesign: (Config.options.bar.workspaces.style ?? "default") === "default"
    forceWidth: true

    readonly property color leftIconColor: {
        const name = Config.options.custom.iconColor || "onLayer0"
        return Appearance.colors[`col${name.charAt(0).toUpperCase()}${name.slice(1)}`] ?? Appearance.colors.colOnLayer0
    }

    property var allWidgets: [
        { id: "leftSidebarButton", name: Translation.tr("Left Sidebar Button"),  icon: "left_panel_open" },
        { id: "workspaces",        name: Translation.tr("Workspaces"),           icon: "steppers" },
        { id: "weatherBar",        name: Translation.tr("Weather"),              icon: "flare" },
        { id: "liveWallpaper",     name: Translation.tr("Live wallpaper"),        icon: "play_pause" },
        { id: "media",             name: Translation.tr("Media"),                icon: "music_note" },
        { id: "resources",         name: Translation.tr("Resources"),            icon: "empty_dashboard" },
        { id: "systemIcons",       name: Translation.tr("System Icons"),         icon: "info" },
        { id: "networkSpeed",      name: Translation.tr("Network Speed"),        icon: "network_check" },
        { id: "clockWidget",       name: Translation.tr("Clock"),                icon: "schedule" },
        { id: "utilButtons",       name: Translation.tr("Util Buttons"),         icon: "toggle_on" },
        { id: "sysTray",           name: Translation.tr("Tray"),                 icon: "inbox" },
        { id: "batteryIndicator",  name: Translation.tr("Battery"),              icon: "battery_android_frame_full" },
        { id: "bluetooth",         name: Translation.tr("Bluetooth"),            icon: "bluetooth" },
        { id: "activeWindow",      name: Translation.tr("Active Window"),        icon: "subtitles" },
        { id: "powerButton",       name: Translation.tr("Power Button"),         icon: "power_settings_new" },
        { id: "updatesCount",      name: Translation.tr("Updates"),              icon: "deployed_code_update" },
        { id: "docktoPanel",       name: Translation.tr("Dock to Panel"),        icon: "apps" },
        { id: "visualizer",        name: Translation.tr("Visualizer"),           icon: "graphic_eq" },
        { id: "hyprlandXkbIndicator",   name: Translation.tr("Keyboard Layout"), icon: "keyboard" },
        { id: "divisor",            name: Translation.tr("Divider"),             icon: "horizontal_distribute" },
        { id: "launcherButton",     name: Translation.tr("Launcher Button"),     icon: "search" },
        { id: "dynamicIsland",     name: Translation.tr("Dynamic Island"),     icon: "nest_wifi_pro" },
        { id: "aiUsage",           name: Translation.tr("AI Usage"),           icon: "neurology" },
        { id: "avatar",            name: Translation.tr("Avatar"),             icon: "account_circle" },
    ]

    function availableFor(section) {
        let used = [
            ...Config.options.bar.layouts.leftLayout,
            ...Config.options.bar.layouts.middleLayout,
            ...Config.options.bar.layouts.rightLayout
        ]
        if (section === "middle" && Config.options.bar.layouts.middleLayout.length > 0) {
            return Config.options.bar.layouts.middleLayout.includes("dynamicIsland") ? [] : allWidgets.filter(w => {
                if (w.id === "dynamicIsland") return false
                if (w.id === "divisor" && Config.options.bar.borderless !== "transparent") return false
                const multipleAllowed = ["visualizer", "divisor"]
                return !used.includes(w.id) || multipleAllowed.includes(w.id)
            })
        }
        const multipleAllowed = ["visualizer", "divisor"]
        return allWidgets.filter(w => {
            if (w.id === "divisor" && Config.options.bar.borderless !== "transparent") return false
            if (w.id === "dynamicIsland" && (Config.options.bar.vertical || section !== "middle")) return false
            return !used.includes(w.id) || multipleAllowed.includes(w.id)
        })
    }

    readonly property var usedWidgets: {
        const layouts = Config.options.bar.layouts
        const used = [...layouts.leftLayout, ...layouts.middleLayout, ...layouts.rightLayout]
        if (used.includes("dynamicIsland")) {
            used.push(Config.options.bar.dynamicIsland.leftWidget, Config.options.bar.dynamicIsland.rightWidget)
        }
        return used
    }

    function isUsed(id) {
        return page.usedWidgets.includes(id)
    }

    readonly property var widgetSections: ({
        dynamicIsland: Translation.tr("Dynamic Island"),
        sysTray: Translation.tr("Tray"),
        leftSidebarButton: Translation.tr("Left sidebar button"),
        divisor: Translation.tr("Divider"),
        utilButtons: Translation.tr("Utility buttons"),
        workspaces: Translation.tr("Workspaces"),
        resources: Translation.tr("Resources"),
        media: Translation.tr("Media"),
        aiUsage: Translation.tr("AI Usage")
    })

    function openWidgetSettings(id) {
        const title = page.widgetSections[id]
        if (title) page.goTo(title, title)
    }

    function getWidgetName(id) {
        const w = allWidgets.find(w => w.id === id)
        return w ? w.name : id
    }

    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "monitor"
            shape: MaterialShape.Shape.ClamShell
            visible: Hyprland.monitors.values.length > 1
            title: Translation.tr("Screens")
            ContentSubsection {
                title: Translation.tr("Show bar on")

                ColumnLayout {
                    id: monitorsCol
                    Layout.fillWidth: true
                    spacing: 2

                    Rectangle {
                        id: allRow
                        Layout.fillWidth: true
                        implicitHeight: allSwitchItem.implicitHeight + 16 + 8
                        color: Appearance.colors.colLayer1
                        topLeftRadius: Appearance.rounding.normal
                        topRightRadius: Appearance.rounding.normal
                        bottomLeftRadius: Appearance.rounding.unsharpenmore
                        bottomRightRadius: Appearance.rounding.unsharpenmore

                        ConfigSwitch {
                            id: allSwitchItem
                            anchors { fill: parent; margins: 8 }
                            buttonIcon: "tv_displays"
                            text: Translation.tr("All")
                            onCheckedChanged: {
                                if (checked) Config.options.bar.screenList = []
                            }

                            Binding {
                                target: allSwitchItem
                                property: "checked"
                                value: Config.options.bar.screenList.length === 0
                                restoreMode: Binding.RestoreBinding
                            }
                        }
                    }

                    Repeater {
                        model: Hyprland.monitors
                        delegate: Rectangle {
                            id: monitorRow
                            required property var modelData
                            required property int index
                            readonly property bool isLast: index === Hyprland.monitors.values.length - 1

                            Layout.fillWidth: true
                            implicitHeight: switchItem.implicitHeight + 16 + 8
                            color: Appearance.colors.colLayer1
                            topLeftRadius:     Appearance.rounding.unsharpenmore
                            topRightRadius:    Appearance.rounding.unsharpenmore
                            bottomLeftRadius:  isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore
                            bottomRightRadius: isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore

                            ConfigSwitch {
                                id: switchItem
                                anchors { fill: parent; margins: 8 }
                                buttonIcon: "monitor"
                                text: monitorRow.modelData.name
                                onCheckedChanged: {
                                    const allNames = Hyprland.monitors.values.map(m => m.name)
                                    let list = Config.options.bar.screenList.length === 0 ? allNames.slice() : Config.options.bar.screenList.slice()
                                    if (checked) {
                                        if (!list.includes(monitorRow.modelData.name)) list.push(monitorRow.modelData.name)
                                    } else {
                                        list = list.filter(s => s !== monitorRow.modelData.name)
                                    }
                                    Config.options.bar.screenList = list.length === allNames.length ? [] : list
                                }

                                Binding {
                                    target: switchItem
                                    property: "checked"
                                    value: Config.options.bar.screenList.length === 0 || Config.options.bar.screenList.includes(monitorRow.modelData.name)
                                    restoreMode: Binding.RestoreBinding
                                }
                            }
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "splitscreen_add"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Bar layout")
            hint: Translation.tr("Right-click a widget to open its settings (not every widget has settings here)")
            hintIcon: "info"

            GroupedList {
                LayoutSection {
                    sectionTitle: Config.options.bar.vertical ? Translation.tr("Top") : Translation.tr("Left")
                    layout: Config.options.bar.layouts.leftLayout
                    availableWidgets: page.availableFor("left")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.leftLayout = list
                    onWidgetContextRequested: id => page.openWidgetSettings(id)
                }

                LayoutSection {
                    sectionTitle: Translation.tr("Center")
                    layout: Config.options.bar.layouts.middleLayout
                    availableWidgets: page.availableFor("middle")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.middleLayout = list
                    onWidgetContextRequested: id => page.openWidgetSettings(id)
                }

                LayoutSection {
                    sectionTitle: Config.options.bar.vertical ? Translation.tr("Bottom") : Translation.tr("Right")
                    layout: Config.options.bar.layouts.rightLayout
                    availableWidgets: page.availableFor("right")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.rightLayout = list
                    onWidgetContextRequested: id => page.openWidgetSettings(id)
                }
            }
        }

        ContentSection {
            icon: "pivot_table_chart"
            shape: MaterialShape.Shape.Gem
            title: Translation.tr("Positioning & Styles")
            GroupedList {
                ConfigSelectionArray {
                    text: Translation.tr("Bar position")
                    icon: "swap_vert"
                    currentValue: (Config.options.bar.bottom ? 1 : 0) | (Config.options.bar.vertical ? 2 : 0)
                    onSelected: newValue => {
                        Config.options.bar.bottom = (newValue & 1) !== 0;
                        Config.options.bar.vertical = (newValue & 2) !== 0;
                    }
                    options: [
                        { displayName: Translation.tr("Top"),    icon: "arrow_upward",   value: 0 },
                        { displayName: Translation.tr("Left"),   icon: "arrow_back",     value: 2 },
                        { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: 1 },
                        { displayName: Translation.tr("Right"),  icon: "arrow_forward",  value: 3 }
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Bar style")
                    icon: "style"
                    textOnlyWhenActive: true
                    currentValue: Config.options.bar.cornerStyle
                    onSelected: newValue => { Config.options.bar.cornerStyle = newValue; }
                    options: [
                        { displayName: Translation.tr("Hug"),     icon: "line_curve", value: 0 },
                        { displayName: Translation.tr("Split Hug"), icon: "splitscreen", value: 6 },
                        { displayName: Translation.tr("Float"),   icon: "view_day",   value: 1 },
                        { displayName: Translation.tr("Islands"), icon: "crop_3_2",   value: 2 },
                        { displayName: Translation.tr("M3"), icon: "interests",   value: 3 },
                        { displayName: Translation.tr("M3 Hug"), icon: "category", value: 4 },
                        { displayName: Translation.tr("Panel"), icon: "toolbar",   value: 5 }
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Group style")
                    icon: "tab_group"
                    currentValue: Config.options.bar.borderless
                    onSelected: newValue => { Config.options.bar.borderless = newValue; }
                    options: [
                        { displayName: Translation.tr(""),          icon: "block",          value: "transparent" },
                        { displayName: Translation.tr("Pills"),     icon: "pill",           value: "pills" },
                        { displayName: Translation.tr("Separated"), icon: "view_column_2",  value: "separated" },
                        { displayName: Translation.tr("Segmented"), icon: "tablet",           value: "segmented" },
                    ]
                }
                ColorSelectionArray {
                    icon: "brush"
                    text: Translation.tr("Group Color")
                    options: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "layer1", "layer0"]
                    currentValue: Config.options.bar.groupColor
                    onSelected: newValue => {
                        Config.options.bar.groupColor = newValue
                    }
                }
                ConfigRow{
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "variable_insert"
                        text: Translation.tr("Show bar background")
                        enabled: Config.options.bar.cornerStyle === 0 || Config.options.bar.cornerStyle === 1
                        checked: Config.options.bar.showBackground
                        onCheckedChanged: { Config.options.bar.showBackground = checked; }
                    }
                    ConfigSelectionArray {
                        text: Translation.tr("Autohide")
                        icon: "preview_off"
                        currentValue: Config.options.bar.autoHide.enable
                        onSelected: newValue => { Config.options.bar.autoHide.enable = newValue; }
                        options: [
                            { displayName: Translation.tr("No"),  icon: "close", value: false },
                            { displayName: Translation.tr("Yes"), icon: "check", value: true }
                        ]
                    }
                }
                ConfigSwitch {
                    enabled: Config.options.bar.autoHide.enable
                    buttonIcon: "keyboard_command_key"
                    text: Translation.tr("Autohide: show the bar while Super is held")
                    checked: Config.options.bar.autoHide.showWhenPressingSuper.enable
                    onCheckedChanged: { Config.options.bar.autoHide.showWhenPressingSuper.enable = checked; }
                }
                ConfigSpinBox {
                    enabled: Config.options.bar.autoHide.enable && Config.options.bar.autoHide.showWhenPressingSuper.enable
                    icon: "hourglass_top"
                    text: Translation.tr("Autohide: Super hold before showing (ms)")
                    value: Config.options.bar.autoHide.showWhenPressingSuper.delay
                    from: 0; to: 1000; stepSize: 20
                    onValueChanged: { Config.options.bar.autoHide.showWhenPressingSuper.delay = value; }
                }
                ConfigSwitch {
                    enabled: Config.options.bar.autoHide.enable
                    buttonIcon: "expand"
                    text: Translation.tr("Autohide: push windows aside when the bar shows")
                    checked: Config.options.bar.autoHide.pushWindows
                    onCheckedChanged: { Config.options.bar.autoHide.pushWindows = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "expand"
                    enabled: Config.options.bar.showFrame
                    text: Translation.tr("Overlap windows when center-only")
                    checked: Config.options.bar.centerOnlyReserveFrame
                    onCheckedChanged: { Config.options.bar.centerOnlyReserveFrame = checked; }
                }
                ConfigRow {
                    ConfigSwitch {
                        buttonIcon: "panorama_wide_angle"
                        text: Translation.tr("Show Frame")
                        checked: Config.options.bar.showFrame

                        property bool switchReady: false
                        Component.onCompleted: Qt.callLater(() => switchReady = true)

                        onCheckedChanged: {
                            if (switchReady && checked) {
                                GlobalStates.refreshBar();
                            }
                            Config.options.bar.showFrame = checked;
                        }
                    }
                    ConfigSwitch {
                        buttonIcon: "colors"
                        enabled: Config.options.bar.showFrame
                        text: Translation.tr("Follow Frame Color")
                        checked: Config.options.bar.followFrameColor
                        onCheckedChanged: { Config.options.bar.followFrameColor = checked; }
                    }
                }
                ConfigSpinBox {
                    icon: "eraser_size_1"
                    text: Translation.tr("Frame thickness")
                    value: Config.options.bar.frameThickness
                    from: 2
                    to: 10
                    stepSize: 1
                    onValueChanged: {
                        Config.options.bar.frameThickness = value;
                    }
                }
                ColorSelectionArray {
                    icon: "imagesearch_roller"
                    text: Translation.tr("Frame Color")
                    options: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "layer0", "black"] // sorry only solid colors transparency looks bad
                    currentValue: Config.options.bar.frameColor
                    onSelected: newValue => {
                        Config.options.bar.frameColor = newValue
                    }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Rounded screen corners")
                    icon: "rounded_corner"
                    currentValue: Config.options.appearance.fakeScreenRounding
                    onSelected: newValue => { Config.options.appearance.fakeScreenRounding = newValue; }
                    options: [
                        { displayName: Translation.tr("No"), icon: "close", value: 0 },
                        { displayName: Translation.tr("Yes"), icon: "check", value: 1 },
                        { displayName: Translation.tr("When not fullscreen"), icon: "fullscreen_exit", value: 2 }
                    ]
                }
            }
        }

        ContentSection {
            icon: "nest_wifi_pro"
            shape: MaterialShape.Shape.Cookie4Sided
            title: Translation.tr("Dynamic Island")
            visible: page.isUsed("dynamicIsland")

            GroupedList {
                ConfigSelectionArray {
                    text: Translation.tr("Island left widget")
                    icon: "right_panel_open"
                    currentValue: Config.options.bar.dynamicIsland.leftWidget
                    onSelected: newValue => { Config.options.bar.dynamicIsland.leftWidget = newValue; }
                    options: [
                        { displayName: Translation.tr(""),    icon: "block",        value: "none" },
                        { displayName: Translation.tr("Clock"),   icon: "schedule",     value: "clockWidget" },
                        { displayName: Translation.tr("Weather"), icon: "partly_cloudy_day", value: "weatherBar" },
                        { displayName: Translation.tr("Updates"), icon: "update",       value: "updatesCount" }
                    ]
                }
                ConfigSelectionArray {
                    text: Translation.tr("Island right widget")
                    icon: "left_panel_open"
                    currentValue: Config.options.bar.dynamicIsland.rightWidget
                    onSelected: newValue => { Config.options.bar.dynamicIsland.rightWidget = newValue; }
                    options: [
                        { displayName: Translation.tr(""),         icon: "block",        value: "none" },
                        { displayName: Translation.tr("System icons"), icon: "settings",     value: "systemIcons" },
                        { displayName: Translation.tr("Tray"),  icon: "apps",         value: "sysTray" },
                        { displayName: Translation.tr("Util buttons"), icon: "widgets",   value: "utilButtons" }
                    ]
                }
            }

            ContentSubsection {
                Layout.topMargin: 10
                title: Translation.tr("Media")
                GroupedList {
                    ConfigSelectionArray {
                        text: Translation.tr("Visualizer style")
                        icon: "graphic_eq"
                        currentValue: Config.options.bar.dynamicIsland.visualizerStyle
                        onSelected: newValue => { Config.options.bar.dynamicIsland.visualizerStyle = newValue; }
                        options: [
                            { displayName: Translation.tr(""),      icon: "block",       value: "none" },
                            { displayName: Translation.tr("Dots"),  icon: "steppers",     value: "dots" },
                            { displayName: Translation.tr("Wave"),  icon: "ssid_chart",   value: "wave" }
                        ]
                    }
                    ConfigSwitch {
                        buttonIcon: "play_circle"
                        text: Translation.tr("Show media controls")
                        checked: Config.options.bar.dynamicIsland.showMediaControls
                        onCheckedChanged: { Config.options.bar.dynamicIsland.showMediaControls = checked; }
                    }
                }
            }
        }

        ContentSection {
            icon: "notifications"
            shape: MaterialShape.Shape.Bun
            title: Translation.tr("Notifications")
            
            GroupedList {
                ConfigComboBox { // too much items for configselectionarray - I know it's not the best place to put this but I can change it later
                    text: Translation.tr("Popup position")
                    buttonIcon: "my_location" 
                    currentValue: Config.options.notifications.position
                    fieldWidth: 50
                    onSelected: newValue => {
                        Config.options.notifications.position = newValue;
                    }
                    model: [
                        {
                            displayName: Translation.tr("Top left"),
                            value: "top_left"
                        },
                        {
                            displayName: Translation.tr("Top center"),
                            value: "top_center"
                        },
                        {
                            displayName: Translation.tr("Top right"),
                            value: "top_right"
                        },
                        {
                            displayName: Translation.tr("Bottom left"),
                            value: "bottom_left"
                        },
                        {
                            displayName: Translation.tr("Bottom center"),
                            value: "bottom_center"
                        },
                        {
                            displayName: Translation.tr("Bottom right"),
                            value: "bottom_right"
                        }
                    ]
                }
                ConfigSwitch {
                    buttonIcon: "counter_2"
                    text: Translation.tr("Unread indicator: show count")
                    checked: Config.options.bar.indicators.notifications.showUnreadCount
                    onCheckedChanged: { Config.options.bar.indicators.notifications.showUnreadCount = checked; }
                }
                ConfigSpinBox {
                    icon: "av_timer"
                    text: Translation.tr("Timeout duration (if not defined by notification) (ms)")
                    value: Config.options.notifications.timeout
                    from: 1000
                    to: 60000
                    stepSize: 1000
                    onValueChanged: {
                        Config.options.notifications.timeout = value;
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Square
            icon: "inbox_customize"
            title: Translation.tr("Tray")
            visible: page.isUsed("sysTray")
            GroupedList {
                ConfigSwitch {
                    buttonIcon: "keep"; text: Translation.tr("Make tray icons pinned by default")
                    checked: Config.options.tray.invertPinnedItems
                    onCheckedChanged: { Config.options.tray.invertPinnedItems = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "colors"; text: Translation.tr("Tint tray icons")
                    checked: Config.options.tray.monochromeIcons
                    onCheckedChanged: { Config.options.tray.monochromeIcons = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "visibility_off"
                    text: Translation.tr("Hide idle (passive) tray icons")
                    checked: Config.options.tray.filterPassive
                    onCheckedChanged: { Config.options.tray.filterPassive = checked; }
                }
            }
        }

        ContentSection {
            icon: "right_panel_open"
            shape: MaterialShape.Shape.Pentagon
            title: Translation.tr("Left sidebar button")
            visible: page.isUsed("leftSidebarButton")

            GroupedList {
                ConfigRow {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    spacing: 10

                    CustomIcon {
                        source: Config.options.custom.distroIcon || SystemInfo.distroIcon
                        colorize: Config.options.custom.colorizeIcon
                        color: page.leftIconColor
                        customFolder: Config.options.custom.iconsPath
                        width: Appearance.font.pixelSize.larger
                        height: Appearance.font.pixelSize.larger
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Icon")
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    StyledText {
                        text: (Config.options.custom.distroIcon || SystemInfo.distroIcon).replace("-symbolic", "")
                        color: Appearance.colors.colSubtext
                    }
                }
                IconPickerGrid {
                    customFolder: Config.options.custom.iconsPath
                    currentValue: Config.options.custom.distroIcon
                    colorize: Config.options.custom.colorizeIcon
                    iconColor: page.leftIconColor
                    onSelected: name => { Config.options.custom.distroIcon = name }
                }
                ConfigTextArea {
                    id: iconsPathField
                    Layout.fillWidth: true
                    buttonIcon: "folder_open"
                    text: Translation.tr("Custom icons folder")
                    placeholderText: Translation.tr("Leave empty to use the built-in icons, e.g. ~/Pictures/icons")
                    value: Config.options.custom.iconsPath
                    onValueChanged: iconsPathDebounce.restart()

                    Timer {
                        id: iconsPathDebounce
                        interval: 600
                        onTriggered: Config.options.custom.iconsPath = iconsPathField.value
                    }
                }
                ConfigSwitch {
                    buttonIcon: "colors"
                    text: Translation.tr("Tint left-sidebar button icon")
                    checked: Config.options.custom.colorizeIcon
                    onCheckedChanged: { Config.options.custom.colorizeIcon = checked }
                }
                ColorSelectionArray {
                    enabled: Config.options.custom.colorizeIcon
                    opacity: enabled ? 1 : 0.4
                    icon: "palette"
                    text: Translation.tr("Left-sidebar button icon color")
                    options: ["onLayer0", "primary", "secondary", "tertiary", "onPrimaryContainer", "onSecondaryContainer", "onTertiaryContainer"]
                    currentValue: Config.options.custom.iconColor
                    onSelected: newValue => { Config.options.custom.iconColor = newValue }
                }
            }
        }

        ContentSection {
            icon: "vertical_align_center"
            shape: MaterialShape.Shape.Diamond
            title: Translation.tr("Divider")
            visible: page.isUsed("divisor")

            GroupedList {
                ConfigSelectionArray {
                    text: Translation.tr("Divider style")
                    icon: "style"
                    currentValue: Config.options.bar.divider.style
                    onSelected: newValue => { Config.options.bar.divider.style = newValue; }
                    options: [
                        { displayName: Translation.tr("Line"),  icon: "more_vert",       value: "rect" },
                        { displayName: Translation.tr("Dot"),   icon: "fiber_manual_record", value: "dot" },
                        { displayName: Translation.tr("Space"), icon: "space_bar",       value: "space" }
                    ]
                }
                ConfigSpinBox {
                    icon: "width"
                    enabled: Config.options.bar.divider.style === "space"
                    text: Translation.tr("Divider space width (px)")
                    value: Config.options.bar.divider.spacing
                    from: 4
                    to: 400
                    stepSize: 2
                    onValueChanged: {
                        Config.options.bar.divider.spacing = value;
                    }
                }
            }
        }

        ContentSection {
            icon: "buttons_alt"
            shape: MaterialShape.Shape.SoftBurst
            title: Translation.tr("Utility buttons")
            visible: page.isUsed("utilButtons")

            GroupedList {
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "screenshot_region"
                        text: Translation.tr("Screen snip")
                        checked: Config.options.bar.utilButtons.showScreenSnip
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenSnip = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "colorize"
                        text: Translation.tr("Color picker")
                        checked: Config.options.bar.utilButtons.showColorPicker
                        onCheckedChanged: { Config.options.bar.utilButtons.showColorPicker = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "keyboard"
                        text: Translation.tr("Keyboard toggle")
                        checked: Config.options.bar.utilButtons.showKeyboardToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showKeyboardToggle = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "mic"
                        text: Translation.tr("Mic toggle")
                        checked: Config.options.bar.utilButtons.showMicToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showMicToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "dark_mode"
                        text: Translation.tr("Dark/Light toggle")
                        checked: Config.options.bar.utilButtons.showDarkModeToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showDarkModeToggle = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "speed"
                        text: Translation.tr("Performance Profile")
                        checked: Config.options.bar.utilButtons.showPerformanceProfileToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showPerformanceProfileToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "screen_record"
                        text: Translation.tr("Record Screen")
                        checked: Config.options.bar.utilButtons.showScreenRecord
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenRecord = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "imagesmode"
                        text: Translation.tr("Wallpapers Toggle")
                        checked: Config.options.bar.utilButtons.showWallpaperToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showWallpaperToggle = checked }
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Cookie12Sided
            icon: "steppers"; title: Translation.tr("Workspaces")
            visible: page.isUsed("workspaces")
            GroupedList {
                ConfigSelectionArray {
                    text: Translation.tr("Workspace style")
                    icon: "style"
                    currentValue: Config.options.bar.workspaces.style ?? "default"
                    onSelected: newValue => {
                        Config.options.bar.workspaces.style = newValue
                    }
                    options: [
                        { displayName: Translation.tr("Default"), icon: "view_carousel",         value: "default" },
                        { displayName: Translation.tr("GNOME"),   icon: "more_horiz",            value: "gnome" },
                        { displayName: Translation.tr("Dots"),    icon: "hdr_weak",               value: "dots" },
                        { displayName: Translation.tr("Ticks"),   icon: "more_vert",             value: "ticks" }
                    ]
                }
                ConfigSpinBox {
                    icon: "view_column"; text: Translation.tr("Workspaces shown")
                    value: Config.options.bar.workspaces.shown
                    from: 1; to: 30
                    onValueChanged: { Config.options.bar.workspaces.shown = value; }
                }
                ConfigSwitch {
                    enabled: page.defaultWorkspacesDesign
                    buttonIcon: "counter_1"; text: Translation.tr("Always show numbers")
                    checked: Config.options.bar.workspaces.alwaysShowNumbers
                    onCheckedChanged: { Config.options.bar.workspaces.alwaysShowNumbers = checked; }
                }
                ConfigSelectionArray {
                    enabled: page.defaultWorkspacesDesign
                    opacity: page.defaultWorkspacesDesign ? 1 : 0.5
                    text: Translation.tr("Numbers style")
                    icon: "looks_3"
                    currentValue: JSON.stringify(Config.options.bar.workspaces.numberMap)
                    onSelected: newValue => {
                        Config.options.bar.workspaces.numberMap = JSON.parse(newValue)
                    }
                    options: [
                        { displayName: Translation.tr("Normal"),    icon: "timer_10",        value: '[]' },
                        { displayName: Translation.tr("Han chars"), icon: "glyphs",          value: '["一","二","三","四","五","六","七","八","九","十","十一","十二","十三","十四","十五","十六","十七","十八","十九","二十"]' },
                        { displayName: Translation.tr("Roman"),     icon: "account_balance", value: '["I","II","III","IV","V","VI","VII","VIII","IX","X","XI","XII","XIII","XIV","XV","XVI","XVII","XVIII","XIX","XX"]' }
                    ]
                }
                ConfigSwitch {
                    enabled: page.defaultWorkspacesDesign
                    buttonIcon: "award_star"; text: Translation.tr("Show app icons in workspaces")
                    checked: Config.options.bar.workspaces.showAppIcons
                    onCheckedChanged: { Config.options.bar.workspaces.showAppIcons = checked; }
                }
                ConfigSwitch {
                    enabled: page.defaultWorkspacesDesign && Config.options.bar.workspaces.showAppIcons
                    buttonIcon: "colors"
                    text: Translation.tr("Tint workspace icons")
                    checked: Config.options.bar.workspaces.monochromeIcons
                    onCheckedChanged: { Config.options.bar.workspaces.monochromeIcons = checked; }
                }
                ConfigSelectionArray {
                    enabled: page.defaultWorkspacesDesign
                    opacity: page.defaultWorkspacesDesign ? 1 : 0.5
                    text: Translation.tr("Workspace indicator style")
                    icon: "page_control"
                    currentValue: Config.options.bar.workspaces.indicatorStyle ?? "icon"
                    onSelected: newValue => {
                        Config.options.bar.workspaces.indicatorStyle = newValue
                    }
                    options: [
                        { displayName: Translation.tr("Dots"),  icon: "radio_button_checked",   value: "dot" },
                        { displayName: Translation.tr("Icons"), icon: "interests",              value: "icon" },
                    ]
                }
            }
        }

        ContentSection {
            icon: "battery_android_full"
            title: Translation.tr("Battery indicator")
            visible: page.isUsed("batteryIndicator")

            GroupedList {
                ConfigComboBox {
                    Layout.fillWidth: true
                    buttonIcon: "style"
                    text: Translation.tr("Battery style")
                    fieldWidth: 220
                    fixedWidth: true
                    currentValue: Config.options.bar.battery.style
                    onSelected: newValue => { Config.options.bar.battery.style = newValue }
                    model: [
                        { displayName: "Android", value: "bar" },
                        { displayName: "iOS", value: "ios" },
                        { displayName: "macOS", value: "macos" },
                        { displayName: "Windows", value: "windows" },
                        { displayName: Translation.tr("Ring"), value: "ring" },
                        { displayName: Translation.tr("Icon"), value: "icon" },
                        { displayName: Translation.tr("Number"), value: "number" }
                    ]
                }
                ConfigSwitch {
                    buttonIcon: "percent"
                    text: Translation.tr("Show battery percentage")
                    checked: Config.options.bar.battery.showPercentage
                    onCheckedChanged: { Config.options.bar.battery.showPercentage = checked }
                }
                ConfigSwitch {
                    buttonIcon: "bolt"
                    text: Translation.tr("Charging bolt")
                    checked: Config.options.bar.battery.showCharging
                    onCheckedChanged: { Config.options.bar.battery.showCharging = checked }
                }
            }
        }

        ContentSection {
            icon: "empty_dashboard"
            shape: MaterialShape.Shape.Burst
            title: Translation.tr("Resources")
            visible: page.isUsed("resources")

            GroupedList {
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "planner_review"
                        text: Translation.tr("CPU")
                        checked: Config.options.bar.resources.alwaysShowCpu
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowCpu = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "thermostat"
                        text: Translation.tr("CPU Temperature")
                        checked: Config.options.bar.resources.alwaysShowCpuTemp
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowCpuTemp = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "memory"
                        text: Translation.tr("RAM")
                        checked: Config.options.bar.resources.alwaysShowRam
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowRam = checked }
                    }
                    ConfigSwitch {
                        buttonIcon: "storage"
                        text: Translation.tr("Disk")
                        checked: Config.options.bar.resources.alwaysShowDisk
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowDisk = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        buttonIcon: "swap_horiz"
                        text: Translation.tr("Swap")
                        checked: Config.options.bar.resources.alwaysShowSwap
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowSwap = checked }
                    }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Resources style")
                    icon: "style"
                    currentValue: Config.options.bar.resources.style
                    onSelected: newValue => { Config.options.bar.resources.style = newValue; }
                    options: [
                        { displayName: Translation.tr("Filled"),    icon: "incomplete_circle",  value: "filled" },
                        { displayName: Translation.tr("Outline"),   icon: "circles",            value: "outline" },
                        { displayName: Translation.tr("Text"),      icon: "text_fields",        value: "text" }
                    ]
                }
                ConfigSwitch {
                    buttonIcon: "decimal_increase"; text: Translation.tr("Show resource percentages")
                    checked: Config.options.bar.resources.showValue
                    onCheckedChanged: { Config.options.bar.resources.showValue = checked; }
                }
                ConfigSpinBox {
                    icon: "av_timer"
                    text: Translation.tr("Resources polling interval (ms)")
                    value: Config.options.resources.updateInterval
                    from: 100
                    to: 10000
                    stepSize: 100
                    onValueChanged: {
                        Config.options.resources.updateInterval = value;
                    }
                }
                ConfigSpinBox {
                    icon: "warning"
                    text: Translation.tr("CPU usage warning (%)")
                    value: Config.options.bar.resources.cpuWarningThreshold
                    from: 0; to: 100; stepSize: 5
                    onValueChanged: { Config.options.bar.resources.cpuWarningThreshold = value; }
                }
                ConfigSpinBox {
                    icon: "warning"
                    text: Translation.tr("RAM usage warning (%)")
                    value: Config.options.bar.resources.memoryWarningThreshold
                    from: 0; to: 100; stepSize: 5
                    onValueChanged: { Config.options.bar.resources.memoryWarningThreshold = value; }
                }
                ConfigSpinBox {
                    icon: "warning"
                    text: Translation.tr("Swap usage warning (%)")
                    value: Config.options.bar.resources.swapWarningThreshold
                    from: 0; to: 100; stepSize: 5
                    onValueChanged: { Config.options.bar.resources.swapWarningThreshold = value; }
                }
            }
        }

        ContentSection {
            icon: "neurology"
            title: Translation.tr("AI Usage")

            GroupedList {
                ConfigSwitch {
                    buttonIcon: "terminal"
                    text: Translation.tr("Claude Code")
                    checked: Config.options.bar.aiUsage.claudeEnabled
                    onCheckedChanged: Config.options.bar.aiUsage.claudeEnabled = checked
                }
                ConfigSwitch {
                    buttonIcon: "code"
                    text: Translation.tr("Codex")
                    checked: Config.options.bar.aiUsage.codexEnabled
                    onCheckedChanged: Config.options.bar.aiUsage.codexEnabled = checked
                }
            }
        }

        ContentSection {
            icon: "music_note"
            shape: MaterialShape.Shape.Sunny
            title: Translation.tr("Media")
            visible: page.isUsed("media")

            GroupedList {
                ConfigTextArea {
                    id: preferredPlayerField
                    Layout.fillWidth: true
                    buttonIcon: "play_circle"
                    text: Translation.tr("Preferred Player")
                    placeholderText: Translation.tr("e.g. spotify, firefox")
                    value: Config.options.bar.media.preferredPlayer
                    onValueChanged: {
                        mediaDebounceTimer.restart();
                    }

                    Timer {
                        id: mediaDebounceTimer
                        interval: 600
                        repeat: false
                        onTriggered: {
                            Config.options.bar.media.preferredPlayer = preferredPlayerField.value;
                        }
                    }
                }
                ConfigSwitch {
                    buttonIcon: "keep"; text: Translation.tr("Pin media controls")
                    checked: Config.options.bar.media.alwaysVisible
                    onCheckedChanged: { Config.options.bar.media.alwaysVisible = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "titlecase"; text: Translation.tr("Show only title")
                    checked: Config.options.bar.media.onlyTitle
                    onCheckedChanged: { Config.options.bar.media.onlyTitle = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "lyrics"
                    text: Translation.tr("Show lyrics in the bar media popup")
                    checked: Config.options.bar.media.showLyrics
                    onCheckedChanged: { Config.options.bar.media.showLyrics = checked; }
                }
                ConfigSpinBox {
                    icon: "width"
                    text: Translation.tr("Max media width")
                    value: Config.options.bar.media.maxWidth
                    from: 100
                    to: 500
                    stepSize: 10
                    onValueChanged: {
                        Config.options.bar.media.maxWidth = value;
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Puffy
            icon: "tooltip"; title: Translation.tr("Tooltips")
            GroupedList {
                ConfigSwitch {
                    buttonIcon: "visibility"; text: Translation.tr("Enable tooltips")
                    checked: Config.options.bar.tooltips.enable
                    onCheckedChanged: { Config.options.bar.tooltips.enable = checked; }
                }
                ConfigSwitch {
                    buttonIcon: "ads_click"; text: Translation.tr("Click to show tooltips")
                    checked: Config.options.bar.tooltips.clickToShow
                    onCheckedChanged: { Config.options.bar.tooltips.clickToShow = checked; }
                    enabled: Config.options.bar.tooltips.enable
                }
                ConfigSelectionArray {
                    text: Translation.tr("Tooltip style")
                    icon: "tooltip"
                    enabled: Config.options.bar.tooltips.enable
                    currentValue: Config.options.bar.tooltips.style
                    onSelected: newValue => { Config.options.bar.tooltips.style = newValue }
                    options: [
                        { displayName: Translation.tr("Default"), icon: "tooltip", value: "default" },
                        { displayName: Translation.tr("Morph"), icon: "join_inner", value: "morph" }
                    ]
                }
            }
        }
    }
}
