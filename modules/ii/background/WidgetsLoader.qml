pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.media
import qs.modules.ii.background.widgets.images
import qs.modules.ii.background.widgets.resources
import qs.modules.ii.background.widgets.visualizer
import qs.modules.ii.background.widgets.calendar
import qs.modules.ii.background.widgets.worldclock
import qs.modules.ii.background.widgets.usercard
import qs.modules.ii.background.widgets.notes
import qs.modules.ii.background.widgets.todo
import qs.modules.ii.background.widgets.timers
import qs.modules.ii.background.widgets.customtext

Item {
    id: root

    required property var screen
    required property var wallpaperItem
    required property bool wallpaperSafetyTriggered

    readonly property bool onThisScreen: Config.options.background.screenList.length === 0
        || Config.options.background.screenList.includes(root.screen.name)

    // Least/most busy widgets are placed together: biggest first, each in the best spot still free,
    // keeping clear of draggable widgets (least_busy_region.py --layout).
    function requestLayout() {
        layoutTimer.restart();
    }
    Timer {
        id: layoutTimer
        interval: 300
        onTriggered: root._layout()
    }
    // which widgets are on, saved per wallpaper whenever you switch one on or off
    property bool _restoring: false
    function saveEnabled() {
        if (root._restoring || !Config.ready)
            return;
        const on = {};
        for (const m of widgetRepeater.model)
            on[m.key] = !!Config.options.background.widgets[m.key].enable;
        WidgetPositions.setEnabled(WidgetPositions.currentWallpaper, on);
    }
    function saveLook(widget) {
        if (widget.lookKeys.length)
            WidgetPositions.setLook(WidgetPositions.currentWallpaper, widget.configEntryName, widget.look);
    }
    function savePosition(widget) {
        WidgetPositions.set(WidgetPositions.currentWallpaper, root.screen.name, widget.configEntryName, [widget.x, widget.y]);
    }
    Connections {
        target: WidgetPositions
        function onPositionsChanged() { root.requestLayout(); }   // e.g. reset
        function onCurrentWallpaperChanged() { root.requestLayout(); }
    }
    function _layout() {
        const all = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const w = widgetRepeater.itemAt(i)?.item;
            if (w && "placer" in w)
                all.push(w);
        }
        // widgets you had switched on for this wallpaper
        const on = WidgetPositions.getEnabled(WidgetPositions.currentWallpaper) ?? {};
        let toggled = false;
        root._restoring = true;
        for (const key in on) {
            const entry = Config.options.background.widgets[key];
            if (entry && entry.enable !== on[key]) {
                entry.enable = on[key];
                toggled = true;
            }
        }
        root._restoring = false;
        if (toggled) {
            root.requestLayout();
            return;
        }
        // sizes/orientations you picked on this wallpaper; lay out again once the widgets have resized
        let restyled = false;
        for (const w of all) {
            const look = WidgetPositions.getLook(WidgetPositions.currentWallpaper, w.configEntryName) ?? {};
            for (const k of w.lookKeys) {
                if (look[k] !== undefined && w.configEntry[k] !== look[k]) {
                    w.configEntry[k] = look[k];
                    restyled = true;
                }
            }
        }
        if (restyled) {
            root.requestLayout();
            return;
        }
        // spots you dragged widgets to on this wallpaper
        for (const w of all) {
            if (w.placementStrategy === "free")
                continue;
            const xy = WidgetPositions.get(WidgetPositions.currentWallpaper, root.screen.name, w.configEntryName);
            if (xy) {
                w.movedByHand = true;
                w.targetX = Math.max(0, Math.min(xy[0], w.scaledScreenWidth - w.width));
                w.targetY = Math.max(0, Math.min(xy[1], w.scaledScreenHeight - w.height));
            } else if (w.movedByHand) {
                w.movedByHand = false;   // forgotten (reset): auto again
            }
        }
        const auto = all.filter(w => w.placementStrategy !== "free" && !w.movedByHand);
        const path = auto[0]?.wallpaperPath ?? "";
        if (!auto.length || !path)
            return;
        const box = w => [Math.round(w.x), Math.round(w.y), Math.round(w.width), Math.round(w.height)];
        layoutProc.targets = auto;
        layoutProc.command = [Quickshell.shellPath("scripts/images/least-busy-region-venv.sh"), "--layout", path,
            String(Math.round(root.screen.width)), String(Math.round(root.screen.height)),
            JSON.stringify({
                widgets: auto.map(w => ({ w: Math.round(w.width) || 300, h: Math.round(w.height) || 300, busiest: w.placementStrategy === "mostBusy" })),
                avoid: all.filter(w => !auto.includes(w)).map(box)
            })];
        layoutProc.running = false;
        layoutProc.running = true;
    }
    Process {
        id: layoutProc
        property var targets: []
        stdout: StdioCollector {
            onStreamFinished: {
                let res = [];
                try {
                    res = JSON.parse(text);
                } catch (e) {
                    return;
                }
                layoutProc.targets.forEach((w, i) => {
                    const r = res[i];
                    if (!r || !w || w.placementStrategy === "free" || w.movedByHand)
                        return;
                    w.dominantColor = r.dominant_color;
                    w.targetX = r.center_x * w.wallpaperScale - w.width / 2;
                    w.targetY = r.center_y * w.wallpaperScale - w.height / 2;
                });
            }
        }
    }

    Repeater {
        id: widgetRepeater
        model: [
            { key: "visualizer" },
            { key: "customImage" },
            { key: "imageCard" },
            { key: "sticker" },
            { key: "calendar" },
            { key: "weather" },
            { key: "clock", alwaysOnLock: true },
            { key: "notes" },
            { key: "media" },
            { key: "images" },
            { key: "resources" },
            { key: "worldClock" },
            { key: "userCard" },
            { key: "todo" },
            { key: "timers" },
            { key: "customText" },
        ]

        delegate: FadeLoader {
            id: loaderDelegate
            required property var modelData

            property bool enableLoading: true
            readonly property bool widgetEnabled: Config.options.background.widgets[loaderDelegate.modelData.key].enable
            onWidgetEnabledChanged: root.saveEnabled()

            shown: Config.options.background.widgets[loaderDelegate.modelData.key].enable
                && loaderDelegate.enableLoading
                && (loaderDelegate.modelData.alwaysOnLock
                    ? (GlobalStates.screenLocked || root.onThisScreen)
                    : root.onThisScreen)

            sourceComponent: {
                switch (loaderDelegate.modelData.key) {
                    case "visualizer":  return visualizerComp
                    case "customImage": return customImageComp
                    case "imageCard":   return imageCardComp
                    case "sticker":     return stickerComp
                    case "calendar":    return calendarComp
                    case "weather":     return weatherComp
                    case "clock":       return clockComp
                    case "notes":       return notesComp
                    case "media":       return mediaComp
                    case "images":      return imagesComp
                    case "resources":   return resourcesComp
                    case "worldClock":  return worldClockComp
                    case "userCard":    return userCardComp
                    case "todo":        return todoComp
                    case "timers":      return timersComp
                    case "customText":  return customTextComp
                }
                return null
            }

            onItemChanged: {
                if (loaderDelegate.item && "placer" in loaderDelegate.item)
                    loaderDelegate.item.placer = root;
                root.requestLayout();
            }

            onLoaded: {
                if (loaderDelegate.modelData.key === "media" && loaderDelegate.item && loaderDelegate.item.requestReset) {
                    loaderDelegate.item.requestReset.connect(() => {
                        loaderDelegate.enableLoading = false
                        mediaResetTimer.restart()
                    })
                }
            }

            Timer {
                id: mediaResetTimer
                interval: 500
                onTriggered: loaderDelegate.enableLoading = true
            }
        }
    }

    Component {
        id: visualizerComp
        VisualizerWidget {
            showSelectionBorder: false
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            pinnedBottom: true
        }
    }
    Component {
        id: imageCardComp
        ImageCardWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: customImageComp
        CustomImage {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: stickerComp
        StickerWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: calendarComp
        CalendarWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: weatherComp
        WeatherWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: clockComp
        ClockWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperSafetyTriggered: root.wallpaperSafetyTriggered
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: notesComp
        NotesWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: mediaComp
        MediaWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: imagesComp
        ImageConverterWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: resourcesComp
        ResourcesWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: worldClockComp
        WorldClockWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: userCardComp
        UserCardWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: todoComp
        TodoWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: timersComp
        TimerWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: customTextComp
        CustomTextWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
}