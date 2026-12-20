pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import qs.services
import qs.colors
import qs.components
import qs.modules.lock
import qs.settings

// Wallpaper picker (SUPER+H, `qs -c end4-pC ipc call wallpaper toggle|wallhaven`): a
// deck of swatch cards.
//
// Every wallpaper is a paint-chip card (SwatchCard) dressed in the colour
// scheme it would give the desktop, read with matugen as a dry run
// (services/WallpaperSwatches): the card is the scheme's surface, its text
// the on-surface, its strip of chips the roles with their hex codes. The
// cards are held fanned out like a hand along the foot of the screen;
// behind them the whole screen previews the card in front at full size,
// and the picker's own accents take on its colours, so browsing is trying
// each wallpaper on.
//
// Sources: Local (the wallpaper folder), Favourites (the hearted ones) and
// Wallhaven (search results fetched page by page as you reach the end;
// setting one downloads it first; their cards wear the colours Wallhaven
// reports for the image). Local cards sort by name, by colour (round the
// hue wheel: the deck becomes a spectrum) or newest first. The ribbon under
// the header is the whole deck in colour: hover for a glimpse, click or
// drag to go there. The gear opens the settings: the wallpaper folder
// (~/Pictures/wallpapers by default) and a Wallhaven API key.
//
// The live preview (the play button, or V; kept in the picker's settings) plays
// videos and animated GIF/WebP wallpapers in the preview and in the card
// in front, instead of a still of them.
//
// Choosing a card: it leaves the hand for the middle of the screen while
// the rest of the hand is put away, lights up as it's set, then its
// picture grows into the wallpaper and the picker goes, over the
// wallpaper itself. A Wallhaven result waits in the middle while it
// downloads (Esc sends it back to the deck). With that turned off in the
// settings (wallpaperAnimateChoice), a card is set straight away and the
// deck stays open for more browsing.
//
// Keys: ←→ browse, Home/End, PgUp/PgDn, R a random card, Enter set, F
// favourite, S sort, Space peek (hold, or tap to keep: the deck steps aside
// for a clear look), V live preview, Tab next source, / search (Wallhaven),
// Esc close.
// Mouse: wheel or drag anywhere to browse, click a card to bring it to the
// front, click the front card (or double-click any) to set it, click the
// picture itself to peek.
//
// Loaded per opening (WallpaperPicker.qml's pickerLoader) and destroyed once
// closed, so its pictures don't stay in memory. Every opening starts on
// the wallpaper on screen, in Local, with a blank Wallhaven search; the
// sort order is kept for the session.
Item {
    id: window

    readonly property string srcDir: "file://" + WallpaperEngine.dir
    property bool settingsOpen: false

    // ── What's in the deck ───────────────────────────────────────────────
    // Source: "local", "favorites", "wallhaven" or "collections".
    property string mode: "local"
    readonly property var modes: ["local", "favorites", "wallhaven", "collections"]
    readonly property bool favoritesOnly: mode === "favorites"
    readonly property bool online: mode === "wallhaven"
    // Your own Wallhaven collections (found with the API key and username).
    readonly property bool collectionMode: mode === "collections"
    // Either Wallhaven source: results come from the web.
    readonly property bool remote: online || collectionMode
    readonly property string sort: WallpaperSwatches.sort
    readonly property var sorts: ["name", "colour", "newest"]

    // Every local wallpaper as listed: [{ fileName, fileUrl, modified, size,
    // video }] (a video's picture is a frame of it: pictureOf()).
    property var allWallpapers: []
    // ...in the chosen order (set by resort(): the colour sort waits for
    // the colours rather than reshuffling as each one is read).
    property var sortedWallpapers: []
    readonly property var displayedWallpapers: {
        if (remote) {
            return Wallhaven.onlineWallpapers.map(w => {
                // Already downloaded: its local file is sharper and instant.
                const savePath = Wallhaven.savePathFor(w);
                const saved = localNames[savePath.split("/").pop()] === true;
                const localUrl = saved ? "file://" + savePath : "";
                // Downloaded at full resolution already: that file is the
                // preview (and the full picture), no network involved.
                const cached = Wallhaven.cachedFullUrl(w);
                return {
                    fileName: w.id,
                    fileUrl: w.thumbUrl,
                    previewUrl: saved ? localUrl : (cached || w.thumbUrl),
                    fullUrl: saved ? localUrl : (cached || w.fullUrl),
                    resolution: w.resolution,
                    colors: w.colors ?? [],
                    favorites: w.favorites ?? 0,
                    fileSize: w.fileSize ?? 0,
                    item: w
                };
            });
        }
        if (!favoritesOnly)
            return sortedWallpapers;
        const favs = WallpaperFavorites.favorites;
        return sortedWallpapers.filter(w => favs.indexOf(w.fileName) >= 0);
    }
    // Local file names, for "already saved" checks on Wallhaven results.
    readonly property var localNames: {
        const set = {};
        for (const w of allWallpapers)
            set[w.fileName] = true;
        return set;
    }
    // The last Wallhaven result a download was started for (for "retry").
    property string lastDownload: ""

    readonly property int count: displayedWallpapers.length
    property int currentIndex: -1
    readonly property var currentEntry: currentIndex >= 0 && currentIndex < count ? displayedWallpapers[currentIndex] : null
    readonly property string currentName: currentEntry ? currentEntry.fileName : ""
    readonly property string activeName: WallpaperEngine.current.split("/").pop()
    // The card in front, kept across re-sorts and filtering.
    property string frontName: ""
    property bool modeChanging: false

    // ── The hand ─────────────────────────────────────────────────────────
    // Design pixels scale with the screen (1920×1200 is 1).
    readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1200))
    // The deck's position: the index in front, fractional while it moves.
    property real pos: 0
    // Cards shown on each side of the one in front, and the slots that
    // show them (two spare: a slot changes card only out of sight).
    readonly property int side: 7
    readonly property int slots: 2 * side + 3
    readonly property real cardW: 212 * u
    readonly property real cardH: gauge.implicitHeight
    // The cards turn round a pivot far below the screen, like a hand.
    readonly property real pivotX: width / 2
    readonly property real pivotY: height + 1650 * u
    readonly property real handR: pivotY - (height - 196 * u)
    readonly property real lift: 66 * u
    readonly property real frontScale: 1.22
    // Angles between the front card and its neighbours, and the rest.
    readonly property real step1: 204 * u / handR
    readonly property real stepN: 132 * u / handR
    // Top of the card in front, at rest.
    readonly property real frontTop: pivotY - handR - lift - cardH * frontScale / 2

    // ── Choreography, 0..1 ───────────────────────────────────────────────
    property real shown: 0
    // The cards being dealt (they rise from below, the middle first).
    property real deal: 0
    readonly property bool closing: closeAnim.running
    // Peeking: the deck steps aside for a clear view of the wallpaper.
    property bool peekHeld: false
    property bool peekKept: false
    property real peekPressedAt: 0
    property real peek: peekHeld || peekKept ? 1 : 0

    Behavior on peek {
        NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
    }

    // ── The live preview ─────────────────────────────────────────────────
    readonly property bool live: SettingsConfig.wallpaperLivePreview
    // Anything in the folder that moves (the toggle shows only then).
    readonly property bool hasMotion: allWallpapers.some(w => w.video || w.animated)

    // ── Choosing (see the top) ───────────────────────────────────────────
    // The entry being chosen, null the rest of the time.
    property var chosen: null
    readonly property bool choosing: chosen !== null
    // In the middle, waiting for its download.
    property bool awaiting: false
    // In the middle, waiting for its video to be drawn under it (a video
    // is set only once the card is there: a player starting up stalls the
    // shell for a moment, which would show as a jolt on the way).
    property bool settling: false
    // Its wallpaper is set (the card wears the "current" tag from then).
    property bool chosenSet: false
    // It was playing in the preview when it was chosen, so its picture is
    // that video.
    property bool chosenLive: false
    // The picker steps back (0..1) and the screen dims behind the card.
    property real hush: 0
    property real spot: 0
    // The card's size in the middle of the screen.
    readonly property real midScale: Math.max(1.4, Math.min(2.4, 0.5 * height / Math.max(1, cardH)))

    // ── Helpers ──────────────────────────────────────────────────────────
    // File name a Wallhaven result is saved under ("" for local entries).
    function savedName(entry) {
        return entry && entry.item ? Wallhaven.savePathFor(entry.item).split("/").pop() : "";
    }

    function isSaved(entry) {
        return !!entry && (!entry.item || localNames[savedName(entry)] === true);
    }

    function isActive(entry) {
        return !!entry && activeName === (entry.item ? savedName(entry) : entry.fileName);
    }

    function baseName(name) {
        const dot = name.lastIndexOf(".");
        return dot > 0 ? name.substring(0, dot) : name;
    }

    function bytes(n) {
        return n >= 1048576 ? (n / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(n / 1024)) + " KB";
    }

    function compact(n) {
        return n >= 1000 ? (n / 1000).toFixed(n >= 10000 ? 0 : 1) + "k" : String(n);
    }

    // The line under a card's name.
    function metaOf(entry) {
        if (!entry)
            return "";
        if (entry.item)
            return entry.resolution + "  ·  ♥ " + compact(entry.favorites) + (entry.fileSize ? "  ·  " + bytes(entry.fileSize) : "");
        const parts = [];
        const dot = entry.fileName.lastIndexOf(".");
        if (dot > 0)
            parts.push(entry.fileName.substring(dot + 1).toUpperCase());
        const e = WallpaperSwatches.entry(entry.fileName);
        if (e && e.w > 0)
            parts.push(e.w + " × " + e.h);
        if (entry.size > 0)
            parts.push(bytes(entry.size));
        return parts.join("  ·  ");
    }

    // The colours a card stands for: its scheme, or Wallhaven's for it.
    function schemeOf(entry) {
        return entry && !entry.item ? WallpaperSwatches.scheme(entry.fileName) : null;
    }

    // The picture a card and the preview show: a video's grabbed frame (once
    // the swatch worker has it), the file itself for anything else.
    function pictureOf(entry) {
        if (!entry)
            return "";
        if (!entry.video)
            return entry.previewUrl || entry.fileUrl;
        const e = WallpaperSwatches.entry(entry.fileName);
        return e && e.f ? "file://" + e.f : "";
    }

    // Full-resolution preloads for the card in front and the two on each
    // side of it: by the time the deck reaches them, they're cached and
    // the preview is sharp at once. Cards already saved or cached are
    // skipped (their fullUrl is a local file).
    function preloadAroundCurrent() {
        if (!remote || !SettingsConfig.wallhavenPreviewFull)
            return;
        const around = [];
        for (const d of [1, -1, 2, -2]) {
            const n = displayedWallpapers[currentIndex + d];
            if (n && n.item && !String(n.fullUrl).startsWith("file:"))
                around.push(n.item);
        }
        const cur = currentEntry;
        Wallhaven.preloadAround(cur && cur.item && !String(cur.fullUrl).startsWith("file:") ? cur.item : null, around);
    }

    // What the live preview plays for a card: the file, when it moves.
    function motionOf(entry) {
        return entry && !entry.item && (entry.video || entry.animated) ? entry.fileUrl : "";
    }

    function swatchOf(entry) {
        if (!entry)
            return "";
        if (entry.item)
            return entry.colors && entry.colors.length > 0 ? String(WallpaperSwatches.dressFrom(entry.colors).accent) : "";
        return WallpaperSwatches.swatch(entry.fileName);
    }

    // ── The list ─────────────────────────────────────────────────────────
    function rebuildList() {
        const arr = [];
        for (let i = 0; i < folderModel.count; i++) {
            arr.push({
                fileName: folderModel.get(i, "fileName"),
                fileUrl: String(folderModel.get(i, "fileUrl")),
                modified: folderModel.get(i, "fileModified"),
                size: folderModel.get(i, "fileSize"),
                video: WallpaperEngine.kind(folderModel.get(i, "fileName")) === "video",
                animated: WallpaperEngine.kind(folderModel.get(i, "fileName")) === "animated"
            });
        }
        allWallpapers = arr;
        resort();
        // Colours for the cards near the wallpaper on screen first.
        const at = Math.max(0, arr.findIndex(w => w.fileName === activeName));
        WallpaperSwatches.ensure(arr.map((w, i) => ({ w, d: Math.abs(i - at) })).sort((a, b) => a.d - b.d).map(x => x.w));
    }

    function resort() {
        const list = allWallpapers.map((w, i) => ({ w, i }));
        if (sort === "newest") {
            list.sort((a, b) => (b.w.modified - a.w.modified) || (a.i - b.i));
        } else if (sort === "colour") {
            const key = {};
            for (const x of list)
                key[x.w.fileName] = WallpaperSwatches.hueKey(x.w.fileName);
            list.sort((a, b) => (key[a.w.fileName] - key[b.w.fileName]) || (a.i - b.i));
        }
        sortedWallpapers = list.map(x => x.w);
    }

    function setSort(s) {
        if (s === sort)
            return;
        WallpaperSwatches.sort = s;
        reshuffle(resort);
    }

    function setMode(m) {
        if (m === mode)
            return;
        reshuffle(() => {
            modeChanging = true;
            mode = m;
            if (m === "wallhaven")
                Wallhaven.openSearch();
            else if (m === "collections")
                Wallhaven.openCollections();
            Qt.callLater(refocus);
        });
    }

    // After the list changes: a new source (or a first list) starts on the
    // wallpaper on screen, or its first card; otherwise the card in front
    // stays in front wherever it went (or, gone, its place does).
    function refocus() {
        const list = displayedWallpapers;
        let i = -1;
        if (modeChanging || frontName === "") {
            modeChanging = false;
            i = remote ? -1 : list.findIndex(w => w.fileName === activeName);
        } else {
            i = list.findIndex(w => w.fileName === frontName);
            if (i < 0)
                i = Math.min(currentIndex, list.length - 1);
        }
        if (i < 0)
            i = list.length > 0 ? 0 : -1;
        if (i !== currentIndex || Math.abs(pos - Math.max(0, i)) > 0.001)
            place(i);
        frontName = i >= 0 ? list[i].fileName : "";
    }

    // ── Moving through the deck ──────────────────────────────────────────
    // Straight to a card, no travel.
    function place(i) {
        posAnim.stop();
        currentIndex = i;
        pos = Math.max(0, i);
    }

    // To a card, the deck turning; a long way is cut short.
    function go(i) {
        if (count === 0 || choosing)
            return;
        i = Math.max(0, Math.min(count - 1, i));
        currentIndex = i;
        posAnim.stop();
        if (Math.abs(i - pos) > side + 2)
            pos = i - Math.sign(i - pos) * 3;
        posAnim.to = i;
        posAnim.start();
    }

    function step(d) {
        go(currentIndex < 0 ? 0 : currentIndex + d);
    }

    function random() {
        if (count > 1)
            go((currentIndex + 1 + Math.floor(Math.random() * (count - 1))) % count);
    }

    // A new source or order: the hand is put away, `change` made out of
    // sight, and the new hand dealt.
    function reshuffle(change) {
        if (shuffleAnim.running && shuffleAnim.change) {
            const pending = shuffleAnim.change;
            shuffleAnim.change = null;
            pending();
        }
        if (!visible || closing || openAnim.running || choosing) {
            change();
            return;
        }
        shuffleAnim.change = change;
        shuffleAnim.restart();
    }

    // ── Acting on the card in front ──────────────────────────────────────
    // Sets it, and the card is chosen (see the top), or with that turned
    // off it's just set and the picker stays open. A Wallhaven result is
    // downloaded first (once; a saved one is set from disk).
    function pickCurrent() {
        const e = currentEntry;
        if (!e || isActive(e) || choosing || closing)
            return;
        const downloading = Wallhaven.downloadingWallpaperId;
        // Another one is downloading.
        if (e.item && !isSaved(e) && downloading !== "" && downloading !== e.fileName)
            return;
        // Chosen first: the wallpaper under it then changes without its
        // transition (see WallpaperEngine.pickerCovers). A video waits till
        // the card's in the middle (arrived()).
        const animate = SettingsConfig.wallpaperAnimateChoice;
        if (animate)
            choose(e);
        if (!e.item) {
            if (!animate || !e.video)
                WallpaperEngine.set(e.fileUrl);
        } else if (isSaved(e)) {
            WallpaperEngine.set(Wallhaven.savePathFor(e.item));
        } else if (downloading === "") {
            lastDownload = e.fileName;
            Wallhaven.downloadAndSetWallpaper(e.item);
        }
    }

    // The wallpaper on screen is this entry's (read from the engine, not
    // activeName, which may lag inside the engine's change handlers).
    function isSet(entry) {
        const name = WallpaperEngine.current.split("/").pop();
        return !!entry && name === (entry.item ? savedName(entry) : entry.fileName);
    }

    // The slot holding an entry, if it's in the hand.
    function slotOf(entry) {
        for (let i = 0; i < hand.count; i++) {
            const s = hand.itemAt(i);
            if (s && s.live && s.entry && s.entry.fileName === entry.fileName)
                return s;
        }
        return null;
    }

    // The card in front's place, the hand dealt.
    function frontPlace() {
        return {
            x: pivotX - cardW / 2,
            y: pivotY - handR - lift - cardH / 2 + peek * (cardH * 1.25 + 120 * u),
            rotation: 0,
            scale: frontScale
        };
    }

    // The card goes from the hand to the middle of the screen.
    function choose(e) {
        posAnim.stop();
        if (shuffleAnim.running) {
            const change = shuffleAnim.change;
            shuffleAnim.change = null;
            shuffleAnim.stop();
            if (change)
                change();
        }
        openAnim.stop();
        backdropTimer.stop();
        motionTimer.stop();
        const from = slotOf(e) ?? frontPlace();
        flight.x = from.x;
        flight.y = from.y;
        flight.rotation = from.rotation;
        flight.scale = from.scale;
        flight.glow = 0;
        flight.ring = 0;
        flight.pulse = 0;
        flight.shine = -1;
        flight.fade = 0;
        flight.bloom = 0;
        chosenLive = backdrop.playing !== "" && backdrop.playing === motionOf(e) && backdrop.motionShown > 0.99;
        // Nothing new starts playing behind it (and nothing's unloaded
        // while it moves: that's left to the picker's end).
        if (!chosenLive)
            backdrop.motionPaused = true;
        // The preview shows it (a double-click picks before it has): the
        // cached or saved full file when there is one, otherwise the
        // thumbnail while the file being set downloads — the same picture
        // is never fetched twice for the preview.
        const picture = pictureOf(e) || e.fullUrl;
        if (picture)
            backdrop.show(picture, picture === e.fullUrl && !!e.fullUrl);
        // Keys to the picker, not a field left focused.
        if (settingsOpen)
            setSettingsOpen(false);
        else
            keys.forceActiveFocus();
        chosenSet = false;
        awaiting = false;
        settling = false;
        chosen = e;
        riseAnim.restart();
    }

    // In the middle: on to the wallpaper, or wait for the download, or
    // set a video and wait for it to be drawn.
    function arrived() {
        if (!chosen.item && chosen.video && !isSet(chosen)) {
            settling = true;
            settleTimer.start();
            WallpaperEngine.set(chosen.fileUrl);
            if (WallpaperEngine.external)
                settled();
        } else if (isSet(chosen)) {
            bloomAnim.restart();
        } else {
            awaiting = true;
        }
    }

    function settled() {
        if (!settling)
            return;
        settling = false;
        settleTimer.stop();
        bloomAnim.restart();
    }

    // The picture fills the screen: the picker goes once the wallpaper
    // itself is drawn under it (another program's, it can't tell: at once).
    function bloomed() {
        spot = 0;
        if (WallpaperEngine.external || WallpaperEngine.drawn === WallpaperEngine.current)
            close();
        else
            revealTimer.start();
    }

    // Back into the hand (its download failed, or Esc while it waited).
    function returnCard() {
        if (!choosing || backAnim.running)
            return;
        riseAnim.stop();
        bloomAnim.stop();
        awaiting = false;
        settling = false;
        place(currentIndex);
        const to = frontPlace();
        backAnim.toX = to.x;
        backAnim.toY = to.y;
        backAnim.toScale = to.scale;
        backAnim.restart();
    }

    function resetChoice() {
        riseAnim.stop();
        bloomAnim.stop();
        backAnim.stop();
        revealTimer.stop();
        chosen = null;
        awaiting = false;
        settling = false;
        settleTimer.stop();
        chosenSet = false;
        chosenLive = false;
        hush = 0;
        spot = 0;
        flight.bloom = 0;
    }

    function toggleFavorite(name) {
        if (name && !remote)
            WallpaperFavorites.toggle(name);
    }

    function togglePeek() {
        peekKept = !peekKept;
    }

    function setSettingsOpen(on) {
        settingsOpen = on;
        if (on)
            settingsCard.reset();
        else
            keys.forceActiveFocus();
    }

    // ── Opening and closing ──────────────────────────────────────────────
    function open() {
        if (visible) {
            // Reopened while the close animation plays.
            closeAnim.stop();
            hideTimer.stop();
            if (choosing) {
                resetChoice();
                place(currentIndex);
            }
            openAnim.restart();
        } else {
            visible = true;
        }
    }

    function close() {
        openAnim.stop();
        backdropTimer.stop();
        hideTimer.stop();
        closeAnim.restart();
    }

    anchors.fill: parent
    visible: false
    focus: true

    // Being destroyed (resetSearch() then empties the Wallhaven list).
    property bool dying: false

    Component.onDestruction: {
        dying = true;
        Wallhaven.resetSearch();
        if (WallpaperEngine.pickerCovers === Screen.name)
            WallpaperEngine.pickerCovers = "";
    }

    onVisibleChanged: {
        if (!visible)
            return;
        resetChoice();
        peekKept = false;
        peekHeld = false;
        settingsOpen = false;
        place(displayedWallpapers.findIndex(w => w.fileName === activeName));
        if (currentIndex < 0 && count > 0)
            place(0);
        // The thumbnail (or the saved copy) right away: opening the picker
        // must not start a full-resolution download.
        backdrop.show(currentEntry ? pictureOf(currentEntry) : "", true);
        backdropTimer.restart();
        preloadAroundCurrent();
        backdrop.motion = "";
        backdrop.motionPaused = false;
        motionTimer.restart();
        keys.forceActiveFocus();
        closeAnim.stop();
        openAnim.restart();
    }
    // The card in front is whatever the deck moves to, never what a new
    // list happens to put at its index (read from the list: currentEntry
    // may not have caught up yet).
    onCurrentIndexChanged: {
        const e = displayedWallpapers[currentIndex];
        frontName = e ? e.fileName : "";
    }
    onDisplayedWallpapersChanged: {
        if (!dying)
            Qt.callLater(refocus);
    }
    onLiveChanged: {
        if (choosing)
            return;
        backdrop.motion = live ? motionOf(currentEntry) : "";
        backdrop.motionPaused = false;
    }
    onChoosingChanged: {
        if (choosing)
            WallpaperEngine.pickerCovers = Screen.name;
        else if (WallpaperEngine.pickerCovers === Screen.name)
            WallpaperEngine.pickerCovers = "";
    }
    onCurrentEntryChanged: {
        // A chosen card keeps the preview as it is.
        if (choosing)
            return;
        // The picture behind waits for the deck to slow down, and the
        // live preview for it to stop (the one playing pauses and fades
        // meanwhile, unless it's this card's).
        backdropTimer.restart();
        backdrop.motionPaused = backdrop.playing !== motionOf(currentEntry);
        motionTimer.restart();
        // Sharp pictures on the way: this card first, then its neighbours
        // (a no-op for ones already cached or saved).
        preloadAroundCurrent();
        // The next page of results as the end comes into view.
        if (remote && currentIndex >= count - 8)
            Wallhaven.fetchNextPage();
        // Colours for the cards in hand first.
        if (!remote && WallpaperSwatches.scanning) {
            const names = [];
            for (let d = 0; d <= side; d++) {
                for (const i of d === 0 ? [currentIndex] : [currentIndex - d, currentIndex + d]) {
                    const e = displayedWallpapers[i];
                    if (e && !WallpaperSwatches.entry(e.fileName))
                        names.push(e.fileName);
                }
            }
            WallpaperSwatches.prioritize(names);
        }
    }

    Connections {
        target: WallpaperEngine

        // A chosen Wallhaven result, downloaded and set.
        function onCurrentChanged() {
            if (window.awaiting && window.isSet(window.chosen)) {
                window.awaiting = false;
                bloomAnim.restart();
            }
        }

        // The wallpaper drawn under a chosen card: on with it (a video's,
        // set as the card arrived), or time to go (once it has grown into
        // the picture).
        function onDrawnChanged() {
            if (WallpaperEngine.drawn !== WallpaperEngine.current)
                return;
            if (window.settling) {
                window.settled();
            } else if (revealTimer.running) {
                revealTimer.stop();
                window.close();
            }
        }
    }

    Connections {
        target: Wallhaven

        // The account's collections arrived: the first one goes in the deck.
        function onCollectionsChanged() {
            if (window.collectionMode && Wallhaven.collections.length > 0 && Wallhaven.listSource !== "collection")
                Wallhaven.openCollection(Wallhaven.collections[0].id, Wallhaven.collections[0].label);
        }

        // A chosen Wallhaven result whose download failed goes back.
        function onDownloadingWallpaperIdChanged() {
            if (window.choosing && Wallhaven.downloadingWallpaperId === "" && Wallhaven.downloadError !== "")
                window.returnCard();
        }
    }

    Connections {
        target: WallpaperSwatches

        // A video's frame, once it's grabbed.
        function onRevisionChanged() {
            if (!window.choosing && window.currentEntry && window.currentEntry.video && backdrop.wanted !== window.pictureOf(window.currentEntry))
                backdropTimer.restart();
        }

        // The colour sort, once every colour is in.
        function onScanFinished() {
            if (window.sort === "colour")
                window.reshuffle(window.resort);
        }
    }

    // The deck turning.
    NumberAnimation {
        id: posAnim
        target: window
        property: "pos"
        duration: 380
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: shuffleAnim

        property var change: null

        NumberAnimation { target: window; property: "deal"; to: 0.1; duration: 170; easing.type: Easing.InQuad }
        ScriptAction {
            script: {
                const c = shuffleAnim.change;
                shuffleAnim.change = null;
                if (c)
                    c();
            }
        }
        NumberAnimation { target: window; property: "deal"; to: 1; duration: 560; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: window; property: "shown"; to: 1; duration: 380; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "deal"; to: 1; duration: 760; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: closeAnim
        // The hand is put away and drops below the screen, the picture leans
        // in and fades back to the desktop: the open, played backwards.
        NumberAnimation { target: window; property: "deal"; to: 0; duration: 360; easing.type: Easing.OutCubic }
        // Fades from the first frame (a late fade reads as a snap at the
        // end), and reaches zero before the window is unmapped.
        NumberAnimation { target: window; property: "shown"; to: 0; duration: 460; easing.type: Easing.InOutSine }
        NumberAnimation { target: window; property: "hush"; to: 0; duration: 300; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "spot"; to: 0; duration: 300; easing.type: Easing.OutCubic }
        onFinished: hideTimer.restart()
    }

    // The window stays mapped for a moment on the fully faded frame, so
    // the compositor never tears the last picture away as it unmaps.
    Timer {
        id: hideTimer
        interval: 120
        onTriggered: window.visible = false
    }

    // ── Choosing, in three moves ─────────────────────────────────────────
    // 1. Slowly out of the hand to the middle of the screen, upright and
    // larger, while the rest of the hand is put away and the picker
    // steps back.
    ParallelAnimation {
        id: riseAnim
        // (Picked as the picker opened: it finishes opening.)
        NumberAnimation { target: window; property: "shown"; to: 1; duration: 300; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "deal"; to: 0; duration: 560; easing.type: Easing.InCubic }
        NumberAnimation { target: window; property: "hush"; to: 1; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "spot"; to: 1; duration: 1000; easing.type: Easing.InOutQuad }
        NumberAnimation { target: flight; property: "x"; to: window.width / 2 - window.cardW / 2; duration: 1250; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "y"; to: window.height / 2 - window.cardH / 2; duration: 1250; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "rotation"; to: 0; duration: 900; easing.type: Easing.OutCubic }
        NumberAnimation { target: flight; property: "scale"; to: window.midScale; duration: 1250; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "glow"; to: 1; duration: 1250; easing.type: Easing.InQuad }
        onFinished: window.arrived()
    }

    // 2. Chosen: the tag pops, a ring goes out and light crosses the
    // picture; 3. the picture grows into the wallpaper.
    SequentialAnimation {
        id: bloomAnim
        ScriptAction {
            script: {
                window.chosenSet = true;
                chosenCard.popTag();
            }
        }
        ParallelAnimation {
            NumberAnimation { target: flight; property: "ring"; from: 0; to: 1; duration: 800; easing.type: Easing.OutCubic }
            NumberAnimation { target: flight; property: "shine"; from: -0.35; to: 1.35; duration: 820; easing.type: Easing.InOutSine }
            SequentialAnimation {
                NumberAnimation { target: flight; property: "pulse"; to: 1; duration: 170; easing.type: Easing.OutCubic }
                NumberAnimation { target: flight; property: "pulse"; to: 0; duration: 480; easing.type: Easing.InOutQuad }
            }
        }
        PauseAnimation { duration: 100 }
        // The card falls away from round its picture, which grows.
        ParallelAnimation {
            NumberAnimation { target: flight; property: "fade"; to: 1; duration: 320; easing.type: Easing.OutQuad }
            NumberAnimation { target: flight; property: "glow"; to: 0; duration: 380; easing.type: Easing.OutQuad }
            NumberAnimation { target: flight; property: "bloom"; to: 1; duration: 1000; easing.type: Easing.InOutCubic }
        }
        ScriptAction { script: window.bloomed() }
    }

    // Back into the hand.
    ParallelAnimation {
        id: backAnim

        property real toX: 0
        property real toY: 0
        property real toScale: 1

        NumberAnimation { target: window; property: "deal"; to: 1; duration: 620; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "hush"; to: 0; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "spot"; to: 0; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: flight; property: "x"; to: backAnim.toX; duration: 620; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "y"; to: backAnim.toY; duration: 620; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "rotation"; to: 0; duration: 620; easing.type: Easing.OutCubic }
        NumberAnimation { target: flight; property: "scale"; to: backAnim.toScale; duration: 620; easing.type: Easing.InOutCubic }
        NumberAnimation { target: flight; property: "glow"; to: 0; duration: 300 }
        onFinished: {
            window.chosen = null;
            window.chosenLive = false;
            motionTimer.restart();
        }
    }

    // Waiting on the wallpaper to be drawn under the picture, not forever.
    Timer {
        id: revealTimer
        interval: 2500
        onTriggered: window.close()
    }

    // Nor on a video starting up under the card in the middle.
    Timer {
        id: settleTimer
        interval: 3000
        onTriggered: window.settled()
    }

    // The picture behind the deck. For Wallhaven that's the thumbnail at
    // once, then the full-resolution cache file as soon as its download
    // (started by preloadAroundCurrent) lands: displayedWallpapers then
    // points at the local file, this fires again through
    // onCurrentEntryChanged, and the sharp picture fades in. No download
    // is ever started here for the preview itself.
    Timer {
        id: backdropTimer
        interval: 110
        onTriggered: {
            const e = window.currentEntry;
            if (window.choosing)
                return;
            backdrop.show(e ? window.pictureOf(e) : "");
        }
    }

    // The live preview changes only once the deck has been still for a
    // moment, the picture behind it faded in (a player loading or
    // unloading stalls the shell briefly: not mid-motion, and not for
    // every card passed on the way).
    Timer {
        id: motionTimer
        interval: 700
        onTriggered: {
            if (window.choosing)
                return;
            backdrop.motion = window.live ? window.motionOf(window.currentEntry) : "";
            backdrop.motionPaused = false;
        }
    }

    FolderListModel {
        id: folderModel
        folder: window.srcDir
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.mp4", "*.webm", "*.mkv", "*.mov", "*.m4v"]
        caseSensitive: false
        showDirs: false
        sortField: FolderListModel.Name
        onCountChanged: window.rebuildList()
    }

    // Measures a card (the deck's geometry needs its height).
    SwatchCard {
        id: gauge
        visible: false
        u: window.u
        title: "Wallpaper"
        meta: "JPG"
    }

    // ── The try-on: the picker wears the front card's colours ───────────
    Item {
        id: tint

        readonly property var dress: {
            const e = window.currentEntry;
            const s = window.schemeOf(e);
            if (s)
                return WallpaperSwatches.dressOf(s);
            if (e && e.item && e.colors && e.colors.length > 0)
                return WallpaperSwatches.dressFrom(e.colors);
            return null;
        }

        property color accent: dress ? dress.accent : Colors.primary
        property color accentInk: dress ? dress.accentInk : Colors.on_primary
        property color surface: dress ? dress.low : Colors.surface_container_low
        property color raised: dress ? dress.raised : Colors.surface_container_high
        property color ink: dress ? dress.ink : Colors.on_surface
        property color muted: dress ? dress.muted : Colors.on_surface_variant
        property color line: dress ? dress.line : Colors.outline_variant

        visible: false

        Behavior on accent { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on accentInk { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on surface { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on raised { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on ink { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on muted { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on line { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
    }

    // ── The picture ──────────────────────────────────────────────────────
    // The desktop dimmed, until the picture is in.
    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: 0.55 * window.shown * (1 - window.hush)
    }

    WallpaperBackdrop {
        id: backdrop
        anchors.fill: parent
        opacity: window.shown
        // It leans in as the picker goes, so the exit reads as a movement.
        scale: 1 + 0.025 * (1 - window.shown)
    }

    // Shade at the head and the foot, so the header and the deck read on
    // any picture; it lifts while peeking.
    Rectangle {
        anchors.fill: parent
        opacity: window.shown * (1 - 0.85 * window.peek) * (1 - window.hush)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.66) }
            GradientStop { position: 0.13; color: Qt.rgba(0, 0, 0, 0.32) }
            GradientStop { position: 0.24; color: Qt.rgba(0, 0, 0, 0.06) }
            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: 0.78; color: Qt.rgba(0, 0, 0, 0.18) }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.6) }
        }
    }

    // Dimmed behind a chosen card.
    Rectangle {
        anchors.fill: parent
        color: "black"
        visible: opacity > 0
        opacity: 0.55 * window.spot * window.shown
    }

    // The wheel browses wherever it turns; a click on the picture peeks.
    MouseArea {
        property real acc: 0

        anchors.fill: parent
        onClicked: window.togglePeek()
        onWheel: wheel => {
            const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
            if (Math.sign(d) !== Math.sign(acc))
                acc = 0;
            acc += d;
            while (acc >= 120) {
                window.step(-1);
                acc -= 120;
            }
            while (acc <= -120) {
                window.step(1);
                acc += 120;
            }
            wheelReset.restart();
        }

        Timer {
            id: wheelReset
            interval: 400
            onTriggered: parent.acc = 0
        }
    }

    // ── Keys ─────────────────────────────────────────────────────────────
    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            const k = event.key;
            // While a card is chosen: Esc sends a waiting one back, or
            // skips to the end.
            if (window.choosing) {
                if (k === Qt.Key_Escape && !event.isAutoRepeat) {
                    if (window.awaiting)
                        window.returnCard();
                    else if (!backAnim.running)
                        window.close();
                }
                event.accepted = true;
                return;
            }
            if (k === Qt.Key_Escape) {
                if (window.settingsOpen)
                    window.setSettingsOpen(false);
                else if (window.peekKept)
                    window.peekKept = false;
                else
                    window.close();
            } else if (k === Qt.Key_Left || k === Qt.Key_Up) {
                window.step(-1);
            } else if (k === Qt.Key_Right || k === Qt.Key_Down) {
                window.step(1);
            } else if (k === Qt.Key_Home) {
                window.go(0);
            } else if (k === Qt.Key_End) {
                window.go(window.count - 1);
            } else if (k === Qt.Key_PageUp) {
                window.step(-window.side);
            } else if (k === Qt.Key_PageDown) {
                window.step(window.side);
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                window.pickCurrent();
            } else if (k === Qt.Key_Space) {
                if (!event.isAutoRepeat) {
                    window.peekHeld = true;
                    window.peekPressedAt = Date.now();
                }
            } else if (k === Qt.Key_F && !window.remote) {
                window.toggleFavorite(window.currentName);
            } else if (k === Qt.Key_S && !window.remote) {
                window.setSort(window.sorts[(window.sorts.indexOf(window.sort) + 1) % window.sorts.length]);
            } else if (k === Qt.Key_R) {
                window.random();
            } else if (k === Qt.Key_V && window.hasMotion) {
                SettingsConfig.wallpaperLivePreview = !SettingsConfig.wallpaperLivePreview;
            } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
                window.setMode(window.modes[(window.modes.indexOf(window.mode) + (k === Qt.Key_Tab ? 1 : window.modes.length - 1)) % window.modes.length]);
            } else if (k === Qt.Key_Slash && window.online) {
                search.forceActiveFocus();
            } else {
                return;
            }
            event.accepted = true;
        }

        Keys.onReleased: event => {
            if (event.key !== Qt.Key_Space || event.isAutoRepeat || window.choosing)
                return;
            window.peekHeld = false;
            // A tap keeps the peek (or ends a kept one).
            if (Date.now() - window.peekPressedAt < 240)
                window.peekKept = !window.peekKept;
            event.accepted = true;
        }
    }

    // ── The deck ─────────────────────────────────────────────────────────
    Item {
        id: deck
        anchors.fill: parent

        // Drag anywhere to turn the deck.
        DragHandler {
            id: drag

            property real from: 0

            target: null
            yAxis.enabled: false
            enabled: !window.choosing
            onActiveChanged: {
                if (active) {
                    posAnim.stop();
                    from = window.pos;
                } else {
                    // A flick carries on a little.
                    const v = centroid.velocity.x / (window.stepN * window.handR);
                    window.go(Math.round(window.pos - v * 0.2));
                }
            }
            onActiveTranslationChanged: {
                if (!active || window.count === 0)
                    return;
                window.pos = Math.max(-0.45, Math.min(window.count - 0.55, from - activeTranslation.x / (window.stepN * window.handR)));
                window.currentIndex = Math.max(0, Math.min(window.count - 1, Math.round(window.pos)));
            }
        }

        Repeater {
            id: hand
            model: window.slots

            Item {
                id: slot

                required property int index
                // The card this slot holds: the one nearest the deck's
                // position of those it can hold (every `slots`-th), so as
                // the deck turns each slot takes a new card out of sight.
                readonly property int idx: index + window.slots * Math.round((window.pos - index) / window.slots)
                readonly property real d: idx - window.pos
                readonly property real ad: Math.abs(d)
                readonly property bool live: idx >= 0 && idx < window.count && ad < window.side + 1
                readonly property var entry: live ? window.displayedWallpapers[idx] : null
                // Out of the hand: the chosen card (drawn by `flight`).
                readonly property bool lifted: window.choosing && !!entry && entry.fileName === window.chosen.fileName
                // Playing in the live preview behind.
                readonly property bool playing: !!entry && backdrop.playing !== "" && backdrop.playing === window.motionOf(entry)
                // 1 for the card in front.
                readonly property real near: Math.max(0, 1 - ad)
                readonly property real dealt: {
                    const t = Math.max(0, Math.min(1, window.deal * (1 + 0.09 * window.side) - 0.09 * ad));
                    return 1 - Math.pow(1 - t, 3);
                }
                readonly property real theta: (d < 0 ? -1 : 1) * (Math.min(ad, 1) * window.step1 + Math.max(0, ad - 1) * window.stepN)
                property real hoverLift: card.hovered && near < 0.5 ? 20 * window.u : 0
                readonly property real r: window.handR + window.lift * near + hoverLift
                // Below its place while dealt or peeking.
                readonly property real lower: (1 - dealt) * (window.cardH * 1.35 + 140 * window.u) + window.peek * (window.cardH * 1.25 + 120 * window.u)

                Behavior on hoverLift {
                    NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                }

                width: window.cardW
                height: window.cardH
                x: window.pivotX + r * Math.sin(theta) - width / 2
                y: window.pivotY - r * Math.cos(theta) - height / 2 + lower
                rotation: (theta + (1 - dealt) * (d < 0 ? -0.1 : 0.1)) * 180 / Math.PI
                scale: 1 + (window.frontScale - 1) * near
                z: 100 - ad
                opacity: Math.max(0, Math.min(1, window.side + 1 - ad))
                visible: live && opacity > 0.01 && y < window.height && !lifted

                SwatchCard {
                    id: card
                    anchors.fill: parent
                    u: window.u
                    entry: slot.entry
                    picture: window.pictureOf(slot.entry)
                    front: slot.near
                    dim: Math.min(0.3, Math.max(0, slot.ad - 0.6) * 0.065)
                    scheme: window.schemeOf(slot.entry)
                    imageColors: slot.entry && slot.entry.item ? slot.entry.colors : []
                    current: window.isActive(slot.entry)
                    favourite: !!slot.entry && !slot.entry.item && WallpaperFavorites.favorites.indexOf(slot.entry.fileName) >= 0
                    saved: !!slot.entry && !!slot.entry.item && window.isSaved(slot.entry)
                    download: !!slot.entry && !!slot.entry.item && Wallhaven.downloadingWallpaperId === slot.entry.fileName ? Wallhaven.downloadProgress : -1
                    title: !slot.entry ? "" : slot.entry.item ? "wallhaven " + slot.entry.fileName : window.baseName(slot.entry.fileName)
                    meta: window.metaOf(slot.entry)
                    art: slot.playing && backdrop.motionShown > 0 ? liveTexture : null
                    artAspect: window.width / Math.max(1, window.height)
                    artOpacity: backdrop.motionShown
                    onClicked: {
                        if (slot.idx === window.currentIndex)
                            window.pickCurrent();
                        else
                            window.go(slot.idx);
                    }
                    onDoubleClicked: {
                        window.go(slot.idx);
                        window.pickCurrent();
                    }
                }
            }
        }
    }

    // ── Above the card in front: what Enter does ─────────────────────────
    Row {
        id: actions

        readonly property var entry: window.currentEntry
        readonly property bool active: window.isActive(entry)
        readonly property bool mine: !!entry && !!entry.item && Wallhaven.downloadingWallpaperId === entry.fileName
        readonly property bool busy: Wallhaven.downloadingWallpaperId !== "" && !mine
        readonly property bool saved: window.isSaved(entry)
        readonly property bool failed: !!entry && !!entry.item && window.lastDownload === entry.fileName
            && Wallhaven.downloadError !== "" && Wallhaven.downloadingWallpaperId === ""
        readonly property bool fav: !!entry && !entry.item && WallpaperFavorites.favorites.indexOf(entry.fileName) >= 0

        anchors.horizontalCenter: parent.horizontalCenter
        y: window.frontTop - height - 20 * window.u + (1 - window.deal) * 60 * window.u + window.peek * 40 * window.u
        spacing: 8 * window.u
        // Faded out is gone too: no clicking a button you can't see.
        visible: window.count > 0 && !!entry && opacity > 0.05
        opacity: Math.max(0, window.deal * 1.6 - 0.6) * (1 - window.peek)

        ClickableRect {
            id: favButton
            visible: !window.online
            width: 40 * window.u
            height: 40 * window.u
            radius: height / 2
            color: favButton.hovered ? Colors.withAlpha(tint.surface, 0.95) : Colors.withAlpha(tint.surface, 0.78)
            border.width: 1
            border.color: Colors.withAlpha(tint.ink, 0.14)
            cursorShape: Qt.PointingHandCursor
            onClicked: window.toggleFavorite(window.currentName)

            Glyph {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 1
                text: "favorite"
                filled: actions.fav
                font.pixelSize: 20 * window.u
                color: actions.fav ? "#ff5c7a" : tint.ink
            }
        }

        ClickableRect {
            id: setButton

            readonly property bool idle: !actions.active && !actions.mine && !actions.busy

            width: setRow.implicitWidth + 32 * window.u
            height: 40 * window.u
            radius: height / 2
            clip: true
            color: actions.active ? Colors.withAlpha(tint.surface, 0.82)
                : actions.mine || actions.busy ? Colors.withAlpha(tint.accent, 0.35)
                : setButton.hovered ? Qt.lighter(tint.accent, 1.08) : tint.accent
            border.width: actions.active ? 1 : 0
            border.color: Colors.withAlpha(tint.ink, 0.14)
            cursorShape: idle ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: window.pickCurrent()

            // Download progress fills the button.
            Rectangle {
                visible: actions.mine
                width: parent.width * Wallhaven.downloadProgress
                height: parent.height
                color: tint.accent

                Behavior on width {
                    NumberAnimation { duration: 200 }
                }
            }

            Row {
                id: setRow
                anchors.centerIn: parent
                spacing: 8 * window.u

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: actions.active ? "check_circle" : actions.mine || actions.busy ? "downloading"
                        : actions.failed ? "refresh" : actions.saved ? "wallpaper" : "download"
                    filled: actions.active
                    font.pixelSize: 19 * window.u
                    color: actions.active ? tint.accent : tint.accentInk
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: actions.active ? "On your desktop"
                        : actions.mine ? "Downloading " + Math.round(Wallhaven.downloadProgress * 100) + "%"
                        : actions.busy ? "Another download running…"
                        : actions.failed ? "Download failed · retry"
                        : actions.saved ? "Set wallpaper" : "Download & set"
                    font.pixelSize: 14 * window.u
                    font.weight: Font.DemiBold
                    color: actions.active ? tint.ink : tint.accentInk
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: setButton.idle
                    width: enterKey.implicitWidth + 10 * window.u
                    height: 20 * window.u
                    radius: DesktopTheme.rad(6) * window.u
                    color: Colors.withAlpha(tint.accentInk, 0.14)

                    StyledText {
                        id: enterKey
                        anchors.centerIn: parent
                        text: "⏎"
                        font.pixelSize: 12 * window.u
                        font.weight: Font.Bold
                        color: tint.accentInk
                    }
                }
            }
        }
    }

    // ── The head: title, sources, order, the ribbon ──────────────────────
    component Glass: Rectangle {
        color: Colors.withAlpha(tint.surface, 0.8)
        border.width: 1
        border.color: Colors.withAlpha(tint.ink, 0.12)
        radius: DesktopTheme.rad(20) * window.u
    }

    // A row of choices in a glass pill.
    component Segments: Glass {
        id: segs

        property var options: []
        property string value
        signal picked(string key)

        width: segRow.implicitWidth + 8 * window.u
        height: 40 * window.u
        radius: DesktopTheme.rad(20) * window.u

        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: 2 * window.u

            Repeater {
                model: segs.options

                ClickableRect {
                    id: seg

                    required property var modelData
                    readonly property bool current: segs.value === modelData.key

                    width: segLabel.implicitWidth + 28 * window.u
                    height: 32 * window.u
                    radius: DesktopTheme.rad(16) * window.u
                    color: current ? tint.accent : seg.hovered ? Colors.withAlpha(tint.ink, 0.08) : "transparent"
                    cursorShape: Qt.PointingHandCursor
                    onClicked: segs.picked(modelData.key)

                    Row {
                        id: segLabel
                        anchors.centerIn: parent
                        spacing: 6 * window.u

                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!seg.modelData.icon
                            text: seg.modelData.icon ?? ""
                            filled: seg.current
                            font.pixelSize: 17 * window.u
                            color: seg.current ? tint.accentInk : tint.muted
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.label + (seg.modelData.key === "favorites" ? "  " + WallpaperFavorites.favorites.length : "")
                            font.pixelSize: 13 * window.u
                            font.weight: Font.DemiBold
                            color: seg.current ? tint.accentInk : tint.ink
                        }
                    }
                }
            }
        }
    }

    component RoundButton: ClickableRect {
        id: rb

        property string icon
        // A toggle that's on: filled with the accent.
        property bool checked: false

        width: 40 * window.u
        height: 40 * window.u
        radius: height / 2
        color: rb.checked ? (rb.hovered ? Qt.lighter(tint.accent, 1.08) : tint.accent)
            : rb.hovered ? Colors.withAlpha(tint.surface, 0.95) : Colors.withAlpha(tint.surface, 0.8)
        border.width: rb.checked ? 0 : 1
        border.color: Colors.withAlpha(tint.ink, 0.12)
        cursorShape: Qt.PointingHandCursor

        Glyph {
            anchors.centerIn: parent
            text: rb.icon
            font.pixelSize: 19 * window.u
            color: rb.checked ? tint.accentInk : tint.ink
        }
    }

    Item {
        id: head

        x: 40 * window.u
        y: 28 * window.u - (1 - window.shown) * 18 * window.u - Math.max(window.peek, window.hush) * 24 * window.u
        width: parent.width - 80 * window.u
        height: 44 * window.u
        opacity: window.shown * (1 - window.peek) * (1 - window.hush)
        visible: opacity > 0.01

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12 * window.u

            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                text: "style"
                filled: true
                font.pixelSize: 28 * window.u
                color: tint.accent
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    text: "Wallpapers"
                    font.pixelSize: 21 * window.u
                    font.weight: Font.Bold
                    color: "white"
                }

                StyledText {
                    text: window.count === 0 ? "" : (window.currentIndex + 1) + " of " + window.count + (window.remote && Wallhaven.hasMorePages ? "+" : "")
                        + (window.online ? "  ·  wallhaven.cc"
                        : window.collectionMode ? "  ·  " + (Wallhaven.currentCollectionLabel || "your collections")
                        : window.sort === "colour" ? "  ·  by colour" : window.sort === "newest" ? "  ·  newest first" : "  ·  by name")
                    font.pixelSize: 12 * window.u
                    color: Colors.withAlpha("white", 0.72)
                }
            }
        }

        Segments {
            anchors.centerIn: parent
            options: [
                { key: "local", label: "Local", icon: "photo_library" },
                { key: "favorites", label: "Favourites", icon: "favorite" },
                { key: "wallhaven", label: "Wallhaven", icon: "travel_explore" },
                { key: "collections", label: "Collections", icon: "collections_bookmark" }
            ]
            value: window.mode
            onPicked: key => window.setMode(key)
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * window.u

            // Reading colours (the first time, or new wallpapers).
            Glass {
                anchors.verticalCenter: parent.verticalCenter
                visible: !window.remote && WallpaperSwatches.scanning
                width: readingRow.implicitWidth + 24 * window.u
                height: 40 * window.u

                Row {
                    id: readingRow
                    anchors.centerIn: parent
                    spacing: 8 * window.u

                    Spinner {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14 * window.u
                        arcColor: tint.accent
                        running: parent.parent.visible
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Reading colours  " + WallpaperSwatches.read + " / " + WallpaperSwatches.total
                        font.pixelSize: 12 * window.u
                        color: tint.muted
                    }
                }
            }

            Segments {
                anchors.verticalCenter: parent.verticalCenter
                visible: !window.remote
                options: [
                    { key: "name", label: "Name", icon: "sort_by_alpha" },
                    { key: "colour", label: "Colour", icon: "palette" },
                    { key: "newest", label: "Newest", icon: "schedule" }
                ]
                value: window.sort
                onPicked: key => window.setSort(key)
            }

            StyledTextField {
                id: search
                anchors.verticalCenter: parent.verticalCenter
                visible: window.online
                width: 280 * window.u
                height: 40 * window.u
                radius: DesktopTheme.rad(20) * window.u
                backgroundColor: Colors.withAlpha(tint.surface, 0.8)
                borderColor: Colors.withAlpha(tint.ink, 0.12)
                focusBorderColor: tint.accent
                color: tint.ink
                placeholderTextColor: tint.muted
                placeholderText: "Search Wallhaven  ( / )"
                font.pixelSize: 13 * window.u
                leftPadding: 16 * window.u
                text: Wallhaven.currentSearchText
                onAccepted: {
                    Wallhaven.updateSearch(text);
                    keys.forceActiveFocus();
                }
                Keys.onEscapePressed: keys.forceActiveFocus()
            }

            RoundButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "settings"
                onClicked: window.setSettingsOpen(!window.settingsOpen)
            }

            // The live preview: videos and animated pictures play.
            RoundButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: !window.remote && window.hasMotion
                icon: window.live ? "motion_photos_on" : "motion_photos_off"
                checked: window.live
                onClicked: SettingsConfig.wallpaperLivePreview = !SettingsConfig.wallpaperLivePreview
            }

            RoundButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "visibility"
                onClicked: window.togglePeek()
            }

            RoundButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                onClicked: window.close()
            }
        }
    }

    SpectrumRibbon {
        id: ribbon

        // Its glimpse hangs over the hints and filters.
        z: 5
        x: head.x
        y: head.y + head.height + 18 * window.u
        width: head.width
        opacity: head.opacity
        visible: window.count > 0 && opacity > 0.01
        u: window.u
        pos: window.pos
        span: window.side
        accent: tint.accent
        ink: "white"
        colors: {
            WallpaperSwatches.revision;
            return window.displayedWallpapers.map(e => window.swatchOf(e));
        }
        favourites: {
            if (window.online || window.favoritesOnly)
                return [];
            const favs = WallpaperFavorites.favorites;
            const out = [];
            window.displayedWallpapers.forEach((e, i) => {
                if (favs.indexOf(e.fileName) >= 0)
                    out.push(i);
            });
            return out;
        }
        activeIndex: window.displayedWallpapers.findIndex(e => window.isActive(e))
        thumbs: window.displayedWallpapers.map(e => window.pictureOf(e))
        names: window.displayedWallpapers.map(e => e.item ? "wallhaven " + e.fileName : e.fileName)
        onScrub: index => {
            posAnim.stop();
            window.pos = index;
            window.currentIndex = Math.round(index);
        }
        onSettle: index => window.go(index)
    }

    // Under the ribbon: Wallhaven's filters, or your collections.
    Flow {
        id: filters

        x: head.x
        y: ribbon.y + ribbon.height + 14 * window.u
        width: head.width
        spacing: 8 * window.u
        visible: (window.online || window.collectionMode) && opacity > 0.01
        opacity: head.opacity

        component Chip: ClickableRect {
            id: chip

            property string label
            property bool active
            property bool danger: false

            width: chipText.implicitWidth + 22 * window.u
            height: 30 * window.u
            radius: DesktopTheme.rad(15) * window.u
            color: active ? (danger ? Colors.error : tint.accent) : chip.hovered ? Colors.withAlpha(tint.surface, 0.95) : Colors.withAlpha(tint.surface, 0.72)
            border.width: active ? 0 : 1
            border.color: Colors.withAlpha(tint.ink, 0.1)
            cursorShape: Qt.PointingHandCursor

            StyledText {
                id: chipText
                anchors.centerIn: parent
                text: chip.label
                font.pixelSize: 12 * window.u
                font.weight: Font.Medium
                color: chip.active ? (chip.danger ? Colors.on_error : tint.accentInk) : tint.ink
            }
        }

        component Gap: Item {
            width: 8 * window.u
            height: 30 * window.u
            visible: window.online
        }

        // ── Wallhaven search ────────────────────────────────────────────
        Repeater {
            model: {
                if (!window.online)
                    return [];
                const sorts = [["Recent", "date_added"], ["Top", "toplist"], ["Views", "views"], ["Most ♥", "favorites"], ["Random", "random"]];
                // Relevance needs a search: without one it would send an
                // empty query, so wallhaven.cc's toplist is shown instead.
                if (Wallhaven.currentSearchText.length > 0)
                    sorts.push(["Relevant", "relevance"]);
                return sorts;
            }

            Chip {
                required property var modelData
                label: modelData[0]
                active: Wallhaven.effectiveSorting === modelData[1]
                onClicked: SettingsConfig.wallhavenSorting = modelData[1]
            }
        }

        // The Top range: a month, a year, all time (all time is the most
        // favourited of everything, which is as close as the API offers).
        Repeater {
            model: window.online && (Wallhaven.effectiveSorting === "toplist" || Wallhaven.effectiveSorting === "favorites")
                ? ["1d", "3d", "1w", "1M", "3M", "6M", "1y"] : []

            Chip {
                required property string modelData
                label: modelData
                active: Wallhaven.effectiveSorting === "toplist" && SettingsConfig.wallhavenTopRange === modelData
                onClicked: {
                    SettingsConfig.wallhavenTopRange = modelData;
                    SettingsConfig.wallhavenSorting = "toplist";
                }
            }
        }

        Chip {
            visible: window.online && (Wallhaven.effectiveSorting === "toplist" || Wallhaven.effectiveSorting === "favorites")
            label: "All time"
            active: Wallhaven.effectiveSorting === "favorites"
            onClicked: SettingsConfig.wallhavenSorting = "favorites"
        }

        Chip {
            visible: window.online
            label: SettingsConfig.wallhavenOrder === "desc" ? "↓" : "↑"
            onClicked: SettingsConfig.wallhavenOrder = SettingsConfig.wallhavenOrder === "desc" ? "asc" : "desc"
        }

        Gap {}

        Repeater {
            model: window.online ? [["General", 0], ["Anime", 1], ["People", 2]] : []

            Chip {
                required property var modelData
                label: modelData[0]
                active: SettingsConfig.wallhavenCategories[modelData[1]] === "1"
                onClicked: {
                    const c = SettingsConfig.wallhavenCategories.split("");
                    c[modelData[1]] = c[modelData[1]] === "1" ? "0" : "1";
                    if (c.includes("1"))
                        SettingsConfig.wallhavenCategories = c.join("");
                }
            }
        }

        Gap {}

        Repeater {
            model: window.online ? (SettingsConfig.wallhavenApiKey.length > 0 ? [["SFW", 0], ["Sketchy", 1], ["NSFW", 2]] : [["SFW", 0], ["Sketchy", 1]]) : []

            Chip {
                required property var modelData
                label: modelData[0]
                danger: modelData[1] === 2
                active: SettingsConfig.wallhavenPurity[modelData[1]] === "1"
                onClicked: {
                    const p = SettingsConfig.wallhavenPurity.split("");
                    p[modelData[1]] = p[modelData[1]] === "1" ? "0" : "1";
                    if (p.includes("1"))
                        SettingsConfig.wallhavenPurity = p.join("");
                }
            }
        }

        // ── Your collections ────────────────────────────────────────────
        Repeater {
            model: window.collectionMode ? Wallhaven.collections : []

            Chip {
                required property var modelData
                label: modelData.label + (modelData.count > 0 ? "  " + modelData.count : "")
                active: Wallhaven.currentCollection === String(modelData.id)
                onClicked: Wallhaven.openCollection(modelData.id, modelData.label)
            }
        }

        Chip {
            visible: window.collectionMode
                && SettingsConfig.wallhavenApiKey.trim() !== ""
                && SettingsConfig.wallhavenUsername.trim() !== ""
            label: "↻"
            onClicked: Wallhaven.fetchCollections()
        }
    }

    Glass {
        anchors.horizontalCenter: parent.horizontalCenter
        y: ribbon.y + ribbon.height + 14 * window.u
        visible: !window.remote && window.count > 0 && opacity > 0.01
        opacity: head.opacity
        width: hints.implicitWidth + 28 * window.u
        height: 28 * window.u
        color: Colors.withAlpha(tint.surface, 0.6)

        StyledText {
            id: hints
            anchors.centerIn: parent
            text: "←→ or wheel browse  ·  Enter set  ·  F favourite  ·  S sort  ·  R random  ·  Space peek  ·  "
                + (window.hasMotion ? "V live preview  ·  " : "") + "Tab source  ·  Esc close"
            font.pixelSize: 12 * window.u
            color: Colors.withAlpha(tint.ink, 0.78)
        }
    }

    // ── Loading, empty, peeking ──────────────────────────────────────────
    // Full resolution on its way (Wallhaven), in the corner so the picture
    // stays in view.
    Glass {
        anchors.right: parent.right
        anchors.rightMargin: 40 * window.u
        y: (window.online || window.collectionMode ? filters.y + filters.height : ribbon.y + ribbon.height) + 16 * window.u
        visible: backdrop.loading && backdrop.upgrading && window.shown > 0.5 && !window.choosing
        width: hiresRow.implicitWidth + 24 * window.u
        height: 34 * window.u

        Row {
            id: hiresRow
            anchors.centerIn: parent
            spacing: 8 * window.u

            Spinner {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * window.u
                arcColor: tint.accent
                running: parent.parent.visible
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Full resolution" + (backdrop.progress > 0.01 ? "  " + Math.round(backdrop.progress * 100) + "%" : "…")
                font.pixelSize: 12 * window.u
                color: tint.ink
            }
        }
    }

    Glass {
        anchors.right: parent.right
        anchors.rightMargin: 40 * window.u
        y: (window.online || window.collectionMode ? filters.y + filters.height : ribbon.y + ribbon.height) + 16 * window.u
        visible: backdrop.failed && window.shown > 0.5 && !window.choosing
        width: failedRow.implicitWidth + 24 * window.u
        height: 34 * window.u

        Row {
            id: failedRow
            anchors.centerIn: parent
            spacing: 8 * window.u

            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                text: "broken_image"
                font.pixelSize: 16 * window.u
                color: tint.ink
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Couldn't load this picture"
                font.pixelSize: 12 * window.u
                color: tint.ink
            }
        }
    }

    // Nothing to deal.
    Column {
        id: emptyState

        readonly property bool busy: (window.online && Wallhaven.isFetchingOnline)
            || (window.collectionMode && (Wallhaven.isFetchingCollections || Wallhaven.isFetchingOnline))

        anchors.centerIn: parent
        visible: window.count === 0 && window.shown > 0
        opacity: window.shown
        spacing: 12 * window.u

        Spinner {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: emptyState.busy
            width: 40 * window.u
            arcColor: tint.accent
            running: visible
        }

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !emptyState.busy
            text: window.online ? (Wallhaven.onlineError ? "cloud_off" : "travel_explore")
                : window.collectionMode ? (Wallhaven.onlineError ? "cloud_off" : "collections_bookmark")
                : window.favoritesOnly ? "heart_plus" : "hide_image"
            font.pixelSize: 52 * window.u
            color: "white"
            opacity: 0.85
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(window.width * 0.7, implicitWidth)
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: window.online ? (Wallhaven.onlineError || (emptyState.busy ? "Searching Wallhaven…" : "No results"))
                : window.collectionMode ? (Wallhaven.onlineError || (emptyState.busy ? "Loading your collections…" : "No wallpapers in this collection"))
                : window.favoritesOnly ? "No favourites yet: press F on a wallpaper you like" : "No wallpapers in " + WallpaperEngine.tildeHome(WallpaperEngine.dir)
            font.pixelSize: 16 * window.u
            color: "white"
        }

        ClickableRect {
            id: accountButton
            anchors.horizontalCenter: parent.horizontalCenter
            visible: window.collectionMode && !window.settingsOpen
                && (SettingsConfig.wallhavenApiKey.trim() === "" || SettingsConfig.wallhavenUsername.trim() === "")
            width: accountRow.implicitWidth + 32 * window.u
            height: 40 * window.u
            radius: height / 2
            color: accountButton.hovered ? Qt.lighter(tint.accent, 1.08) : tint.accent
            cursorShape: Qt.PointingHandCursor
            onClicked: window.setSettingsOpen(true)

            Row {
                id: accountRow
                anchors.centerIn: parent
                spacing: 8 * window.u

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "key"
                    font.pixelSize: 18 * window.u
                    color: tint.accentInk
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Add your Wallhaven account"
                    font.pixelSize: 14 * window.u
                    font.weight: Font.DemiBold
                    color: tint.accentInk
                }
            }
        }

        ClickableRect {
            id: folderButton
            anchors.horizontalCenter: parent.horizontalCenter
            visible: window.mode === "local" && !window.settingsOpen
            width: folderRow.implicitWidth + 32 * window.u
            height: 40 * window.u
            radius: height / 2
            color: folderButton.hovered ? Qt.lighter(tint.accent, 1.08) : tint.accent
            cursorShape: Qt.PointingHandCursor
            onClicked: window.setSettingsOpen(true)

            Row {
                id: folderRow
                anchors.centerIn: parent
                spacing: 8 * window.u

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "folder_open"
                    font.pixelSize: 18 * window.u
                    color: tint.accentInk
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Choose another folder"
                    font.pixelSize: 14 * window.u
                    font.weight: Font.DemiBold
                    color: tint.accentInk
                }
            }
        }
    }

    // The gear's settings, under the head on the right.
    PickerSettings {
        id: settingsCard

        anchors.right: parent.right
        anchors.rightMargin: 40 * window.u
        y: head.y + head.height + 12 * window.u
        z: 10
        visible: window.settingsOpen && head.visible
        opacity: head.opacity
        u: window.u
        surface: tint.surface
        ink: tint.ink
        muted: tint.muted
        accent: tint.accent
        accentInk: tint.accentInk
        wallpaperCount: window.allWallpapers.length
        onCloseRequested: window.setSettingsOpen(false)
    }

    // While peeking: how to get back.
    Glass {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 30 * window.u
        visible: opacity > 0.01
        opacity: window.peekKept ? window.peek * (1 - window.hush) : 0
        width: peekRow.implicitWidth + 28 * window.u
        height: 36 * window.u

        Row {
            id: peekRow
            anchors.centerIn: parent
            spacing: 10 * window.u

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: window.currentEntry ? (window.currentEntry.item ? "wallhaven " + window.currentName : window.currentName) : ""
                font.pixelSize: 13 * window.u
                font.weight: Font.DemiBold
                color: tint.ink
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "←→ browse  ·  Space or Esc: back to the deck"
                font.pixelSize: 12 * window.u
                color: tint.muted
            }
        }
    }

    // ── The chosen card ──────────────────────────────────────────────────
    // The live preview as a texture, so the card in front (and a chosen
    // one) shows the video playing too.
    ShaderEffectSource {
        id: liveTexture
        width: window.width
        height: window.height
        visible: false
        sourceItem: backdrop.motionShown > 0 ? backdrop.motionItem : null
        live: true
        mipmap: true
    }

    // What a chosen card's picture is drawn from: the video that was
    // playing behind it, or the preview's image once that shows the card
    // (sharper than the card's own, which shows till then).
    readonly property var chosenArt: {
        const e = chosen;
        if (!e)
            return null;
        if (chosenLive && backdrop.motionShown > 0)
            return liveTexture;
        const f = backdrop.front;
        const src = String(f.source);
        return f.status === Image.Ready && src !== "" && (src === pictureOf(e) || src === (e.fullUrl ?? "")) ? f : null;
    }
    readonly property real chosenArtAspect: chosenArt === liveTexture ? width / Math.max(1, height)
        : chosenArt ? chosenArt.implicitWidth / Math.max(1, chosenArt.implicitHeight) : 16 / 10

    // The card out of the hand: placed where it was in the hand, then
    // moved by riseAnim, bloomAnim and backAnim.
    Item {
        id: flight

        // Each 0..1: the glow behind the card, the ring going out from it,
        // its pulse as it's set, the card gone from round its picture, the
        // picture grown into the wallpaper. And the light across the
        // picture (-0.35..1.35 as it sweeps).
        property real glow: 0
        property real ring: 0
        property real pulse: 0
        property real fade: 0
        property real bloom: 0
        property real shine: -1

        z: 20
        width: window.cardW
        height: window.cardH
        visible: window.choosing
        opacity: window.shown

        RectangularShadow {
            anchors.fill: chosenCard
            radius: chosenCard.radius
            blur: (34 + 22 * flight.pulse) * window.u
            spread: 5 * window.u * flight.pulse
            color: Colors.withAlpha(chosenCard.dress.accent, 0.6)
            visible: opacity > 0.01
            opacity: flight.glow
        }

        // Goes out from the card as it's set.
        Rectangle {
            readonly property real grow: 64 * window.u * flight.ring

            anchors.centerIn: parent
            width: parent.width + grow * 2
            height: parent.height + grow * 2
            radius: chosenCard.radius + grow
            antialiasing: true
            color: "transparent"
            border.width: Math.max(1, 2.4 * window.u * (1 - 0.6 * flight.ring))
            border.color: chosenCard.dress.accent
            visible: opacity > 0.01
            opacity: flight.ring > 0 && flight.ring < 1 ? Math.pow(1 - flight.ring, 1.3) : 0
        }

        SwatchCard {
            id: chosenCard

            readonly property var chosen: window.chosen

            anchors.fill: parent
            scale: 1 + 0.035 * flight.pulse
            opacity: 1 - flight.fade
            u: window.u
            entry: chosen
            picture: window.pictureOf(chosen)
            front: 1
            scheme: window.schemeOf(chosen)
            imageColors: chosen && chosen.item ? chosen.colors : []
            current: window.chosenSet
            favourite: !!chosen && !chosen.item && WallpaperFavorites.favorites.indexOf(chosen.fileName) >= 0
            saved: !!chosen && !!chosen.item && window.isSaved(chosen)
            download: !!chosen && !!chosen.item && Wallhaven.downloadingWallpaperId === chosen.fileName ? Wallhaven.downloadProgress : -1
            title: !chosen ? "" : chosen.item ? "wallhaven " + chosen.fileName : window.baseName(chosen.fileName)
            meta: window.metaOf(chosen)
            art: window.chosenArt
            artAspect: window.chosenArtAspect
            shine: flight.shine
        }

        // The picture, from its place on the card (upright by then) to the
        // whole screen: the wallpaper.
        Loader {
            active: flight.bloom > 0 && !!window.chosenArt
            sourceComponent: CardPicture {
                readonly property rect from: chosenCard.pictureRect
                readonly property real k: Math.max(0.01, flight.scale)
                // The screen, in the card's own units.
                readonly property real toX: flight.width / 2 - (flight.x + flight.width / 2) / k
                readonly property real toY: flight.height / 2 - (flight.y + flight.height / 2) / k
                readonly property real e: flight.bloom

                x: from.x + (toX - from.x) * e
                y: from.y + (toY - from.y) * e
                width: from.width + (window.width / k - from.width) * e
                height: from.height + (window.height / k - from.height) * e
                radius: chosenCard.thumbRadius * (1 - e)
                pixelScale: k
                source: window.chosenArt
                sourceAspect: window.chosenArtAspect
            }
        }
    }

    // A Wallhaven result in the middle while it downloads.
    Glass {
        z: 21
        anchors.horizontalCenter: parent.horizontalCenter
        y: flight.y + flight.height / 2 + flight.height * flight.scale / 2 + 28 * window.u
        visible: opacity > 0.01
        opacity: window.awaiting ? window.shown : 0
        width: waitRow.implicitWidth + 28 * window.u
        height: 36 * window.u

        Behavior on opacity {
            NumberAnimation { duration: 220 }
        }

        Row {
            id: waitRow
            anchors.centerIn: parent
            spacing: 10 * window.u

            Spinner {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * window.u
                arcColor: tint.accent
                running: window.awaiting
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Downloading " + Math.round(Wallhaven.downloadProgress * 100) + "%"
                font.pixelSize: 13 * window.u
                font.weight: Font.DemiBold
                color: tint.ink
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Esc: back to the deck"
                font.pixelSize: 12 * window.u
                color: tint.muted
            }
        }
    }

    // Nothing under a chosen card takes the pointer.
    MouseArea {
        z: 30
        anchors.fill: parent
        visible: window.choosing
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }
}
