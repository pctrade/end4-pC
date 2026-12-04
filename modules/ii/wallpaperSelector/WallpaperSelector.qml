import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool reallyOpen: false
    // loads Kpopping at startup: its shortcuts, and a YouTube wallpaper still playing from before
    readonly property bool ytPlaying: Kpopping.ytPlaying

    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (GlobalStates.wallpaperSelectorOpen) {
                closeAnimTimer.stop();
                root.reallyOpen = true;
            } else {
                closeAnimTimer.restart();
            }
        }
    }

    Timer {
        id: closeAnimTimer
        interval: Appearance.animation.sidebarSlideExit.duration
        onTriggered: root.reallyOpen = false
    }

    Loader {
        id: wallpaperSelectorLoader
        active: root.reallyOpen

        sourceComponent: PanelWindow {
            id: panelWindow
            readonly property var monitor: WM.monitorFor(panelWindow.screen)
            property bool monitorIsFocused: WM.compositor === "hyprland"
                ? (Hyprland.focusedMonitor?.name == monitor?.name)
                : (WM.focusedMonitor?.name == monitor?.name)

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:wallpaperSelector"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            anchors.top: true
            margins {
                top: Kpopping.previewActive ? 0 : (Config?.options.bar.vertical ? Appearance.sizes.hyprlandGapsOut : Appearance.sizes.barHeight + Appearance.sizes.hyprlandGapsOut)
            }

            mask: Region {
                item: Kpopping.previewActive ? previewStrip : content
            }

            // a kpopping preview shrinks the picker to a strip over the bar's middle, so the whole desktop shows
            implicitHeight: Kpopping.previewActive ? Appearance.sizes.barHeight : Appearance.sizes.wallpaperSelectorHeight
            implicitWidth: Kpopping.previewActive ? previewStrip.implicitWidth + 16 : Appearance.sizes.wallpaperSelectorWidth

            Component.onCompleted: {
                GlobalFocusGrab.addDismissable(panelWindow);
                content.slideIn();
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }
            // while previewing, clicking the desktop or switching workspace mustn't close the picker
            Connections {
                target: Kpopping
                function onPreviewActiveChanged() {
                    if (Kpopping.previewActive) {
                        GlobalFocusGrab.removeDismissable(panelWindow);
                        previewStrip.forceActiveFocus();
                    } else {
                        GlobalFocusGrab.addDismissable(panelWindow);
                        content.forceActiveFocus();
                    }
                }
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    GlobalStates.wallpaperSelectorOpen = false;
                }
            }

            WallpaperSelectorContent {
                id: content
                visible: !Kpopping.previewActive
                width: parent.width
                height: parent.height
                x: 0
                y: 0

                function slideIn() {
                    content.y = -content.height;
                    if (WM.compositor === "niri") {
                        Qt.callLater(() => { Qt.callLater(() => { content.y = 0; }); });
                    } else {
                        Qt.callLater(() => { content.y = 0; });
                    }
                }

                Connections {
                    target: GlobalStates
                    function onWallpaperSelectorOpenChanged() {
                        if (!GlobalStates.wallpaperSelectorOpen) {
                            content.y = -content.height;
                        }
                    }
                }

                Behavior on y {
                    NumberAnimation {
                        duration: WM.compositor === "niri"
                            ? Appearance.animation.sidebarSlideEnter.duration
                            : Appearance.animation.sidebarSlideExit.duration
                        easing.type: GlobalStates.wallpaperSelectorOpen
                            ? Appearance.animation.sidebarSlideEnter.type
                            : Appearance.animation.sidebarSlideExit.type
                        easing.bezierCurve: GlobalStates.wallpaperSelectorOpen
                            ? Appearance.animation.sidebarSlideEnter.bezierCurve
                            : Appearance.animation.sidebarSlideExit.bezierCurve
                    }
                }
            }
            // kpopping preview: Fit / Keep (Enter) / Back (Esc), over the bar's middle
            Toolbar {
                id: previewStrip
                visible: Kpopping.previewActive
                anchors.centerIn: parent
                height: Appearance.sizes.barHeight - 4   // as tall as the bar's centre pill it covers
                padding: 2
                focus: Kpopping.previewActive
                // opaque: it covers the bar's centre pill
                colBackground: Qt.rgba(Appearance.m3colors.m3surfaceContainer.r, Appearance.m3colors.m3surfaceContainer.g, Appearance.m3colors.m3surfaceContainer.b, 1)
                outerShadow: true
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) Kpopping.discardPreview();
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) Kpopping.savePreview();
                    else return;
                    event.accepted = true;
                }
                StyledText {
                    Layout.leftMargin: 12
                    Layout.maximumWidth: 360
                    elide: Text.ElideRight
                    text: Kpopping.previewPending ? Translation.tr("Downloading…")
                        : Translation.tr("Preview") + " · " + (Kpopping.previewPhoto ? Kpopping.previewPhoto.width + "×" + Kpopping.previewPhoto.height + " · " + Kpopping.previewPhoto.title : "")
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                IconToolbarButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    enabled: !Kpopping.previewPending
                    text: "aspect_ratio"
                    onClicked: WallpaperFit.next()
                    StyledToolTip { text: Translation.tr("Fit: Fill, Fit, Center, Stretch (Super+Alt+F)") }
                }
                IconToolbarButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    enabled: !Kpopping.previewPending
                    text: "check"
                    onClicked: Kpopping.savePreview()
                    StyledToolTip { text: Translation.tr("Keep: save and set as wallpaper (Enter)") }
                }
                IconToolbarButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    text: "close"
                    onClicked: Kpopping.discardPreview()
                    StyledToolTip { text: Translation.tr("Back to your wallpaper and the picker (Esc)") }
                }
            }
        }
    }

    function toggleWallpaperSelector() {
        if (Config.options.wallpaperSelector.useSystemFileDialog) {
            Wallpapers.openFallbackPicker(Appearance.m3colors.darkmode);
            return;
        }
        GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen
    }

    IpcHandler {
        target: "wallpaperSelector"

        function toggle(): void {
            root.toggleWallpaperSelector();
        }

        function random(): void {
            Wallpapers.randomFromCurrentFolder();
        }
    }

    CompositorGlobalShortcut {
        name: "wallpaperSelectorToggle"
        description: "Toggle wallpaper selector"
        onPressed: {
            root.toggleWallpaperSelector();
        }
    }

    CompositorGlobalShortcut {
        name: "wallpaperSelectorRandom"
        description: "Select random wallpaper in current folder"
        onPressed: {
            Wallpapers.randomFromCurrentFolder();
        }
    }
}