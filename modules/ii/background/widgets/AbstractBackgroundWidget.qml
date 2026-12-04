import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets.widgetCanvas

AbstractWidget {
    id: root

    required property string configEntryName
    required property int screenWidth
    required property int screenHeight
    required property int scaledScreenWidth
    required property int scaledScreenHeight
    required property real wallpaperScale

    property Item wallpaperItem: null

    property bool visibleWhenLocked: Config.options.lock.showWidgets
    property var configEntry: Config.options.background.widgets[configEntryName]
    property string placementStrategy: configEntry.placementStrategy
    property real targetX: Math.max(0, Math.min(configEntry.x, scaledScreenWidth - width))
    property real targetY : Math.max(0, Math.min(configEntry.y, scaledScreenHeight - height))
    property real targetZ: configEntry.z
    x: targetX
    y: targetY
    z: targetZ
    visible: opacity > 0
    opacity: (GlobalStates.screenLocked && !visibleWhenLocked) ? 0 : 1
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    scale: (draggable && containsPress) ? 1.05 : 1
    Behavior on scale {
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    draggable: (placementStrategy === "free" || placer !== null) && !Config.options.background.widgetsLocked

    function requestDelete() {
        Config.options.background.widgets[root.configEntryName].enable = false
    }
    function restoreXYBinding() {
        root.x = Qt.binding(() => root.targetX);
        root.y = Qt.binding(() => root.targetY);
        root.z = Qt.binding(() => root.targetZ);
    }

    // An auto-placed widget you drag keeps that spot, remembered for this wallpaper (WidgetPositions);
    // the others are auto-placed around it.
    property bool movedByHand: false
    function commitPosition() {
        if (root.placer && root.placementStrategy !== "free") {
            if (Math.abs(root.x - root.targetX) > 1 || Math.abs(root.y - root.targetY) > 1) {
                root.movedByHand = true;
                root.targetX = root.x;
                root.targetY = root.y;
                root.placer.savePosition(root);
            }
            root.restoreXYBinding();
            return;
        }
        configEntry.x = root.x;
        configEntry.y = root.y;
        configEntry.z = root.z;
        root.targetX = Qt.binding(() => Math.max(0, Math.min(configEntry.x, scaledScreenWidth - width)));
        root.targetY = Qt.binding(() => Math.max(0, Math.min(configEntry.y, scaledScreenHeight - height)));
        root.targetZ = Qt.binding(() => configEntry.z);
        root.restoreXYBinding();
    }

    onReleased: {
        root.commitPosition();
        root.placer?.requestLayout();   // auto-placed widgets make room around where this one was dropped
    }

    // Set by WidgetsLoader: places all auto-placed widgets of a screen together, so they don't overlap.
    property var placer: null
    // size/orientation options this widget has; a change is remembered for the wallpaper (WidgetPositions)
    readonly property var lookKeys: ["sizeMode", "vertical", "expanded", "size"].filter(k => configEntry[k] !== undefined)
    readonly property var look: {
        const o = {};
        for (const k of lookKeys)
            o[k] = configEntry[k];
        return o;
    }
    onLookChanged: placer?.saveLook(root)
    onWidthChanged: if (placementStrategy !== "free") placer?.requestLayout()
    onHeightChanged: if (placementStrategy !== "free") placer?.requestLayout()

    property bool needsColText: false
    property color dominantColor: Appearance.colors.colPrimary
    property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
    property color colText: {
        const onNormalBackground = (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        const adaptiveColor = ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12))
        return onNormalBackground ? Appearance.colors.colOnLayer0 : adaptiveColor;
    }

    property bool wallpaperIsVideo: Config.options.background.wallpaperPath.endsWith(".mp4") || Config.options.background.wallpaperPath.endsWith(".webm") || Config.options.background.wallpaperPath.endsWith(".mkv") || Config.options.background.wallpaperPath.endsWith(".avi") || Config.options.background.wallpaperPath.endsWith(".mov") || Config.options.background.wallpaperPath.endsWith(".gif")
    // the picture the background shows (fitted copy, preview), so placement matches the screen
    readonly property string _shownPath: wallpaperItem?.source ? decodeURIComponent(FileUtils.trimFileProtocol(wallpaperItem.source.toString())) : ""
    property string wallpaperPath: _shownPath || (wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath)
    
    onWallpaperPathChanged: { movedByHand = false; refreshPlacementIfNeeded() }
    onPlacementStrategyChanged: { movedByHand = false; refreshPlacementIfNeeded() }
    Connections {
        target: Config
        function onReadyChanged() { refreshPlacementIfNeeded() }
    }
    function refreshPlacementIfNeeded() {
        if (!Config.ready) return;
        if (root.placementStrategy === "free") {   // back to the spot you dragged it to
            root.targetX = Qt.binding(() => Math.max(0, Math.min(configEntry.x, scaledScreenWidth - width)));
            root.targetY = Qt.binding(() => Math.max(0, Math.min(configEntry.y, scaledScreenHeight - height)));
        }
        if (root.placer) {
            root.placer.requestLayout();
            if (root.placementStrategy !== "free") return;   // the placer sets position and colour
        }
        if (root.placementStrategy === "free" && !root.needsColText) return;
        leastBusyRegionProc.wallpaperPath = root.wallpaperPath;
        leastBusyRegionProc.running = false;
        leastBusyRegionProc.running = true;
    }
    Process {
        id: leastBusyRegionProc
        property string wallpaperPath: root.wallpaperPath
        // TODO: make these less arbitrary
        property int contentWidth: 300
        property int contentHeight: 300
        property int horizontalPadding: 200
        property int verticalPadding: 200
        command: [Quickshell.shellPath("scripts/images/least-busy-region-venv.sh")
            , "--screen-width", Math.round(root.scaledScreenWidth)
            , "--screen-height", Math.round(root.scaledScreenHeight)
            , "--width", contentWidth
            , "--height", contentHeight
            , "--horizontal-padding", horizontalPadding
            , "--vertical-padding", verticalPadding
            , wallpaperPath
            , ...(root.placementStrategy === "mostBusy" ? ["--busiest"] : [])
        ]
        stdout: StdioCollector {
            id: leastBusyRegionOutputCollector
            onStreamFinished: {
                const output = leastBusyRegionOutputCollector.text;
                if (output.length === 0) return;
                const parsedContent = JSON.parse(output);
                if (root.placer && root.placementStrategy !== "free") return;   // started before the placer was set
                root.dominantColor = parsedContent.dominant_color || Appearance.colors.colPrimary;
                if (root.placementStrategy === "free") return;
                root.targetX = parsedContent.center_x * root.wallpaperScale - root.width / 2;
                root.targetY  = parsedContent.center_y * root.wallpaperScale - root.height / 2;
            }
        }
    }
}