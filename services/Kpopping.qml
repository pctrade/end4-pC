pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Kpopping and YouTube sources for the wallpaper picker (ported from the ambxst kpopping mod).
 * The work is done by scripts/kpopping/kpopping_bridge.py; caches live in ~/.cache/quickshell/kpopping.
 * - kpopping.com: search an idol / group / pasted link. Click previews the photo on an empty workspace
 *   (Wallpapers.previewPath), the picker shrinks to a strip with Keep / Back. Shift+click saves it into
 *   Wallpapers/kpopping/<Group>/<Idol>/ and applies it (switchwall.sh: colours as usual).
 * - YouTube: search / paste a link; click plays the video as the wallpaper (bridge yt-player: yt-dlp
 *   downloads into an LRU cache, mpvpaper plays on the bottom layer, MPRIS player "YouTube wallpaper").
 *   Shift+click: My playlist; Ctrl+click: Up next. Choosing any other wallpaper stops it.
 * Lives as long as the shell, so query, results and filters survive the picker closing.
 */
Singleton {
    id: root

    readonly property string bridge: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/kpopping/kpopping_bridge.py`
    readonly property string cacheDir: `${FileUtils.trimFileProtocol(Directories.cache)}/kpopping/`
    readonly property string kpoppingDir: `${FileUtils.trimFileProtocol(Directories.pictures)}/Wallpapers/kpopping`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    property string source: "kpopping" // "kpopping" | "youtube"

    // The picker opens on the source used last, on YouTube while a video plays, or on the one a
    // shortcut asks for (Super+Shift+, kpopping, Super+Alt+, YouTube).
    property string pickerSource: "local"
    property string _requested: ""
    signal pickerSourceRequested(string src)
    function openPicker(src) {
        if (!GlobalStates.wallpaperSelectorOpen) {
            _requested = src;
            GlobalStates.wallpaperSelectorOpen = true;
        } else if (pickerSource === src) {
            GlobalStates.wallpaperSelectorOpen = false;
        } else {
            pickerSourceRequested(src);
        }
    }
    function initialPickerSource() {
        const r = _requested;
        _requested = "";
        return r || (ytPlaying ? "youtube" : pickerSource);
    }
    CompositorGlobalShortcut {
        name: "wallpaperSelectorKpopping"
        description: "Wallpaper picker on kpopping.com"
        onPressed: root.openPicker("kpopping")
    }
    CompositorGlobalShortcut {
        name: "wallpaperSelectorYoutube"
        description: "Wallpaper picker on YouTube"
        onPressed: root.openPicker("youtube")
    }
    property var _lastQueries: ({})
    readonly property string lastQuery: _lastQueries[source] || ""   // restored into the search box
    readonly property string sourceName: source === "youtube" ? "YouTube" : "kpopping.com"

    function setSource(next) {
        if (next !== source) {
            source = next;
            _query = "";
            photos = [];
            thumbs = {};
            shownQuery = "";
            _shownKey = "";
            entity = null;
            candidates = [];
            entityKey = "";
            error = "";
            if (source === "youtube" && (ytListView || ytQueueView))
                debounce.restart();
        }
        if (source === "kpopping")
            _scanSaved();
    }

    // Click / Enter (shift = Shift+click / Shift+Enter, ctrl = Ctrl+click / Ctrl+P) on a grid item.
    function activate(src, shift, ctrl) {
        if (source === "youtube") {
            const p = bySrc[src];
            if (ytQueueView && p && p.coming) {   // an autoplay video in Up next
                if (ctrl)
                    ytQueueToggle(src);   // queue it
                else if (shift)
                    ytTogglePlaylist(src);
                else
                    ytJump(p.listIndex);   // continue the list from it
            } else if (ytQueueView && (shift || ctrl))
                ytQueueToggle(src);   // remove from Up next
            else if (ctrl)
                ytQueueToggle(src);
            else if (shift)
                ytTogglePlaylist(src);
            else
                ytPlay(src);
        } else if (shift) {
            apply(src);
        } else {
            preview(src);
        }
    }

    function label(p) {
        if (!p)
            return "";
        if (source === "youtube")
            return p.title + (p.channel ? " · " + p.channel : "") + (p.duration ? " · " + _clock(p.duration) : "")
                + (ytInPlaylist(p.id) ? " · in My playlist" : "")
                + (p.coming ? " · autoplay (click: jump here, Ctrl+click: queue)" : ytQueued(p.id) ? " · up next" : "");
        return (isSaved(p.src) ? "Saved · " : "") + (p.fit ? (p.fit === "fill" ? "Fills · " : "Whole · ") : "") + p.width + "×" + p.height + " · " + p.likes + (p.likes === 1 ? " like · " : " likes · ") + p.title
            + (p.count > 1 && !postView ? " (" + p.count + " photos)" : "");
    }
    function _clock(sec) {
        const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60;
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0");
    }

    // The line shown over an empty grid.
    readonly property string statusText: searching ? "Searching " + sourceName + "…" + (progress ? "  (" + progress + " albums)" : "")
        : error ? error
        : source === "youtube" && ytListView ? "My playlist is empty. Shift+click a video to add it"
        : source === "youtube" && ytQueueView ? "Up next is empty. Ctrl+click a video (or Ctrl+P) to play it next"
        : !_query && !_savedOnly ? (source === "youtube" ? "Search YouTube or paste a video / playlist link" : "Type an idol or group name") + (recent.length ? ", or pick a recent search above" : "")
        : _savedOnly ? (_query ? "No saved photos of " + _query + " match these filters" : "No saved photos match these filters") + " (Wallpapers/kpopping)"
        : "No " + (source === "youtube" ? "videos" : "photos match these filters") + (hasMore ? " yet — scroll down or wait for more" : "")
    signal queryRequested(string query) // a "recent search" / "open post" chip: fill the search box

    // ── filter chips ────────────────────────────────────────────────────
    property var filters: ["sort:hot", "fills"]
    readonly property var staticChips: [
        { label: "Hot", type: "sort:hot" },
        { label: "Newest", type: "sort:new" },
        { label: "Most liked", type: "sort:top" },
        { label: "", type: "sep:date" },
        { label: "Past week", type: "since:week" },
        { label: "Past month", type: "since:month" },
        { label: "Past year", type: "since:year" },
        { label: "", type: "sep:cat" },
        { label: "SNS", type: "cat:sns" },
        { label: "Official", type: "cat:official" },
        { label: "Photoshoot", type: "cat:photoshoot" },
        { label: "Fan photos", type: "cat:fantaken" },
        { label: "Teasers", type: "cat:teaser" },
        { label: "", type: "sep:shape" },
        { label: "Fills my screen", type: "fills" },
        { label: "Landscape", type: "landscape" },
        { label: "Portrait", type: "portrait" },
        { label: "Square", type: "square" },
        { label: "SD", type: "sd" },
        { label: "HD", type: "hd" },
        { label: "FHD", type: "fhd" },
        { label: "2K", type: "2k" },
        { label: "4K", type: "4k" },
        { label: "8K", type: "8k" },
        { label: "", type: "sep:saved" },
        { label: "Saved only", type: "saved" }
    ]
    readonly property var _shapeChips: staticChips.slice(staticChips.findIndex(c => c.type === "fills"))   // a post: only these apply
    readonly property var ytChipIcons: ({ "yt:loop": "repeat_one", "yt:shuffle": "shuffle", "yt:autoplay": "skip_next" })
    // how a chip is drawn: a divider, an icon toggle, or a text chip
    function chipKind(type) {
        return type.startsWith("yt:sep") || type.startsWith("sep:") ? "sep" : ytChipIcons[type] ? "icon" : "chip";
    }
    function chipActive(type) {
        return type === "yt:search" ? !ytListView && !ytQueueView : filters.includes(type);
    }
    function toggleChip(type) {
        filters = filters.includes(type) ? filters.filter(f => f !== type) : filters.concat([type]);
    }
    readonly property var ytChips: [
        { label: "Loop video", type: "yt:loop" },
        { label: "Shuffle", type: "yt:shuffle" },
        { label: "Autoplay", type: "yt:autoplay" }
    ]
    // YouTube row: [⏵ Resume] | Search · My playlist · Up next | what this view can do | Loop Shuffle Autoplay
    // kpopping, empty box: recent searches. Ambiguous name: every match, best first, the shown one active.
    readonly property var filterChips: {
        if (source === "youtube") {
            const sep = n => ({ label: "", type: "yt:sep" + n });
            const upNext = ytQueue.length + ytComing.length;
            const here = ytQueueView ? (ytPlaying ? [{ label: "↻ New Mix from this video", type: "yt:remix" }] : [])
                : ytListView ? (ytPlaylist.length ? [{ label: "▶ Play My playlist", type: "yt:playall" }] : [])
                : (!_query ? recent.slice(0, 5).map(q => ({ label: q, type: "recent:" + q })) : []);
            const resLabel = ytResume && ytResume.item && ytResume.item.title ? ytResume.item.title : "";
            const shortRes = resLabel.length > 32 ? resLabel.slice(0, 31) + "…" : resLabel;
            return (ytResume && !ytPlaying ? [{ label: "⏵ Resume: " + shortRes, type: "yt:resume" }, sep(0)] : [])
                .concat([{ label: "Search", type: "yt:search" },
                         { label: "My playlist" + (ytPlaylist.length ? " · " + ytPlaylist.length : ""), type: "yt:playlist" },
                         { label: "Up next" + (upNext ? " · " + upNext : ""), type: "yt:queue" }],
                        here.length ? [sep(1)].concat(here) : [], [sep(2)], ytChips);
        }
        let lead = [];
        if (!_query)
            lead = recent.map(q => ({ label: _shortLink(q), type: "recent:" + q }));
        else if (_query === shownQuery && postView)   // one post: who's in it, one click to their photos
            return related.map(n => ({ label: "→ " + n, type: "recent:" + n })).concat(related.length ? [{ label: "", type: "sep:post" }] : [], _shapeChips);
        else if (_query === shownQuery)
            lead = candidates.map(c => ({ label: c.label, type: "entity:" + c.key }));
        const tagged = entity && entity.type === "idol" ? [{ label: "+ Tagged", type: "tagged" }] : [];
        return lead.concat(lead.length ? [{ label: "", type: "sep:lead" }] : [], staticChips, tagged);
    }
    readonly property string _orient: filters.filter(f => ["landscape", "portrait", "square"].includes(f)).join(",")
    readonly property string _res: filters.filter(f => ["sd", "hd", "fhd", "2k", "4k", "8k"].includes(f)).join(",")
    readonly property bool _tagged: filters.includes("tagged")
    readonly property bool _fills: filters.includes("fills")
    readonly property bool _savedOnly: filters.includes("saved") && source !== "youtube"   // your saved photos instead of kpopping's feed
    readonly property string _sort: (filters.find(f => f.startsWith("sort:")) || "sort:hot").slice(5)
    readonly property string _since: (filters.find(f => f.startsWith("since:")) || "since:").slice(6)
    readonly property string _cat: (filters.find(f => f.startsWith("cat:")) || "cat:").slice(4)
    property string entityKey: ""      // a match picked from the chips ("" = the best one)
    readonly property string _key: source === "youtube" ? "yt|" + (ytListView ? "list" : ytQueueView ? "queue" : "")
        : [_orient, _res, entityKey, _tagged ? "tagged" : "", _sort, _cat, _since, _fills ? "fills" : "", _savedOnly ? "saved" : ""].join("|")
    readonly property bool ytListView: filters.includes("yt:playlist")
    readonly property bool ytQueueView: filters.includes("yt:queue")

    onFiltersChanged: {
        // recent search chip: fill the box instead of filtering
        const recentChip = filters.find(f => f.startsWith("recent:"));
        if (recentChip) {
            filters = filters.filter(f => !f.startsWith("recent:"));
            queryRequested(recentChip.slice(7));
            return;
        }
        // ⏵ Resume / ▶ Play My playlist / ↻ New Mix: actions, not filters
        for (const [chip, action] of [["yt:resume", ytResumePlay], ["yt:playall", ytPlayAll], ["yt:remix", ytRemix]]) {
            if (filters.includes(chip)) {
                filters = filters.filter(f => f !== chip);
                action();
                return;
            }
        }
        // the Search tab: leave My playlist / Up next
        if (filters.includes("yt:search") || filters.some(f => f.startsWith("yt:sep") || f.startsWith("sep:"))) {
            filters = filters.filter(f => f !== "yt:search" && !f.startsWith("yt:sep") && !f.startsWith("sep:") && (!filters.includes("yt:search") || f !== "yt:playlist" && f !== "yt:queue"));
            return;
        }
        // date range / category: one at a time (or none), the newest wins
        for (const prefix of ["since:", "cat:"]) {
            const picked = filters.filter(f => f.startsWith(prefix));
            if (picked.length > 1) {
                filters = filters.filter(f => !f.startsWith(prefix) || f === picked[picked.length - 1]);
                return;
            }
        }
        // My playlist / Up next: one view at a time, the newest wins
        const views = filters.filter(f => f === "yt:playlist" || f === "yt:queue");
        if (views.length > 1) {
            filters = filters.filter(f => f !== views[0]);
            return;
        }
        // match and sort chips act like radio buttons: the newest one wins, the shown one can't be unpicked
        const picked = filters.filter(f => f.startsWith("entity:"));
        const keep = picked.length ? picked[picked.length - 1] : (entity && candidates.length ? "entity:" + entity.key : "");
        const sorts = filters.filter(f => f.startsWith("sort:"));
        const sort = sorts.length ? sorts[sorts.length - 1] : "sort:" + _shownSort;
        const normal = filters.filter(f => !f.startsWith("entity:") && !f.startsWith("sort:")).concat([sort], keep ? [keep] : []);
        if (JSON.stringify(normal) !== JSON.stringify(filters)) {
            filters = normal;
            return;
        }
        const key = keep.slice(7);
        if (key && entity && key !== entity.key) {
            entityKey = key;
            pages = 1;
            photos = [];
            if (_query || _savedOnly)
                searching = true;
        }
        if (_sort !== _shownSort || _cat + "|" + _since !== _shownRange || _savedOnly !== _shownSaved) {   // a different order / set starts again from the top
            _shownSort = _sort;
            _shownSaved = _savedOnly;
            _shownRange = _cat + "|" + _since;
            pages = 1;
            photos = [];
            if (_query || _savedOnly)
                searching = true;
        }
        _ytOptionsChanged();
        _autoPages = 0;
        debounce.restart();
    }

    // ── results ─────────────────────────────────────────────────────────
    property bool searching: false
    property string progress: ""       // "12/30" while albums load
    property string downloading: ""    // src being fetched (card spinner)
    property string error: ""
    property var photos: []
    property var entity: null
    property var candidates: []
    property var related: []           // a pasted post: the idols / groups tagged in it
    readonly property bool postView: source !== "youtube" && !!entity && entity.type === "post"

    // A link in the box shows as its last part ("Ryujin", "251202-ntake-twitter-update").
    function _shortLink(q) {
        return q.replace(/^(https?:\/\/)?(www\.)?kpopping\.com\/(kpics\/|profiles\/(idol|group)\/)/, "").replace(/[/?#].*$/, "") || q;
    }
    // "Show this post": every image of the post a photo came from (its link goes in the box).
    function canOpenPost(src) {
        const p = bySrc[src];
        return source !== "youtube" && !postView && !!p && !!p.post;
    }
    function openPost(src) {
        const p = bySrc[src];
        if (p && p.post)
            queryRequested("https://kpopping.com/kpics/" + p.post);
    }
    function postUrl(src) {
        const p = bySrc[src];
        return source !== "youtube" && p && p.post ? "https://kpopping.com/kpics/" + p.post : "";
    }
    function openPostInBrowser(src) {
        const url = postUrl(src);
        if (!url)
            return;
        GlobalStates.wallpaperSelectorOpen = false;   // out of the way of the browser window
        Qt.openUrlExternally(url);
    }
    function _fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }
    function openSaved(src) {
        const path = savedPath(src);
        if (!path)
            return;
        GlobalStates.wallpaperSelectorOpen = false;
        openFile(path);
    }
    function openFile(path) {
        Qt.openUrlExternally(_fileUrl(path));
    }
    function showSavedInFolder(src) {
        const path = savedPath(src);
        if (!path)
            return;
        GlobalStates.wallpaperSelectorOpen = false;
        showInFolder(path);
    }
    // Its folder in the file manager, the file selected (FileManager1: Dolphin, Nautilus, …), else just the folder
    function showInFolder(path) {
        Quickshell.execDetached(["sh", "-c", 'busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 org.freedesktop.FileManager1 ShowItems ass 1 "$1" "" >/dev/null 2>&1 || xdg-open "$2"',
                                 "sh", _fileUrl(path), _fileUrl(path.replace(/\/[^/]*$/, ""))]);
    }

    // Already in your library: saved files end in _<the photo's id>.<ext> (see the bridge's save_path)
    property var _savedIds: ({})
    Component.onCompleted: _scanSaved()   // the sidebar's Saved badges need it before the picker opens
    function _photoId(path) {
        return path.split("/").pop().split("_").pop().replace(/\.[^.]*$/, "");
    }
    function _scanSaved() {
        savedScan.running = false;
        savedScan.running = true;
    }
    Process {
        id: savedScan
        command: ["find", root.kpoppingDir, "-type", "f", "-not", "-name", "*.part"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ids = {};
                for (const path of text.split("\n"))
                    if (path)
                        ids[root._photoId(path)] = path;
                root._savedIds = ids;
            }
        }
    }
    // the photo's file in your library, "" if it isn't saved (Saved only results carry it as "local")
    function savedPath(src) {
        return source === "youtube" ? "" : savedPathOf(bySrc[src] || (src === previewSrc ? previewPhoto : null));
    }
    // same for a bridge photo itself (the sidebar's K-pop tab)
    function savedPathOf(p) {
        return !p ? "" : p.local || (p.save ? _savedIds[_photoId(p.save)] || "" : "");
    }
    function isSaved(src) {
        return savedPath(src) !== "";
    }
    property string shownQuery: ""     // query the current photos belong to
    property string _shownKey: ""
    property string _shownSort: "hot"
    property bool _shownSaved: false
    property string _shownRange: "|"   // category | date range of the shown photos
    property int _shownPages: 0
    property var thumbs: ({})          // src -> image URL (cached file, or a fallback)
    property int pages: 1
    property bool hasMore: false
    property bool appending: false     // the next photos update only adds a page (the grid keeps its scroll)
    property int _autoPages: 0
    // a strict filter can leave a page nearly empty: fetch a few more on its own
    function _topUp() {
        if (photos.length < 28 && hasMore && _autoPages < 3) {
            _autoPages++;
            Qt.callLater(loadMore);
        }
    }
    readonly property var bySrc: {
        const m = Object.assign({}, externalPhotos);
        for (const p of photos)
            m[p.src] = p;
        return m;
    }

    // ── preview from the sidebar's K-pop tab ─────────────────────────────
    // Its photos come from the same bridge search, so the picker's own preview/Keep/Back handle them:
    // open the picker straight into its preview strip, and bring the sidebar back when you're done.
    property var externalPhotos: ({})
    property bool _fromSidebar: false
    function previewFromSidebar(photo) {
        if (!photo || !photo.src || fetcher.running)
            return;
        externalPhotos = Object.assign({}, externalPhotos, { [photo.src]: photo });
        _fromSidebar = true;
        GlobalStates.sidebarLeftOpen = false;
        GlobalStates.wallpaperSelectorOpen = true;
        Qt.callLater(() => root.preview(photo.src));   // once the picker's window (and its strip) exists
    }
    onPreviewActiveChanged: {
        if (previewActive || !_fromSidebar)
            return;
        _fromSidebar = false;   // kept (applied) or Back: close the picker, back to the sidebar
        // after the apply that ended the preview has run: closing the picker drops the preview it reads
        Qt.callLater(() => {
            GlobalStates.wallpaperSelectorOpen = false;
            GlobalStates.sidebarLeftOpen = true;
        });
    }
    property string _query: ""

    function search(query) {
        // typing in My playlist goes back to searching
        if (source === "youtube" && (ytListView || ytQueueView) && query.trim() && query.trim() !== _query)
            filters = filters.filter(f => f !== "yt:playlist" && f !== "yt:queue");
        _query = query.trim();
        if (_query) {
            const q = Object.assign({}, _lastQueries);
            q[source] = _query;
            _lastQueries = q;
        }
        if (_query !== shownQuery) {
            // don't leave the old idol's photos up while the new search runs
            photos = [];
            thumbs = {};
            shownQuery = "";
            entity = null;
            candidates = [];
            entityKey = "";
            pages = 1;
            hasMore = false;
            _autoPages = 0;
            error = "";
            progress = "";
            searching = _query !== "" || _savedOnly;
            filters = filters.filter(f => !f.startsWith("entity:"));
        }
        debounce.restart();
    }

    // The grid calls this when it is scrolled to the end.
    function loadMore() {
        if (!hasMore || searchProc.running || !shownQuery || shownQuery !== _query)
            return;
        pages++;
        _run();
    }

    function _stale() {
        return searchProc.query !== _query || searchProc.key !== _key || searchProc.pages !== pages;
    }

    function _screen() {
        const m = Hyprland.focusedMonitor;
        return m && m.width ? m.width + "x" + m.height : "";
    }

    function _run() {
        if (searchProc.running) {
            if (_stale())
                searchProc.running = false;   // stop the old search; onExited starts the newest one
            return;
        }
        if (source === "youtube" && (ytListView || ytQueueView)) {
            _ytShowList(ytQueueView ? ytQueue.concat(ytComing) : ytPlaylist);
            return;
        }
        if (!_query && !_savedOnly || (_query === shownQuery && _key === _shownKey && pages === _shownPages && !error)) {
            searching = false;   // nothing to do, or these results are already showing
            return;
        }
        searching = true;
        searchProc.query = _query;
        searchProc.key = _key;
        searchProc.pages = pages;
        searchProc.command = source === "youtube" ? ["python3", bridge, "yt", _query, "--pages", String(pages)]
            : searchCommand(_query, pages, filters, entityKey);
        searchProc.running = true;
    }

    // The bridge search for a query and a list of filter chips (the picker's, or the sidebar's own)
    function searchCommand(query, pages, list, key) {
        const any = types => list.filter(f => types.includes(f)).join(",");
        const one = prefix => (list.find(f => f.startsWith(prefix)) || prefix).slice(prefix.length);
        const cat = one("cat:"), since = one("since:");
        return ["python3", bridge, "search", query, "--orient", any(["landscape", "portrait", "square"]), "--res", any(["sd", "hd", "fhd", "2k", "4k", "8k"]), "--pages", String(pages)]
            .concat(key ? ["--entity", key] : [], list.includes("tagged") ? ["--tagged"] : [], ["--sort", one("sort:") || "hot"],
                    cat ? ["--category", cat] : [], since ? ["--since", since] : [],
                    ["--screen", _screen()], list.includes("fills") ? ["--fills"] : [],
                    list.includes("saved") ? ["--saved", kpoppingDir] : []);
    }
    // A chip clicked in a filter list: sort is one of three, date range / category one or none, the rest toggle
    function nextFilters(list, type) {
        if (type.startsWith("sort:"))
            return list.filter(f => !f.startsWith("sort:")).concat([type]);
        const prefix = ["since:", "cat:"].find(p => type.startsWith(p));
        const rest = list.filter(f => f !== type && !(prefix && f.startsWith(prefix)));
        return list.includes(type) ? rest : rest.concat([type]);
    }

    Timer {
        id: debounce
        interval: 500
        onTriggered: root._run()
    }

    Process {
        id: searchProc
        property string query: ""
        property string key: ""
        property int pages: 1
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (d.thumb !== undefined) {
                    const t = Object.assign({}, root.thumbs);
                    t[d.thumb] = d.url;
                    root.thumbs = t;
                    return;
                }
                if (d.query !== root._query)
                    return;   // stale: a newer search is queued
                if (d.progress !== undefined) {
                    root.progress = d.progress + "/" + d.total;
                    return;
                }
                if (d.key !== root._key || d.pages !== root.pages)
                    return;
                root.searching = false;
                root.progress = "";
                root.error = d.status === "ok" ? "" : (d.message || "Search failed");
                const t = {};
                for (const p of d.photos || [])
                    if (p.thumb)
                        t[p.src] = p.thumb;
                root.appending = d.pages > 1 && root.photos.length > 0;
                root.thumbs = t;
                root.entity = d.entity || null;
                root.candidates = d.candidates || [];
                root.related = d.related || [];
                root.hasMore = !!d.more;
                root.photos = d.photos || [];
                root._ytShownKey = "";
                root._shownList = !!d.list;
                root.shownQuery = d.query;
                root._shownKey = d.key;
                root._shownPages = d.pages;
                if (d.status === "ok" && d.query)
                    root._remember(d.query);
                // show the picked match as the active chip (no new search: it's the default pick)
                if (root.entity && root.candidates.length && !root.filters.includes("entity:" + root.entity.key))
                    root.filters = root.filters.filter(f => !f.startsWith("entity:")).concat(["entity:" + root.entity.key]);
            }
        }
        onExited: {
            if (root._stale()) {
                Qt.callLater(root._run);
            } else {
                root.searching = false;
                if (root.error === "" && root.shownQuery === root._query)
                    root._topUp();
            }
        }
    }

    // ── recent searches (kpopping: <cache>/recent.json, YouTube: in its json) ──
    property var kpRecent: []
    readonly property var recent: source === "youtube" ? ytRecent : kpRecent
    function _remember(query, src) {   // src: "kpopping" for the sidebar's searches, else the picker's source
        const yt = (src || source) === "youtube";
        const list = yt ? ytRecent : kpRecent;
        const next = [query].concat(list.filter(q => q.toLowerCase() !== query.toLowerCase())).slice(0, 8);
        if (JSON.stringify(next) === JSON.stringify(list))
            return;
        if (yt) {
            ytRecent = next;
            _ytSave();
        } else {
            kpRecent = next;
            recentFile.setText(JSON.stringify(next));
        }
    }
    FileView {
        id: recentFile
        path: root.cacheDir + "recent.json"
        printErrors: false
        onLoaded: {
            try {
                root.kpRecent = JSON.parse(text()) || [];
            } catch (e) {}
        }
    }

    // ── save ────────────────────────────────────────────────────────────
    function apply(src) {
        const photo = bySrc[src] || (src === previewSrc ? previewPhoto : null);
        if (!photo || fetcher.running)
            return;
        const path = savedPath(src) || kpoppingDir + "/" + photo.save;
        const fromPreview = src === previewSrc && previewPath ? previewPath : "";
        if (fromPreview)
            WallpaperFit.move(fromPreview, path);   // keeps the fit picked while previewing
        if (savedPath(src))
            _setWallpaper(path);
        else
            _fetch(src, path);
    }

    function _setWallpaper(path) {
        // End the preview first: applying closes the picker right away, and its close handler would
        // otherwise take this for Back and remake the old wallpaper's colours.
        _clearPreview();
        // Apply, then drop the preview image: the background goes straight from the preview to the
        // saved copy (same picture) instead of flashing back to your old wallpaper in between.
        Wallpapers.apply(path, Appearance.m3colors.darkmode);
        Wallpapers.stopPreview();
    }

    // ── desktop preview ─────────────────────────────────────────────────
    property string previewSrc: ""
    property var previewPhoto: null
    property string previewPath: ""    // the file the background shows as the preview
    property int _returnWorkspace: -1
    property int _previewWorkspace: -1
    readonly property bool previewActive: previewSrc !== ""
    readonly property bool previewPending: previewSrc !== "" && previewPath === ""   // downloading it

    function preview(src) {
        if (!src || fetcher.running || !bySrc[src])
            return;
        // every preview, not just the first: you may have gone back to your windows meanwhile
        const here = _workspace();
        const empty = _emptyWorkspace();
        if (empty > 0 && empty !== here) {
            _returnWorkspace = here;
            _previewWorkspace = empty;
            _wsTries = 0;
            wsSwitch.restart();
        } else if (here !== _previewWorkspace) {
            _returnWorkspace = -1;   // already on an empty workspace of your own: stay there after
            _previewWorkspace = -1;
        }
        previewSrc = src;
        previewPhoto = bySrc[src];
        const local = savedPath(src);
        if (local) {   // already in your library: show that file, nothing to download
            previewPath = local;
            Wallpapers.startPreview(local);
            _previewColors(local);
        } else {
            previewPath = "";
            _fetch(src, "");
        }
    }

    function savePreview() {
        if (!previewPath)
            return;
        apply(previewSrc);
        _goBack();
    }

    function discardPreview() {
        if (!previewActive)
            return;
        _restoreColors();
        if (previewPath.startsWith(cacheDir))   // a saved file keeps its fit
            WallpaperFit.move(previewPath, "");
        if (previewPath.startsWith(cacheDir))
            WidgetPositions.move(previewPath, "");   // spots set on a preview you went Back from
        Wallpapers.stopPreview();
        _clearPreview();
        _goBack();
    }

    // The colour scheme follows the preview: switchwall.sh --noswitch makes colours from an image
    // without changing the wallpaper. Back (or closing the picker) makes them from your wallpaper
    // again; Keep applies the photo, which makes its colours anyway.
    property bool _colorsPreviewed: false
    function _previewColors(path) {
        _colorsPreviewed = true;
        _runColors(["--image", path, "--noswitch"]);
    }
    function _restoreColors() {
        if (!_colorsPreviewed)
            return;
        _colorsPreviewed = false;
        _runColors(["--noswitch"]);   // no image: the wallpaper in config.json
    }
    function _runColors(args) {
        colorProc.running = false;   // a newer preview replaces one still generating
        colorProc.command = [Directories.wallpaperSwitchScriptPath, "--mode", Appearance.m3colors.darkmode ? "dark" : "light"].concat(args);
        colorProc.running = true;
    }
    Process {
        id: colorProc
    }

    function _clearPreview() {
        _colorsPreviewed = false;
        previewSrc = "";
        previewPhoto = null;
        previewPath = "";
    }

    function _goBack() {
        // only if you're still on the preview workspace
        if (_previewWorkspace > 0 && _returnWorkspace > 0 && _workspace() === _previewWorkspace)
            _focusWorkspace(_returnWorkspace);
        _previewWorkspace = -1;
        _returnWorkspace = -1;
    }

    // The picker closing (Esc, click outside, a wallpaper applied) ends the preview: Wallpapers drops it.
    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (!GlobalStates.wallpaperSelectorOpen && root.previewActive) {
                root._restoreColors();
                if (root.previewPath.startsWith(root.cacheDir))
                    WallpaperFit.move(root.previewPath, "");
                if (root.previewPath.startsWith(root.cacheDir))
                    WidgetPositions.move(root.previewPath, "");
                root._clearPreview();
                root._goBack();
            }
        }
    }

    // switch, then check again: up to 3 tries while something keeps taking you back
    property int _wsTries: 0
    Timer {
        id: wsSwitch
        interval: 250
        onTriggered: {
            if (root._previewWorkspace <= 0 || root._workspace() === root._previewWorkspace || root._wsTries >= 3)
                return;
            root._wsTries++;
            root._focusWorkspace(root._previewWorkspace);
            restart();
        }
    }
    function _focusWorkspace(n) {
        Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ workspace = ${n} })`]);
    }
    function _workspace() {
        return Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1;
    }
    // The current workspace if it has no windows, else the lowest-numbered empty one.
    function _emptyWorkspace() {
        const used = {};
        for (const w of Hyprland.toplevels.values)
            if (w.workspace)
                used[w.workspace.id] = true;
        const current = _workspace();
        if (current > 0 && !used[current])
            return current;
        let n = 1;
        while (used[n])
            n++;
        return n;
    }

    // Full-size file into the cache (unless already there), then copied to dest if given.
    // .part names keep half-written files out of the picker (it filters by extension).
    function _fetch(src, dest) {
        error = "";
        downloading = src;
        fetcher.src = src;
        fetcher.cached = cacheDir + "full/" + src.split("/").pop();
        fetcher.dest = dest;
        fetcher.command = _fetchCommand(src, dest);
        fetcher.running = true;
    }
    function _fetchCommand(src, dest) {
        return ["sh", "-c", 'mkdir -p "$(dirname "$1")" && { [ -s "$1" ] || { curl -fsSL --connect-timeout 15 --max-time 120 -A "$4" -o "$1.part" "$2" && mv "$1.part" "$1" || { rm -f "$1.part"; exit 1; }; }; } && touch "$1" && ' + '{ [ -z "$3" ] || { mkdir -p "$(dirname "$3")" && cp "$1" "$3.part" && mv "$3.part" "$3"; }; }', "sh", cacheDir + "full/" + src.split("/").pop(), src, dest, "end4-pc-kpopping/1.0 (+https://github.com/POSiTiiiV/ambxst-mods)"];
    }

    // The sidebar's Download: into the library without applying it. A process each (the picker's fetcher
    // may be busy), owned here so closing the sidebar or clearing its results doesn't kill it.
    function download(photo) {
        if (!photo || !photo.save)
            return;
        const dest = kpoppingDir + "/" + photo.save;
        downloadComponent.createObject(root, { dest: dest, command: _fetchCommand(photo.src, dest) }).running = true;
    }
    Component {
        id: downloadComponent
        Process {
            id: dl
            property string dest: ""
            onExited: code => {
                root._scanSaved();   // its Saved badge
                Quickshell.execDetached(["notify-send", code === 0 ? Translation.tr("Download complete") : Translation.tr("Download failed"), dl.dest, "-a", "Shell"]);
                dl.destroy();
            }
        }
    }

    Process {
        id: fetcher
        property string src: ""
        property string cached: ""
        property string dest: ""
        stderr: StdioCollector {
            id: fetchErr
        }
        onExited: code => {
            root.downloading = "";
            if (code !== 0) {
                root.error = "Download failed: " + (fetchErr.text.trim() || "curl exit " + code);
                if (src === root.previewSrc)
                    root.discardPreview();
            } else if (dest) {
                root._scanSaved();
                root._setWallpaper(dest);
            } else if (src === root.previewSrc) {
                root.previewPath = cached;
                Wallpapers.startPreview(cached);
                root._previewColors(cached);
            }
        }
    }

    // ── YouTube wallpaper ──────────────────────────────────────────────
    readonly property string ytQuality: Config.options.wallpaperSelector.kpoppingYtQuality   // auto (screen height) | best | 2160 | 1440 | 1080 | 720
    readonly property real ytCacheGb: Config.options.wallpaperSelector.kpoppingYtCacheGb
    property var ytPlaylist: []         // [{id, title, channel, duration}]
    property var ytRecent: []
    property bool ytMuted: false
    property bool _shownList: false     // the grid shows a pasted playlist link
    property string _ytShownKey: ""     // the My playlist / Up next view _ytShowList showed last
    property bool ytPlaying: false
    property bool ytLoading: false      // a video is downloading before it can play
    property string ytVideoId: ""
    property string ytTitle: ""
    property bool ytPaused: false
    readonly property string _ytSocket: runtimeDir + "/kpopping-mpv.sock"
    readonly property string _ytFifo: runtimeDir + "/kpopping-stream"
    readonly property string _ytOptionsFile: `${Directories.shellConfig}/kpopping-youtube.json`
    // stops the player and the feeder (they ignore SIGTERM while stuck: SIGKILL after)
    readonly property string _ytKill: 'for p in "^mpvpaper .*kpopping-mpv.sock" "^python3 .*kpopping_bridge.py yt-player"; do pkill -f "$p"; done; sleep 0.3; for p in "^mpvpaper .*kpopping-mpv.sock" "^python3 .*kpopping_bridge.py yt-player"; do pkill -9 -f "$p"; done; '
    readonly property bool _ytLoop: filters.includes("yt:loop")
    readonly property bool _ytShuffle: filters.includes("yt:shuffle")
    readonly property bool _ytAutoplay: filters.includes("yt:autoplay")

    function ytInPlaylist(id) {
        return ytPlaylist.some(e => e.id === id);
    }

    function ytTogglePlaylist(src) {
        const p = bySrc[src];
        if (!p)
            return;
        ytPlaylist = ytInPlaylist(p.id) ? ytPlaylist.filter(e => e.id !== p.id)
            : ytPlaylist.concat([{ id: p.id, title: p.title, channel: p.channel, duration: p.duration }]);
        _ytSave();
        if (ytListView) {
            _shownKey = "";
            _run();
        }
    }

    // ── Up next (Ctrl+click): popped by the feeder. The runtime dir is emptied by a new session. ──
    property var ytQueue: []   // [{id, title, channel, duration, url}]
    readonly property string _ytUpnextFile: runtimeDir + "/kpopping-upnext.json"
    function ytQueued(id) {
        return ytQueue.some(e => e.id === id);
    }
    function ytQueueToggle(src) {
        const p = bySrc[src];
        if (!p)
            return;
        if (ytQueued(p.id)) {
            _ytSetQueue(ytQueue.filter(e => e.id !== p.id));
        } else if (!ytPlaying) {
            ytPlay(src);   // nothing playing: "play next" means now
        } else {
            _ytSetQueue(ytQueue.concat([{ id: p.id, title: p.title, channel: p.channel, duration: p.duration, url: "https://www.youtube.com/watch?v=" + p.id }]));
        }
    }
    // ── what the list plays after the current video (Autoplay's Mix / playlist), from the feeder ──
    property var ytComing: []   // [{url, title, channel, coming: true, listIndex}]
    readonly property string _ytComingFile: runtimeDir + "/kpopping-coming.json"
    readonly property string _ytJumpFile: runtimeDir + "/kpopping-jump.json"
    FileView {
        path: root._ytComingFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const list = (JSON.parse(text()) || []).map(e => Object.assign({}, e, { coming: true, listIndex: e.i }));
                if (JSON.stringify(list) !== JSON.stringify(root.ytComing)) {
                    root.ytComing = list;
                    if (root.ytQueueView) {
                        root._shownKey = "";
                        root._run();
                    }
                }
            } catch (e) {}
        }
    }
    // An autoplay video picked in Up next: the feeder continues the list from it.
    function ytJump(listIndex) {
        if (!ytPlaying || listIndex === undefined)
            return;
        Quickshell.execDetached(["sh", "-c", 'printf \'{"i": %s}\' "$1" > "$2" && pkill -USR1 -f "^python3 .*kpopping_bridge.py yt-player"',
                                 "sh", String(listIndex), _ytJumpFile]);
    }
    // Up next is one list: queued videos (always first), then the autoplay ones.
    // Moves a card earlier (-1) / later (+1); returns how far the card moved in the grid (0, ±1).
    function ytQueueMove(src, delta) {
        const p = bySrc[src];
        if (!p)
            return 0;
        if (p.coming) {
            const at = ytComing.findIndex(e => e.listIndex === p.listIndex);
            if (delta < 0 && at === 0) {   // the first autoplay video, moved up: into the queue
                _ytSetQueue(ytQueue.concat([{ id: p.id, title: p.title, channel: p.channel, duration: p.duration, url: "https://www.youtube.com/watch?v=" + p.id }]));
                _ytListCommand({ remove: p.listIndex, id: p.id });   // so it doesn't play twice
                return 0;
            }
            if (delta > 0 && at === ytComing.length - 1)
                return 0;
            _ytListCommand({ move: p.listIndex, delta: delta, id: p.id });
            return delta;
        }
        const from = ytQueue.findIndex(e => e.id === p.id), to = from + delta;
        if (from < 0 || to < 0 || to >= ytQueue.length)
            return 0;   // queued videos stay ahead of the autoplay ones
        const list = ytQueue.slice();
        list.splice(to, 0, list.splice(from, 1)[0]);
        _ytSetQueue(list);
        return delta;
    }

    function ytQueueRemove(src) {
        const p = bySrc[src];
        if (!p)
            return;
        if (p.coming) {
            ytComing = ytComing.filter(e => e.listIndex !== p.listIndex);
            if (ytQueueView) {
                _shownKey = "";
                _run();
            }
            _ytListCommand({ remove: p.listIndex, id: p.id });
        } else {
            _ytSetQueue(ytQueue.filter(e => e.id !== p.id));
        }
    }
    // edits to the feeder's list (Autoplay's Mix / playlist), applied within half a second
    readonly property string _ytCommandsFile: runtimeDir + "/kpopping-commands.jsonl"
    function _ytListCommand(command) {
        if (!ytPlaying)
            return;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$2" >> "$1"', "sh", _ytCommandsFile, JSON.stringify(command)]);
    }
    function isDimmed(src) {   // autoplay cards in Up next
        return source === "youtube" && !!(bySrc[src] && bySrc[src].coming);
    }

    // ↻ New Mix: the autoplay part of Up next becomes YouTube's Mix for the video playing now (your queue stays)
    function ytRemix() {
        if (!ytPlaying)
            return;
        ytComing = [];
        if (ytQueueView) {
            _shownKey = "";
            _run();
        }
        _ytListCommand({ remix: true });
    }

    function _ytSetQueue(list) {
        ytQueue = list;
        upnextFile.setText(JSON.stringify(list));
        if (ytQueueView) {
            _shownKey = "";
            _run();
        }
    }
    FileView {
        id: upnextFile
        path: root._ytUpnextFile
        watchChanges: true   // the feeder takes videos off the front
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const list = JSON.parse(text()) || [];
                if (JSON.stringify(list) !== JSON.stringify(root.ytQueue)) {
                    root.ytQueue = list;
                    if (root.ytQueueView) {
                        root._shownKey = "";
                        root._run();
                    }
                }
            } catch (e) {}
        }
    }

    // ▶ Play My playlist: just your playlist, in order (or shuffled)
    function ytPlayAll() {
        if (!ytPlaylist.length)
            return;
        const queue = ytPlaylist.map(e => ({ url: "https://www.youtube.com/watch?v=" + e.id, title: e.title, channel: e.channel }));
        const startIdx = _ytShuffle ? Math.floor(Math.random() * queue.length) : 0;
        _ytLaunch(queue, startIdx, false, queue[startIdx].title, { videoId: ytPlaylist[startIdx].id });
    }

    function _ytShowList(entries) {
        const list = entries.map(e => {
            const id = e.id || ((e.url || "").match(/v=([\w-]{11})/) || [])[1] || "";
            // autoplay entries get their own src, so a video both queued and coming up stays two cards
            return { src: "https://www.youtube.com/watch?v=" + id + (e.coming ? "#autoplay" + e.listIndex : ""), id: id,
                     title: e.title, channel: e.channel, duration: e.duration, coming: !!e.coming, listIndex: e.listIndex,
                     thumb: "https://i.ytimg.com/vi/" + id + "/mqdefault.jpg" };
        });
        const t = {};
        for (const p of list)
            t[p.src] = p.thumb;
        thumbs = t;
        appending = photos.length > 0 && _shownList && _ytShownKey === _key;   // same view updated: keep the scroll
        _ytShownKey = _key;
        photos = list;
        _shownList = true;
        hasMore = false;
        error = "";
        searching = false;
        shownQuery = _query;
        _shownKey = _key;
        _shownPages = pages;
    }

    // Play the clicked video. In My playlist or a pasted playlist: the whole list from there.
    // A search result: that video, or with Autoplay, YouTube's Mix of related videos after it.
    function ytPlay(src) {
        const p = bySrc[src];
        if (!p)
            return;
        let queue, start = 0, mix = false;
        const extra = { videoId: p.id };
        if (ytQueueView) {   // Up next: play this one now, keep remaining queued + coming list
            _ytSetQueue(ytQueue.filter(e => e.id !== p.id));
            const rest = ytComing.map(e => ({ url: "https://www.youtube.com/watch?v=" + (e.id || ""), title: e.title, channel: e.channel }));
            queue = [{ url: src, title: p.title, channel: p.channel }].concat(rest);
            if (!rest.length)
                mix = _ytAutoplay;
            else
                extra.topup = _ytAutoplay;
        } else if (_shownList) {
            queue = photos.map(x => ({ url: x.src, title: x.title, channel: x.channel }));
            start = Math.max(0, photos.findIndex(x => x.src === src));
        } else {
            mix = _ytAutoplay;
            queue = [{ url: src, title: p.title, channel: p.channel, mix: "https://www.youtube.com/watch?v=" + p.id + "&list=RD" + p.id }];
        }
        _ytLaunch(queue, start, mix, p.title, extra);
    }

    function _ytLaunch(queue, start, mix, title, extra) {
        ytStopCleanup.stop();
        ytResume = null;
        // auto-safe: decoders that can draw directly; display-resample + interpolation: even motion
        // for 60 fps video on a high-refresh screen. keep-open (no pause): the last frame stays up while
        // the feeder loads the next file. load-scripts=no: no second MPRIS player from an mpv plugin.
        const opts = ["hwdec=auto-safe", "video-sync=display-resample", "interpolation", "tscale=oversample", "no-osc", "panscan=1.0",
                      "keep-open=yes", "keep-open-pause=no", "load-scripts=no",
                      "input-ipc-server=" + _ytSocket, "ytdl=no", "idle=yes", "mute=" + (ytMuted ? "yes" : "no")].join(" ");
        const extraClean = Object.assign({}, extra || {});
        const initVid = extraClean.videoId || "";
        delete extraClean.videoId;
        const job = JSON.stringify(Object.assign({ fifo: _ytFifo, format: _ytFormat(), options: _ytOptionsFile, upnext: _ytUpnextFile,
                                                   state: _ytStateFile, coming: _ytComingFile, jump: _ytJumpFile, commands: _ytCommandsFile,
                                                   output: "", start: start, mix: mix, queue: queue,
                                                   mpv_opts: opts, cache_gb: ytCacheGb || 2 }, extraClean));
        _ytStopping = false;
        ytTitle = title;
        ytVideoId = initVid;
        ytLoading = true;
        // replace a running player; the feeder starts mpvpaper once the first video is ready.
        // setsid: both keep running across shell reloads
        ytLauncher.command = ["sh", "-c", _ytKill
            + 'rm -f "$4" "$5"; printf "[]" > "$6"; '
            + 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"; '
            + 'setsid -f python3 "$3" yt-player "$1" >/dev/null 2>&1',
            "sh", cacheDir + "yt-queue.json", job, bridge, _ytJumpFile, _ytCommandsFile, _ytComingFile];
        ytLauncher.running = true;
        GlobalStates.wallpaperSelectorOpen = false;
    }

    // yt-dlp format: at most the screen's height (auto) or the cap, preferring VP9 then H.264 over
    // AV1 at that size: many GPUs decode VP9/H.264 in hardware but not AV1.
    function _ytFormat() {
        let cap = 0;
        if (ytQuality === "auto") {
            for (const m of Hyprland.monitors.values)
                cap = Math.max(cap, Math.min(m.width || 0, m.height || 0));
        } else if (ytQuality !== "best") {
            cap = parseInt(ytQuality) || 0;
        }
        const h = cap > 0 ? "[height<=?" + cap + "]" : "";
        return ["bestvideo" + h + "[vcodec^=vp09]+bestaudio", "bestvideo" + h + "[vcodec^=avc1]+bestaudio",
                "bestvideo" + h + "+bestaudio", "best" + h, "best"].join("/");
    }

    // Stop hides the video: the feeder saves video, position and list (SIGHUP), then the player
    // closes; ⏵ Resume continues there. Kept in $XDG_RUNTIME_DIR: survives a shell reload, a new session forgets it.
    function ytStop() {
        _ytStopping = true;
        ytLoading = false;
        if (!ytPlaying)
            ytWatch.running = false;
        Quickshell.execDetached(["pkill", "-HUP", "-f", "^python3 .*kpopping_bridge.py yt-player"]);
        ytStopCleanup.restart();
    }
    Timer {
        id: ytStopCleanup
        interval: 1500   // whatever didn't close by itself (an older or stuck feeder)
        onTriggered: {
            Quickshell.execDetached(["sh", "-c", root._ytKill + 'rm -f "$1"', "sh", root._ytFifo]);
            ytStateFile.reload();   // the hide's saved state, even if the watcher never connected
        }
    }

    property var ytResume: null   // {queue, i, from_list, item, seek, output}
    readonly property string _ytStateFile: runtimeDir + "/kpopping-state.json"

    function ytResumePlay() {
        const st = ytResume;
        if (!st || !st.queue)
            return;
        const title = st.item && st.item.title ? st.item.title : "";
        const vidMatch = st.item && st.item.url ? st.item.url.match(/(?:v=|youtu\.be\/|\/shorts\/)([\w-]{11})/) : null;
        _ytLaunch(st.queue, st.i || 0, false, title,
                  { first_item: st.from_list ? null : st.item, from_list: !!st.from_list, seek: st.seek || 0, topup: !!st.topup, videoId: vidMatch ? vidMatch[1] : "" });
    }

    FileView {
        id: ytStateFile
        path: root._ytStateFile
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (d.hidden && !root.ytPlaying)
                    root.ytResume = d;
            } catch (e) {}
        }
    }
    function ytToggleMute() {
        ytMuted = !ytMuted;
        _ytSave();
    }
    onYtMutedChanged: if (ytPlaying) _ytCommand(["set_property", "mute", ytMuted])
    function ytNext() {
        Quickshell.execDetached(["pkill", "-USR1", "-f", "^python3 .*kpopping_bridge.py yt-player"]);
    }
    function ytTogglePause() {
        _ytCommand(["cycle", "pause"]);
    }
    function _ytCommand(command) {
        Quickshell.execDetached(["python3", bridge, "mpv", JSON.stringify(command)]);
    }

    // Loop / Shuffle chips also change the video that's playing: the feeder re-reads them before every video.
    property string _ytOptionsSaved: ""
    function _ytOptionsChanged() {
        const now = [_ytLoop, _ytShuffle, _ytAutoplay].join();
        if (now === _ytOptionsSaved)
            return;
        _ytOptionsSaved = now;
        if (ytLoaded)
            _ytSave();
    }

    Process {
        id: ytLauncher
        onExited: watchRestart.restart()
    }
    Timer {
        id: watchRestart
        interval: 400
        onTriggered: {
            ytWatch.running = false;
            ytWatch.command = ["python3", root.bridge, "mpv-watch"];
            ytWatch.running = true;
        }
    }
    // Follows the player (also one that survived a reload): title, pause; ends when it quits.
    Process {
        id: ytWatch
        command: ["python3", root.bridge, "mpv-watch", "--no-wait"]
        running: true   // pick up a YouTube wallpaper still playing from before a reload
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    return;
                }
                root.ytPlaying = true;
                if (d.prop === "media-title" && d.value)
                    root.ytTitle = d.value;
                else if (d.prop === "pause")
                    root.ytPaused = !!d.value;
                else if (d.prop === "user-data/kpopping/loading")
                    root.ytLoading = !!d.value;
                else if (d.prop === "user-data/kpopping/id")
                    root.ytVideoId = d.value || "";
            }
        }
        onExited: {
            root.ytPlaying = false;
            root.ytLoading = false;
            root.ytPaused = false;
            ytStateFile.reload();
        }
    }

    // Choosing any other wallpaper stops the video (switchwall.sh also kills every mpvpaper);
    // stopping first lets the feeder save where it was, for ⏵ Resume.
    property bool _ytStopping: false
    Connections {
        target: Wallpapers
        function onChanged() {
            if ((root.ytPlaying || root.ytLoading) && !root._ytStopping)
                root.ytStop();
        }
    }

    // <shell config>/kpopping-youtube.json: My playlist, chip states, mute, recent searches
    property bool ytLoaded: false
    function _ytSave() {
        ytFile.setText(JSON.stringify({ playlist: ytPlaylist, recent: ytRecent, muted: ytMuted,
                                        loop: _ytLoop, shuffle: _ytShuffle, autoplay: _ytAutoplay }, null, 2) + "\n");
    }
    FileView {
        id: ytFile
        path: root._ytOptionsFile
        printErrors: false
        watchChanges: true   // the settings window may change "muted"
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.ytPlaylist = d.playlist || [];
                root.ytRecent = d.recent || [];
                root.ytMuted = d.muted === true;
                const chips = (d.loop ? ["yt:loop"] : []).concat(d.shuffle ? ["yt:shuffle"] : [], d.autoplay !== false ? ["yt:autoplay"] : []);
                root.filters = root.filters.filter(f => !["yt:loop", "yt:shuffle", "yt:autoplay"].includes(f)).concat(chips);
            } catch (e) {}
            root.ytLoaded = true;
        }
        onLoadFailed: {
            root.filters = root.filters.concat(["yt:autoplay"]);   // first run: Autoplay on
            root.ytLoaded = true;
        }
    }
}
