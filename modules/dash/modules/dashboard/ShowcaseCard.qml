pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import qs.modules.dash.common
import qs.modules.dash.services
import qs.modules.dash.widgets

Card {
    id: root

    clip: true

    // "custom" = صورة/GIF/فيديو محلي | "live" = بث حي لما تشاهده الآن
    property string mode: "custom"
    property string mediaPath: ""
    property bool muted: true
    property int liveWindowIndex: 0
    property bool includeAllWindows: false

    // أوضاع تحجيم الفيديو/الصورة داخل الكارت:
    // "cover"     = ملء الكارت بالكامل مع القص (يدعم Pan & Zoom)
    // "contain"   = عرض الفيديو/الصورة بالكامل بدون قص (Fit)
    // "fillWidth" = ملء عرض الكارت بالكامل (100% Width) مع إمكانية التحريك الرأسي
    property string fitMode: "cover"

    // إعدادات تأطير الصورة/الفيديو (Framing: Pan & Zoom)
    property real offsetX: 0.5
    property real offsetY: 0.5
    property real zoom: 1.0

    readonly property bool isFramingModified:
        Math.abs(offsetX - 0.5) > 0.005 || Math.abs(offsetY - 0.5) > 0.005 || Math.abs(zoom - 1.0) > 0.01

    readonly property string fitModeLabel: {
        if (fitMode === "contain") return "Fit: Full Frame (No Crop)";
        if (fitMode === "fillWidth") return "Fit: Fill Width";
        return "Fit: Cover (Fill Card)";
    }

    readonly property string fitModeIcon: {
        if (fitMode === "contain") return "arrow_collapse";
        if (fitMode === "fillWidth") return "swap_horizontal";
        return "arrow_expand";
    }

    function cycleFitMode() {
        if (fitMode === "cover") fitMode = "contain";
        else if (fitMode === "contain") fitMode = "fillWidth";
        else fitMode = "cover";

        offsetX = 0.5;
        offsetY = 0.5;
        zoom = 1.0;
        saveState();
    }

    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function resetFraming() {
        offsetX = 0.5;
        offsetY = 0.5;
        zoom = 1.0;
        saveState();
    }

    // تحديد نوع الملف المضاف تلقائياً بناءً على الامتداد
    readonly property string mediaType: {
        if (mediaPath === "") return "none";
        const ext = mediaPath.split(".").pop().toLowerCase();
        if (["mp4", "mkv", "webm", "mov", "avi", "m4v"].includes(ext))
            return "video";
        if (["gif", "webp"].includes(ext))
            return "gif";
        return "image";
    }

    // تشفير المسار بأمان لدعم المسافات والرموز مثل # و %
    readonly property string fileUrl: {
        if (mediaPath === "") return "";
        if (mediaPath.startsWith("file://")) return mediaPath;
        return "file://" + encodeURI(mediaPath).replace(/#/g, "%23");
    }

    // البحث الدقيق عن نوافذ الفيديو أو المتصفحات التي تشغل ميديا حالياً
    readonly property var candidateWindows: {
        const list = Hypr.realToplevels || [];
        if (root.includeAllWindows)
            return list;

        const playerClasses = ["mpv", "vlc", "celluloid", "totem", "obs-studio", "smplayer", "haruna"];
        const browserClasses = ["zen", "firefox", "chrom", "brave", "vivaldi", "edge"];
        const mediaId = (Media.identity || "").toLowerCase();
        const hasActiveMedia = Media.hasPlayer && (Media.playing || Media.title !== "");

        return list.filter(t => {
            const cls = Hypr.classOf(t).toLowerCase();

            if (playerClasses.some(k => cls.includes(k)))
                return true;

            if (hasActiveMedia && browserClasses.some(b => cls.includes(b))) {
                if (mediaId === "") return true;
                return cls.includes(mediaId) || mediaId.includes(cls.split("-")[0]);
            }

            return false;
        });
    }

    readonly property var activeLiveToplevel: {
        if (candidateWindows.length === 0) return null;
        const idx = liveWindowIndex % candidateWindows.length;
        return candidateWindows[idx]?.wayland ?? null;
    }

    readonly property string activeLiveTitle: {
        if (candidateWindows.length === 0) return "No active video window";
        const idx = liveWindowIndex % candidateWindows.length;
        return candidateWindows[idx]?.title || Hypr.classOf(candidateWindows[idx]) || "Live Window";
    }

    // حفظ واسترجاع الإعدادات والمسار ومكان الصورة
    FileView {
        id: stateStore
        path: Quickshell.statePath("dashboard-showcase.json")
        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    function saveState() {
        stateStore.setText(JSON.stringify({
            mode: root.mode,
            mediaPath: root.mediaPath,
            muted: root.muted,
            includeAllWindows: root.includeAllWindows,
            fitMode: root.fitMode,
            offsetX: root.offsetX,
            offsetY: root.offsetY,
            zoom: root.zoom
        }, null, 2));
    }

    function loadState() {
        try {
            const data = JSON.parse(stateStore.text());
            if (data && typeof data === "object") {
                if (data.mode === "custom" || data.mode === "live")
                    root.mode = data.mode;
                if (typeof data.mediaPath === "string")
                    root.mediaPath = data.mediaPath;
                if (typeof data.muted === "boolean")
                    root.muted = data.muted;
                if (typeof data.includeAllWindows === "boolean")
                    root.includeAllWindows = data.includeAllWindows;
                if (["cover", "contain", "fillWidth"].includes(data.fitMode))
                    root.fitMode = data.fitMode;
                if (typeof data.offsetX === "number")
                    root.offsetX = clamp(data.offsetX, 0, 1);
                if (typeof data.offsetY === "number")
                    root.offsetY = clamp(data.offsetY, 0, 1);
                if (typeof data.zoom === "number")
                    root.zoom = clamp(data.zoom, 1.0, 3.0);
            }
        } catch (e) {}
    }

    function setLocalMedia(rawUrl) {
        let clean = String(rawUrl).trim();
        if (clean.startsWith("file://"))
            clean = decodeURIComponent(clean.slice(7));
        if (clean === "") return;
        root.mediaPath = clean;
        root.mode = "custom";
        root.offsetX = 0.5;
        root.offsetY = 0.5;
        root.zoom = 1.0;
        saveState();
    }

    Component.onCompleted: Qt.callLater(loadState)

    // اختيار ملف عبر zenity أو kdialog لتجنب مشاكل layer-shell focus
    Process {
        id: filePickerProc
        command: [
            "bash", "-c",
            "if command -v zenity >/dev/null 2>&1; then " +
            "  zenity --file-selection --title='Select Image, GIF, or Video' --file-filter='Media | *.png *.jpg *.jpeg *.gif *.webp *.mp4 *.mkv *.webm *.mov *.avi'; " +
            "elif command -v kdialog >/dev/null 2>&1; then " +
            "  kdialog --getopenfilename ~ '*.png *.jpg *.jpeg *.gif *.webp *.mp4 *.mkv *.webm *.mov *.avi | Media Files'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const picked = text.trim();
                if (picked !== "")
                    root.setLocalMedia(picked);
                Panels.dashboard = true;
            }
        }
    }

    function openNativePicker() {
        Panels.dashboard = false;
        filePickerProc.running = true;
    }

    // ================= منطقة العرض الرئيسية =================
    ClippingRectangle {
        id: viewport
        anchors.fill: parent
        radius: root.radius
        color: Theme.surfaceLow

        // ---------------- 1. الوضع الشخصي (CUSTOM MEDIA) ----------------
        Item {
            id: customContainer
            anchors.fill: parent
            visible: root.mode === "custom"

            // حساب الأبعاد الحقيقية للميديا لتحديد مساحة الحركة المتاحة
            readonly property real sourceAspect: {
                if (root.mediaType === "image" && staticImg.sourceSize.height > 0)
                    return staticImg.sourceSize.width / staticImg.sourceSize.height;
                if (root.mediaType === "gif" && animImg.sourceSize.height > 0)
                    return animImg.sourceSize.width / animImg.sourceSize.height;
                if (root.mediaType === "video" && videoSurface.sourceRect.height > 0)
                    return videoSurface.sourceRect.width / videoSurface.sourceRect.height;
                return viewport.width / Math.max(1, viewport.height);
            }

            readonly property real viewAspect: viewport.width / Math.max(1, viewport.height)

            // حساب الأبعاد الأساسية حسب fitMode المختار
            readonly property real baseW: {
                if (root.fitMode === "fillWidth")
                    return viewport.width;
                if (root.fitMode === "contain")
                    return sourceAspect > viewAspect ? viewport.width : viewport.height * sourceAspect;
                // "cover"
                return sourceAspect > viewAspect ? viewport.height * sourceAspect : viewport.width;
            }

            readonly property real baseH: {
                if (root.fitMode === "fillWidth")
                    return viewport.width / Math.max(0.01, sourceAspect);
                if (root.fitMode === "contain")
                    return sourceAspect > viewAspect ? viewport.width / Math.max(0.01, sourceAspect) : viewport.height;
                // "cover"
                return sourceAspect > viewAspect ? viewport.height : viewport.width / Math.max(0.01, sourceAspect);
            }

            readonly property real renderedW: baseW * root.zoom
            readonly property real renderedH: baseH * root.zoom

            // مقدار الفائض القابل للتحريك أفقياً ورأسياً
            readonly property real overflowX: Math.max(0, renderedW - viewport.width)
            readonly property real overflowY: Math.max(0, renderedH - viewport.height)

            // الحاوية الفعلية التي تتمركز أو تتحرك حسب offsetX و offsetY
            Item {
                id: mediaFrame
                width: customContainer.renderedW
                height: customContainer.renderedH

                x: customContainer.renderedW <= viewport.width
                    ? (viewport.width - customContainer.renderedW) / 2
                    : -customContainer.overflowX * root.offsetX

                y: customContainer.renderedH <= viewport.height
                    ? (viewport.height - customContainer.renderedH) / 2
                    : -customContainer.overflowY * root.offsetY

                // أ) عرض صورة ثابتة
                Image {
                    id: staticImg
                    anchors.fill: parent
                    visible: root.mediaType === "image"
                    source: root.mediaType === "image" ? root.fileUrl : ""
                    fillMode: Image.Stretch
                    asynchronous: true
                }

                // ب) عرض صورة متحركة GIF / WebP
                AnimatedImage {
                    id: animImg
                    anchors.fill: parent
                    visible: root.mediaType === "gif"
                    source: root.mediaType === "gif" ? root.fileUrl : ""
                    fillMode: Image.Stretch
                    playing: visible && root.shown
                }

                // ج) عرض فيديو محلي MP4 / MKV / WebM
                MediaPlayer {
                    id: videoPlayer
                    source: root.mediaType === "video" ? root.fileUrl : ""
                    loops: MediaPlayer.Infinite
                    audioOutput: AudioOutput {
                        muted: root.muted
                        volume: 0.8
                    }
                    videoOutput: videoSurface

                    onSourceChanged: {
                        if (source.toString() !== "" && root.mode === "custom" && root.shown)
                            play();
                    }
                }

                VideoOutput {
                    id: videoSurface
                    anchors.fill: parent
                    visible: root.mediaType === "video"
                    fillMode: VideoOutput.Stretch
                }
            }

            // التحكم في السحب لتعديل مكان الصورة/الفيديو والتكبير بعجلة الماوس
            MouseArea {
                id: panArea
                anchors.fill: parent
                enabled: root.mode === "custom" && root.mediaType !== "none"
                acceptedButtons: Qt.LeftButton
                cursorShape: (customContainer.overflowX > 1 || customContainer.overflowY > 1)
                    ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                    : Qt.ArrowCursor

                property real startMouseX: 0
                property real startMouseY: 0
                property real startOffX: 0.5
                property real startOffY: 0.5

                onPressed: m => {
                    startMouseX = m.x;
                    startMouseY = m.y;
                    startOffX = root.offsetX;
                    startOffY = root.offsetY;
                }

                onPositionChanged: m => {
                    if (!pressed) return;
                    const dx = m.x - startMouseX;
                    const dy = m.y - startMouseY;

                    if (customContainer.overflowX > 1) {
                        root.offsetX = root.clamp(startOffX - (dx / customContainer.overflowX), 0, 1);
                    }
                    if (customContainer.overflowY > 1) {
                        root.offsetY = root.clamp(startOffY - (dy / customContainer.overflowY), 0, 1);
                    }
                }

                onReleased: root.saveState()

                onWheel: wheel => {
                    const step = wheel.angleDelta.y > 0 ? 0.12 : -0.12;
                    root.zoom = root.clamp(root.zoom + step, 1.0, 3.0);
                    root.saveState();
                }
            }

            Connections {
                target: root
                function onShownChanged() {
                    if (root.mediaType !== "video") return;
                    if (root.shown && root.mode === "custom") videoPlayer.play();
                    else videoPlayer.pause();
                }
                function onModeChanged() {
                    if (root.mediaType !== "video") return;
                    if (root.shown && root.mode === "custom") videoPlayer.play();
                    else videoPlayer.pause();
                }
            }

            // د) واجهة Placeholder عندما لا يوجد ملف محدد بعد
            ColumnLayout {
                anchors.centerIn: parent
                visible: root.mediaType === "none"
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 46
                    height: 46
                    radius: 23
                    color: Theme.alpha(Theme.accent(0), 0.15)

                    Icon {
                        anchors.centerIn: parent
                        icon: "image_multiple"
                        size: 22
                        color: Theme.accent(0)
                    }
                }

                Txt {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Drop Image, GIF, or Video"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Theme.fg
                }

                Txt {
                    Layout.alignment: Qt.AlignHCenter
                    text: "or click + to browse"
                    font.pixelSize: 10
                    color: Theme.fgDim
                }
            }
        }

        // ---------------- 2. وضع المشاهدة الحية (LIVE WATCHING) ----------------
        Item {
            id: liveContainer
            anchors.fill: parent
            visible: root.mode === "live"

            readonly property real winAspect: (liveCapture.sourceSize.height > 0)
                ? (liveCapture.sourceSize.width / liveCapture.sourceSize.height)
                : (viewport.width / Math.max(1, viewport.height))

            readonly property real viewAspect: viewport.width / Math.max(1, viewport.height)

            ScreencopyView {
                id: liveCapture
                visible: root.activeLiveToplevel !== null && root.shown
                captureSource: visible ? root.activeLiveToplevel : null
                live: true
                paintCursor: false

                anchors.centerIn: parent
                width: {
                    if (root.fitMode === "fillWidth")
                        return viewport.width;
                    if (root.fitMode === "contain")
                        return liveContainer.winAspect > liveContainer.viewAspect
                            ? viewport.width
                            : viewport.height * liveContainer.winAspect;
                    // "cover"
                    return liveContainer.winAspect > liveContainer.viewAspect
                        ? viewport.height * liveContainer.winAspect
                        : viewport.width;
                }
                height: {
                    if (root.fitMode === "fillWidth")
                        return viewport.width / Math.max(0.01, liveContainer.winAspect);
                    if (root.fitMode === "contain")
                        return liveContainer.winAspect > liveContainer.viewAspect
                            ? viewport.width / Math.max(0.01, liveContainer.winAspect)
                            : viewport.height;
                    // "cover"
                    return liveContainer.winAspect > liveContainer.viewAspect
                        ? viewport.height
                        : viewport.width / Math.max(0.01, liveContainer.winAspect);
                }
            }

            Item {
                anchors.fill: parent
                visible: root.activeLiveToplevel === null

                Image {
                    anchors.fill: parent
                    source: Media.art
                    fillMode: root.fitMode === "contain" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                    opacity: Media.art !== "" ? 0.55 : 0
                }

                Rectangle {
                    anchors.fill: parent
                    visible: Media.art !== ""
                    color: Theme.alpha(Theme.surfaceLowest, 0.45)
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        icon: "television_play"
                        size: 28
                        color: Theme.accent(4)
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        text: Media.title !== "" ? Media.title : "No active video detected"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Theme.fg
                        Layout.maximumWidth: viewport.width - 32
                        elide: Text.ElideRight
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        visible: Media.artist !== ""
                        text: Media.artist
                        font.pixelSize: 10
                        color: Theme.fgDim
                        Layout.maximumWidth: viewport.width - 32
                        elide: Text.ElideRight
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 28
                visible: root.activeLiveToplevel !== null
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Theme.alpha(Theme.surfaceLowest, 0.85) }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: "#ff5a6a"
                    }

                    Txt {
                        Layout.fillWidth: true
                        text: root.activeLiveTitle
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Theme.fg
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // ---------------- 3. منطقة السحب والإفلات (DRAG & DROP) ----------------
        DropArea {
            id: dropZone
            anchors.fill: parent
            keys: ["text/uri-list"]

            onDropped: drop => {
                if (drop.hasUrls && drop.urls.length > 0) {
                    root.setLocalMedia(drop.urls[0]);
                    drop.acceptProposedAction();
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 6
            radius: root.radius - 4
            visible: dropZone.containsDrag
            color: Theme.alpha(Theme.accent(0), 0.22)
            border.width: 2
            border.color: Theme.accent(0)

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: "download"
                    size: 28
                    color: Theme.accent(0)
                }

                Txt {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Drop to display"
                    font.pixelSize: 13
                    font.weight: Font.Black
                    color: Theme.fg
                }
            }
        }

        // ---------------- 4. شريط التحكم العلوي العائم (Hover Controls) ----------------
        HoverHandler {
            id: cardHover
        }

        Rectangle {
            id: topBar
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            height: 30
            width: controlsRow.implicitWidth + 10
            radius: 15
            color: Theme.alpha(Theme.surfaceLowest, 0.78)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.12)

            opacity: (cardHover.hovered || (root.mode === "custom" && root.mediaType === "none")) ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumAnim { duration: Motion.fast } }

            RowLayout {
                id: controlsRow
                anchors.centerIn: parent
                spacing: 2

                // التبديل بين الوضع الشخصي ووضع المشاهدة الحية
                IconBtn {
                    icon: root.mode === "custom" ? "television_play" : "image"
                    size: 24
                    iconSize: 13
                    tooltip: root.mode === "custom" ? "Switch to Live Watching" : "Switch to Custom Media"
                    accent: Theme.accent(4)
                    active: root.mode === "live"
                    onClicked: {
                        root.mode = (root.mode === "custom" ? "live" : "custom");
                        root.saveState();
                    }
                }

                // زرار التبديل بين Cover / Fit (Contain) / Fill Width
                IconBtn {
                    visible: root.mode === "live" || root.mediaType !== "none"
                    icon: root.fitModeIcon
                    size: 24
                    iconSize: 13
                    tooltip: root.fitModeLabel
                    accent: Theme.accent(1)
                    active: root.fitMode !== "cover"
                    onClicked: root.cycleFitMode()
                }

                // اختيار ملف عبر zenity/kdialog (في الوضع الشخصي)
                IconBtn {
                    visible: root.mode === "custom"
                    icon: "plus"
                    size: 24
                    iconSize: 14
                    tooltip: "Choose Image / GIF / Video"
                    onClicked: root.openNativePicker()
                }

                // زر إعادة ضبط مكان الصورة/الزوم للمنتصف
                IconBtn {
                    visible: root.mode === "custom" && root.mediaType !== "none" && root.isFramingModified
                    icon: "restore"
                    size: 24
                    iconSize: 13
                    tooltip: "Reset position & zoom"
                    accent: Theme.accent(3)
                    onClicked: root.resetFraming()
                }

                // تشغيل/إيقاف الفيديو المحلي
                IconBtn {
                    visible: root.mode === "custom" && root.mediaType === "video"
                    icon: videoPlayer.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
                    size: 24
                    iconSize: 13
                    tooltip: "Play / Pause"
                    onClicked: {
                        if (videoPlayer.playbackState === MediaPlayer.PlayingState)
                            videoPlayer.pause();
                        else
                            videoPlayer.play();
                    }
                }

                // كتم/تشغيل صوت الفيديو المحلي
                IconBtn {
                    visible: root.mode === "custom" && root.mediaType === "video"
                    icon: root.muted ? "volume_off" : "volume_high"
                    size: 24
                    iconSize: 13
                    tooltip: root.muted ? "Unmute" : "Mute"
                    onClicked: {
                        root.muted = !root.muted;
                        root.saveState();
                    }
                }

                // التبديل بين فلتر "فيديو فقط" و "كل النوافذ" (في الوضع الحي)
                IconBtn {
                    visible: root.mode === "live"
                    icon: "apps"
                    size: 24
                    iconSize: 13
                    tooltip: root.includeAllWindows ? "Filter: All Windows" : "Filter: Video Players Only"
                    accent: Theme.accent(2)
                    active: root.includeAllWindows
                    onClicked: {
                        root.includeAllWindows = !root.includeAllWindows;
                        root.liveWindowIndex = 0;
                        root.saveState();
                    }
                }

                // التبديل بين النوافذ المتاحة (في الوضع الحي)
                IconBtn {
                    visible: root.mode === "live" && root.candidateWindows.length > 1
                    icon: "swap_horizontal"
                    size: 24
                    iconSize: 13
                    tooltip: "Switch window (" + ((root.liveWindowIndex % root.candidateWindows.length) + 1) + "/" + root.candidateWindows.length + ")"
                    onClicked: root.liveWindowIndex++
                }
            }
        }
    }
}
