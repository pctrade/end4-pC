import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.wallpaper
import qs.services as Services

// The swatch-deck wallpaper picker, in-process with the rest of the shell:
//
//   qs -c end4-pC ipc call wallpaper toggle|wallhaven|set <file>|current
//
// It replaced the separate `qs -c wallpaperpicker` process (its own QML
// engine, its own memory) with the same picker loaded here on demand and
// unloaded once closed. Applying a wallpaper goes through the shell's own
// services/Wallpapers.qml, so the background, theme and lock screen stay in
// sync (see services/WallpaperEngine.qml).
Scope {
    id: root

    // Tracked by hand: while the window is unmapped the picker reads as
    // invisible, so its own `visible` can't say whether it should show.
    property bool pickerOpen: false

    function openPicker() {
        if (!pickerLoader.active)
            pickerLoader.active = true;
        pickerOpen = true;
        pickerLoader.item.open();
    }

    PanelWindow {
        id: window

        visible: root.pickerOpen

        WlrLayershell.namespace: "quickshell:wallpaperPicker"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Loader {
            id: pickerLoader
            anchors.fill: parent
            active: false
            focus: true
            sourceComponent: Wallpaper {}
        }
    }

    Connections {
        target: pickerLoader.item
        // Closed (once its close animation is over): unmap, and unload soon
        // after so its pictures don't stay in memory.
        function onVisibleChanged() {
            if (!root.pickerOpen || pickerLoader.item.visible)
                return;
            root.pickerOpen = false;
            unloadTimer.start();
        }
    }

    Timer {
        id: unloadTimer
        interval: 600
        // unless it was opened again in the meantime
        onTriggered: if (!root.pickerOpen) pickerLoader.active = false
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            const picker = pickerLoader.item;
            if (!root.pickerOpen || picker.closing)
                root.openPicker();
            else
                picker.close();
        }

        function wallhaven(): void {
            root.openPicker();
            pickerLoader.item.setMode("wallhaven");
        }

        function set(path: string): void {
            Services.WallpaperEngine.set(path);
        }

        function current(): string {
            return Services.WallpaperEngine.current;
        }
    }
}
