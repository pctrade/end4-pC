import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: page
    forceWidth: true

    ColumnLayout {
        id: mainLayout
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "call_to_action"
            title: Translation.tr("Dock")
            shape: MaterialShape.Shape.Cookie6Sided

            GroupedList {
                ConfigSwitch {
                    buttonIcon: "check"
                    text: Translation.tr("Enable dock")
                    checked: Config.options.dock.enable
                    onCheckedChanged: { Config.options.dock.enable = checked }
                }
                ConfigSwitch {
                    buttonIcon: "background_dot_small"
                    text: Translation.tr("Dock background")
                    checked: Config.options.dock.showBackground
                    onCheckedChanged: { Config.options.dock.showBackground = checked }
                }
                ConfigSwitch {
                    buttonIcon: "highlight_mouse_cursor"
                    text: Translation.tr("Hover to reveal")
                    checked: Config.options.dock.hoverToReveal
                    onCheckedChanged: { Config.options.dock.hoverToReveal = checked }
                }
                ConfigSwitch {
                    buttonIcon: "push_pin"
                    text: Translation.tr("Pinned on startup")
                    checked: Config.options.dock.pinnedOnStartup
                    onCheckedChanged: { Config.options.dock.pinnedOnStartup = checked }
                }
            }
        }

        ContentSection {
            icon: "palette"
            shape: MaterialShape.Shape.Cookie9Sided
            title: Translation.tr("Dock appearance")
            GroupedList {
                ConfigSelectionArray {
                    text: Translation.tr("Dock style")
                    icon: "dock_to_bottom"
                    currentValue: Config.options.dock.style
                    onSelected: newValue => { Config.options.dock.style = newValue }
                    options: [
                        { displayName: Translation.tr("Float"), icon: "call_to_action", value: "float" },
                        { displayName: Translation.tr("Hug"), icon: "dock_to_bottom", value: "hug" }
                    ]
                }
                ConfigSwitch {
                    buttonIcon: "zoom_in"
                    text: Translation.tr("Dock magnification")
                    checked: Config.options.dock.magnify
                    onCheckedChanged: { Config.options.dock.magnify = checked }
                }
                ConfigSpinBox {
                    visible: Config.options.dock.magnify
                    icon: "zoom_out_map"
                    text: Translation.tr("Magnification amount (%)")
                    value: Config.options.dock.magnification * 100
                    from: 110
                    to: 220
                    stepSize: 10
                    onValueChanged: { Config.options.dock.magnification = value / 100 }
                }
                ConfigSelectionArray {
                    text: Translation.tr("Dock position")
                    icon: "dock_to_bottom"
                    currentValue: Config.options.dock.position
                    onSelected: newValue => { Config.options.dock.position = newValue }
                    options: [
                        { displayName: Translation.tr("Left"), icon: "dock_to_left", value: "left" },
                        { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" },
                        { displayName: Translation.tr("Right"), icon: "dock_to_right", value: "right" }
                    ]
                }
                ConfigSpinBox {
                    icon: "rounded_corner"
                    text: Translation.tr("Dock corner radius")
                    value: Config.options.dock.radius
                    from: 0
                    to: 40
                    stepSize: 1
                    onValueChanged: { Config.options.dock.radius = value }
                }
                ConfigSpinBox {
                    icon: "height"
                    text: Translation.tr("Dock height")
                    value: Config.options.dock.height
                    from: 40
                    to: 120
                    stepSize: 2
                    onValueChanged: { Config.options.dock.height = value }
                }
                ColorSelectionArray {
                    icon: "format_paint"
                    text: Translation.tr("Dock background color")
                    options: ["layer0", "layer1", "primaryContainer", "secondaryContainer", "tertiaryContainer", "primary", "secondary", "tertiary"]
                    currentValue: Config.options.dock.backgroundColor
                    onSelected: newValue => { Config.options.dock.backgroundColor = newValue }
                }
                ConfigSwitch {
                    enabled: Config.options.dock.style === "hug"
                    buttonIcon: "filter_frames"
                    text: Translation.tr("Follow frame color")
                    checked: Config.options.dock.followFrameColor
                    onCheckedChanged: { Config.options.dock.followFrameColor = checked }
                }
                ConfigSwitch {
                    enabled: Config.options.dock.style !== "hug"
                    buttonIcon: "border_style"
                    text: Translation.tr("Dock border")
                    checked: Config.options.dock.showBorder
                    onCheckedChanged: { Config.options.dock.showBorder = checked }
                }
                ConfigSpinBox {
                    enabled: Config.options.dock.showBorder && Config.options.dock.style !== "hug"
                    icon: "line_weight"
                    text: Translation.tr("Dock border width")
                    value: Config.options.dock.borderWidth
                    from: 1
                    to: 10
                    stepSize: 1
                    onValueChanged: { Config.options.dock.borderWidth = value }
                }
                ColorSelectionArray {
                    enabled: Config.options.dock.showBorder && Config.options.dock.style !== "hug"
                    icon: "format_paint"
                    text: Translation.tr("Dock border color")
                    options: ["layer0Border", "primary", "secondary", "tertiary", "primaryContainer", "secondaryContainer", "tertiaryContainer", "layer1"]
                    currentValue: Config.options.dock.borderColor
                    onSelected: newValue => { Config.options.dock.borderColor = newValue }
                }
            }
        }

        ContentSection {
            icon: "apps"
            shape: MaterialShape.Shape.Clover4Leaf
            title: Translation.tr("Dock icons")
            GroupedList {
                ConfigSwitch {
                    buttonIcon: "preview"
                    text: Translation.tr("Window previews")
                    checked: Config.options.dock.showPreviews
                    onCheckedChanged: { Config.options.dock.showPreviews = checked }
                }
                ConfigSwitch {
                    buttonIcon: "tooltip"
                    text: Translation.tr("App name tooltips")
                    checked: Config.options.dock.showTooltips
                    onCheckedChanged: { Config.options.dock.showTooltips = checked }
                }
                ConfigSwitch {
                    buttonIcon: "swap_vert"
                    text: Translation.tr("Scroll to switch windows")
                    checked: Config.options.dock.scrollToCycleWindows
                    onCheckedChanged: { Config.options.dock.scrollToCycleWindows = checked }
                }
                ConfigSpinBox {
                    icon: "photo_size_select_large"
                    text: Translation.tr("Dock icon size")
                    value: Config.options.dock.iconSize
                    from: 20
                    to: 48
                    stepSize: 1
                    onValueChanged: { Config.options.dock.iconSize = value }
                }
                ConfigSpinBox {
                    icon: "space_bar"
                    text: Translation.tr("Dock icon spacing")
                    value: Config.options.dock.iconSpacing
                    from: 0
                    to: 12
                    stepSize: 1
                    onValueChanged: { Config.options.dock.iconSpacing = value }
                }
            }
        }

        ContentSection {
            icon: "music_note"
            shape: MaterialShape.Shape.Pill
            title: Translation.tr("Dock buttons & media")
            GroupedList {
                ConfigSwitch {
                    buttonIcon: "music_note"
                    text: Translation.tr("Dock media player")
                    checked: Config.options.dock.showMedia
                    onCheckedChanged: { Config.options.dock.showMedia = checked }
                }
                ConfigSwitch {
                    buttonIcon: "keep"
                    text: Translation.tr("Show Pin Button")
                    checked: Config.options.dock.showPinButton
                    onCheckedChanged: { Config.options.dock.showPinButton = checked }
                }
                ConfigSwitch {
                    buttonIcon: "apps"
                    text: Translation.tr("Show Apps Button")
                    checked: Config.options.dock.showAppsButton
                    onCheckedChanged: { Config.options.dock.showAppsButton = checked }
                }
                ConfigSwitch {
                    buttonIcon: "colors"
                    text: Translation.tr("Tint dock icons")
                    checked: Config.options.dock.monochromeIcons
                    onCheckedChanged: { Config.options.dock.monochromeIcons = checked }
                }
            }
        }
    }
}
