import Quickshell
import Quickshell.Io
import QtCore
import QtQml
import qs.settings

pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root

    readonly property string wallpaperDir: WallpaperEngine.dir
    property string scheme: "material"
    property string theme: "dark"

    property string currentSearchText: ""
    property string _pendingDownloadPath: ""
    property string downloadingWallpaperId: ""
    // 0..1 while a download runs (from curl's progress bar).
    property real downloadProgress: 0
    property string downloadError: ""

    // Where a result is (or would be) saved.
    function savePathFor(wallpaper) {
        const ext = wallpaper.fullUrl.split('.').pop().split('?')[0] || "jpg"
        return root.wallpaperDir + "/" + wallpaper.id + "." + ext
    }

    // ── Online / Wallhaven ──────────────────────────────────────────────────
    // The list shown by the picker: a wallhaven search, or one collection.
    property list<var> onlineWallpapers: []
    property bool isFetchingOnline: false
    property int  onlinePage: 1
    property bool hasMorePages: false
    property string _fetchBuffer: ""
    property bool _discardFetch: false
    // "search", "collection" or "collections" (the account's list).
    property string _fetchKind: "search"
    // What a fetch dropped for a newer one has to start once it stops.
    property var _nextFetch: null
    // Random order pages through one shuffle only with the seed page 1 gave.
    property string _seed: ""
    property string onlineError: ""
    // Which list onlineWallpapers holds: "search" or "collection".
    property string listSource: "search"

    // Relevance needs something to be relevant to; browsing without a
    // search is the toplist, like wallhaven.cc's own front page.
    readonly property string effectiveSorting: SettingsConfig.wallhavenSorting === "relevance" && currentSearchText.length === 0
        ? "toplist" : SettingsConfig.wallhavenSorting

    // ── Your wallhaven collections ──────────────────────────────────────────
    // The API key alone lists them; the username is needed to open one.
    property var collections: []
    property bool isFetchingCollections: false
    property bool collectionsLoaded: false
    property string collectionsError: ""
    property string currentCollection: ""
    property string currentCollectionLabel: ""
    // True while the picker is on the Collections source, so a changed key
    // or username reloads the account instead of the search.
    property bool wantsCollections: false

    // ── Full-resolution cache ─────────────────────────────────────────────
    // Browsing shows thumbnails at once; the full files for the card in
    // front and its neighbours download in the background (one at a time)
    // into a cache on disk, so flipping lands on sharp pictures and
    // coming back to a wallpaper is instant, even in a later session.
    readonly property string fullCacheDir: Quickshell.env("HOME") + "/.cache/quickshell/wallhaven-full"
    // id -> "file://..." for every full file in the cache.
    property var cachedFull: ({})
    property var _fullQueue: []
    property bool _fullDownloading: false
    property string _fullCurrentId: ""
    property string _fullScan: ""

    signal fullCached(string id)

    function cachedFullUrl(wallpaper) {
        return cachedFull[String(wallpaper.id)] || "";
    }

    function _fullCachePath(wallpaper) {
        const ext = wallpaper.fullUrl.split('.').pop().split('?')[0] || "jpg"
        return fullCacheDir + "/" + wallpaper.id + "." + ext
    }

    function requestFull(wallpaper, front) {
        if (!wallpaper || !wallpaper.fullUrl)
            return
        const id = String(wallpaper.id)
        if (cachedFull[id] !== undefined || _fullCurrentId === id)
            return
        if (_fullQueue.some(q => q.id === id))
            return
        const job = { id: id, url: wallpaper.fullUrl, path: _fullCachePath(wallpaper) }
        if (front)
            _fullQueue.unshift(job)
        else
            _fullQueue.push(job)
        _pumpFullQueue()
    }

    // The card in front (first) and its neighbours: anything queued that
    // has fallen out of the neighbourhood is dropped, so fast flipping
    // doesn't leave a trail of downloads nobody is looking at. (One
    // already running finishes into the cache: harmless, and often the
    // very next card.)
    function preloadAround(front, around) {
        const keep = new Set()
        if (front)
            keep.add(String(front.id))
        for (const w of around)
            keep.add(String(w.id))
        _fullQueue = _fullQueue.filter(q => keep.has(q.id))
        if (front)
            requestFull(front, true)
        for (const w of around)
            requestFull(w, false)
    }

    // The set-download fetches this file itself: take it out of the queue
    // so it isn't fetched twice (one already running just finishes).
    function cancelFull(id) {
        id = String(id)
        _fullQueue = _fullQueue.filter(q => q.id !== id)
    }

    function _pumpFullQueue() {
        if (_fullDownloading)
            return
        const job = _fullQueue.shift()
        if (!job)
            return
        _fullDownloading = true
        _fullCurrentId = job.id
        console.log("[ServiceWallpaper] Caching full wallpaper", job.id)
        fullDownloadProc.job = job
        fullDownloadProc.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && curl -L --fail -s \"$2\" -o \"$3.part\" && mv \"$3.part\" \"$3\" || { rm -f \"$3.part\"; exit 1; }",
            "bash", fullCacheDir, job.url, job.path
        ]
        fullDownloadProc.running = true
    }

    function _runFetch(kind, url) {
        if (wallhavenFetcher.running) {
            // Dropped, and this one started when it stops.
            _discardFetch = true
            _nextFetch = { kind: kind, url: url }
            wallhavenFetcher.running = false
            return
        }
        _fetchKind = kind
        _discardFetch = false
        _fetchBuffer = ""
        if (kind === "collections")
            isFetchingCollections = true
        else
            isFetchingOnline = true
        console.log("[ServiceWallpaper] Fetching", kind, "–", url)
        wallhavenFetcher.command = ["curl", "-s", url]
        wallhavenFetcher.running = true
    }

    // ── React to SettingsConfig changes and re-fetch ────────────────────────
    Connections {
        target: SettingsConfig
        function onWallhavenCategoriesChanged() { root.reloadList() }
        function onWallhavenPurityChanged()      { root.reloadList() }
        function onWallhavenSortingChanged()     { root.reloadList() }
        function onWallhavenOrderChanged()       { root.reloadList() }
        function onWallhavenTopRangeChanged()    { root.reloadList() }
        function onWallhavenAtleastChanged()     { root.reloadList() }
        function onWallhavenRatiosChanged()      { root.reloadList() }
        function onWallhavenApiKeyChanged() {
            root.forgetCollections();
            root.afterAccountChange();
        }
        function onWallhavenUsernameChanged() {
            root.forgetCollections();
            root.afterAccountChange();
        }
    }

    function afterAccountChange() {
        if (wantsCollections) {
            currentCollection = "";
            currentCollectionLabel = "";
            listSource = "search";
            fetchCollections();
        } else {
            reloadList();
        }
    }

    // The same search with the new filters, or the collection with the new
    // purity.
    function reloadList() {
        if (listSource === "collection" && currentCollection !== "")
            openCollection(currentCollection, currentCollectionLabel);
        else
            fetchWallhaven(true);
    }

    function forgetCollections() {
        collectionsLoaded = false;
        collections = [];
        collectionsError = "";
    }

    // No fetch at startup: the wallpaper picker asks when its Wallhaven tab
    // is first opened.

    function buildWallhavenUrl(page) {
        const p = []
        const sorting = effectiveSorting
        p.push("categories=" + SettingsConfig.wallhavenCategories)
        p.push("purity="     + SettingsConfig.wallhavenPurity)
        p.push("sorting="    + sorting)
        p.push("order="      + SettingsConfig.wallhavenOrder)
        if (sorting === "toplist")
            p.push("topRange=" + SettingsConfig.wallhavenTopRange)
        if (SettingsConfig.wallhavenAtleast.length > 0)
            p.push("atleast=" + SettingsConfig.wallhavenAtleast)
        if (SettingsConfig.wallhavenRatios.length > 0)
            p.push("ratios=" + SettingsConfig.wallhavenRatios)
        if (currentSearchText.length > 0)
            p.push("q=" + encodeURIComponent(currentSearchText))
        if (sorting === "random" && page > 1 && _seed.length > 0)
            p.push("seed=" + _seed)
        if (SettingsConfig.wallhavenApiKey.trim().length > 0)
            p.push("apikey=" + encodeURIComponent(SettingsConfig.wallhavenApiKey.trim()))
        p.push("page=" + page)
        return "https://wallhaven.cc/api/v1/search?" + p.join("&")
    }

    function buildCollectionUrl(page) {
        const p = []
        p.push("purity=" + SettingsConfig.wallhavenPurity)
        p.push("page=" + page)
        if (SettingsConfig.wallhavenApiKey.trim().length > 0)
            p.push("apikey=" + encodeURIComponent(SettingsConfig.wallhavenApiKey.trim()))
        return "https://wallhaven.cc/api/v1/collections/"
            + encodeURIComponent(SettingsConfig.wallhavenUsername.trim())
            + "/" + encodeURIComponent(currentCollection)
            + "?" + p.join("&")
    }

    function fetchWallhaven(resetPage) {
        if (resetPage) {
            listSource = "search"
            wantsCollections = false
            // Before the list: emptying it looks like reaching its end to
            // the picker, which would fetch the next page (of this search,
            // before its first).
            hasMorePages = false
            onlinePage = 1
            _seed = ""
            onlineWallpapers = []
            onlineError = ""
        } else if (isFetchingOnline) {
            return
        }
        _runFetch("search", buildWallhavenUrl(onlinePage))
    }

    // Back to the search after a collection.
    function openSearch() {
        if (listSource === "search" && (onlineWallpapers.length > 0 || isFetchingOnline))
            return
        fetchWallhaven(true)
    }

    // ── Collections ─────────────────────────────────────────────────────────
    function fetchCollections() {
        const key = SettingsConfig.wallhavenApiKey.trim()
        const user = SettingsConfig.wallhavenUsername.trim()
        if (key.length === 0) {
            collectionsError = onlineError = "Add your Wallhaven API key in the picker's settings to see your collections."
            forgetCollections()
            return
        }
        if (user.length === 0) {
            collectionsError = onlineError = "Add your Wallhaven username in the picker's settings to see your collections."
            forgetCollections()
            return
        }
        collectionsError = ""
        onlineError = ""
        _runFetch("collections", "https://wallhaven.cc/api/v1/collections?apikey=" + encodeURIComponent(key))
    }

    // The Collections source: your account's list, and the first collection
    // (or the one being browsed) in the deck.
    function openCollections() {
        const key = SettingsConfig.wallhavenApiKey.trim()
        const user = SettingsConfig.wallhavenUsername.trim()
        if (key.length === 0 || user.length === 0) {
            // A search still on its way must not land in this list: it
            // would be labelled as a collection. The page flags go first,
            // so emptying the list isn't read by the deck as the end of a
            // list still to be paged through.
            hasMorePages = false
            onlinePage = 1
            listSource = "search"
            abortFetch()
            wantsCollections = true
            collectionErrorFor(key, user)
            onlineWallpapers = []
            currentCollection = ""
            currentCollectionLabel = ""
            return
        }
        wantsCollections = true
        if (collectionsLoaded && collections.length > 0) {
            if (listSource !== "collection" || currentCollection === "")
                openCollection(collections[0].id, collections[0].label)
            return
        }
        if (!isFetchingCollections)
            fetchCollections()
    }

    function collectionErrorFor(key, user) {
        collectionsError = onlineError = key.length === 0
            ? "Add your Wallhaven API key in the picker's settings to see your collections."
            : "Add your Wallhaven username in the picker's settings to see your collections."
    }

    function openCollection(id, label) {
        if (!id)
            return
        wantsCollections = true
        currentCollection = String(id)
        currentCollectionLabel = label || ""
        listSource = "collection"
        hasMorePages = false
        onlinePage = 1
        onlineWallpapers = []
        onlineError = ""
        _runFetch("collection", buildCollectionUrl(1))
    }

    function _parseCollections(json) {
        try {
            const data = JSON.parse(json)
            if (data.error) {
                collectionsError = String(data.error)
                onlineError = "Wallhaven: " + collectionsError
                collections = []
                collectionsLoaded = false
                isFetchingCollections = false
                console.error("[ServiceWallpaper] Wallhaven collections error:", data.error)
                return
            }
            collections = data.data || []
            collectionsLoaded = true
            collectionsError = collections.length === 0 ? "No collections on this account yet." : ""
            onlineError = collections.length === 0 ? collectionsError : ""
            isFetchingCollections = false
            console.log("[ServiceWallpaper] Wallhaven: got", collections.length, "collections")
        } catch (e) {
            const msg = json.trim()
            collectionsError = msg.length > 0 ? msg : "Failed to parse the collections"
            onlineError = collectionsError
            isFetchingCollections = false
            console.error("[ServiceWallpaper] Collections parse error:", e, "| body:", msg)
        }
    }

    // ── Search results ──────────────────────────────────────────────────────
    function _parseWallhavenResults(json) {
        try {
            const data = JSON.parse(json)

            if (data.error) {
                onlineError = data.error
                console.error("[ServiceWallpaper] Wallhaven API error:", data.error)
                isFetchingOnline = false
                return
            }

            const items = data.data || []
            const meta  = data.meta || {}

            const parsed = items.map(item => ({
                id:         item.id,
                thumbUrl:   item.thumbs.large,
                fullUrl:    item.path,
                resolution: item.resolution,
                fileType:   item.file_type,
                fileSize:   item.file_size || 0,
                favorites:  item.favorites || 0,
                // The image's main colours (for the picker's swatch cards).
                colors:     item.colors || []
            }))

            onlineWallpapers = (onlinePage === 1)
                ? parsed
                : [...onlineWallpapers, ...parsed]

            if (onlinePage === 1 && listSource === "search")
                _seed = meta.seed || ""
            hasMorePages = (meta.current_page || 1) < (meta.last_page || 1)
            onlineError = ""
            console.log("[ServiceWallpaper] Wallhaven:", listSource, "got", parsed.length,
                "wallpapers, page", meta.current_page, "/", meta.last_page)
        } catch (e) {
            const msg = json.trim()
            onlineError = msg.length > 0 ? msg : "Failed to parse response"
            console.error("[ServiceWallpaper] Wallhaven parse error:", e, "| body:", msg)
        }
        isFetchingOnline = false
    }

    function fetchNextPage() {
        if (!hasMorePages || isFetchingOnline || isFetchingCollections) return
        onlinePage++
        if (listSource === "collection")
            _runFetch("collection", buildCollectionUrl(onlinePage))
        else
            _runFetch("search", buildWallhavenUrl(onlinePage))
    }

    // Back to a blank search (the picker calls this when it's destroyed, so
    // it opens fresh). A fetch in flight is stopped and its result dropped.
    // Stops whatever is being fetched and drops its result.
    function abortFetch() {
        _nextFetch = null
        if (wallhavenFetcher.running) {
            _discardFetch = true
            wallhavenFetcher.running = false
        }
        _fetchBuffer = ""
        isFetchingOnline = false
        isFetchingCollections = false
    }

    function resetSearch() {
        // Preloads for a list that's gone; one already running finishes
        // into the cache, which stays useful either way.
        _fullQueue = []
        abortFetch()
        _seed = ""
        listSource = "search"
        wantsCollections = false
        // Before the list: emptying it looks like reaching its end to the
        // picker, which would fetch the next page.
        hasMorePages = false
        currentSearchText = ""
        onlineWallpapers = []
        onlinePage = 1
        onlineError = ""
        isFetchingOnline = false
        isFetchingCollections = false
    }

    function updateSearch(searchText) {
        currentSearchText = searchText
        fetchWallhaven(true)
    }

    function downloadAndSetWallpaper(wallpaper) {
        if (_pendingDownloadPath.length > 0) {
            console.warn("[ServiceWallpaper] Download already in progress")
            return
        }
        cancelFull(wallpaper.id)
        const savePath = savePathFor(wallpaper)
        _pendingDownloadPath = savePath
        downloadingWallpaperId = wallpaper.id
        downloadProgress = 0
        downloadError = ""
        console.log("[ServiceWallpaper] Downloading wallpaper", wallpaper.id, "->", savePath)
        // Into a .part file (which the local list ignores) renamed when done,
        // so a half-written image never shows up as a wallpaper.
        wallhavenDownloader.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && curl -L --fail --progress-bar \"$2\" -o \"$3.part\" && mv \"$3.part\" \"$3\" || { rm -f \"$3.part\"; exit 1; }",
            "bash", root.wallpaperDir, wallpaper.fullUrl, savePath
        ]
        wallhavenDownloader.running = true
    }
    // ── End Online ──────────────────────────────────────────────────────────

    // ── Wallhaven processes ─────────────────────────────────────────────────
    Process {
        id: wallhavenFetcher
        stdout: SplitParser {
            onRead: line => { root._fetchBuffer += line }
        }
        onExited: (exitCode) => {
            if (root._discardFetch) {
                root._discardFetch = false
                root.isFetchingOnline = false
                root.isFetchingCollections = false
                root._fetchBuffer = ""
                // The newest request, started now that the old one stopped.
                const next = root._nextFetch
                root._nextFetch = null
                if (next)
                    root._runFetch(next.kind, next.url)
                return
            }
            if (exitCode === 0) {
                if (root._fetchKind === "collections")
                    root._parseCollections(root._fetchBuffer)
                else
                    root._parseWallhavenResults(root._fetchBuffer)
            } else {
                const msg = "Network error — check your connection (curl exit " + exitCode + ")"
                if (root._fetchKind === "collections") {
                    root.collectionsError = msg
                    root.isFetchingCollections = false
                } else {
                    root.onlineError = msg
                    root.isFetchingOnline = false
                }
                console.error("[ServiceWallpaper] Wallhaven curl failed, exit:", exitCode)
            }
            root._fetchBuffer = ""
        }
    }

    Process {
        id: wallhavenDownloader
        // curl's progress bar redraws "###   42.3%" with carriage returns.
        stderr: SplitParser {
            splitMarker: "\r"
            onRead: data => {
                const m = data.match(/([0-9]+(?:\.[0-9]+)?)%/)
                if (m)
                    root.downloadProgress = Math.min(1, parseFloat(m[1]) / 100)
            }
        }
        onExited: (exitCode) => {
            if (exitCode === 0) {
                console.log("[ServiceWallpaper] Download complete:", root._pendingDownloadPath)
                root.downloadProgress = 1
                WallpaperEngine.set(root._pendingDownloadPath)
            } else {
                root.downloadError = "Download failed (curl exit " + exitCode + ")"
                console.error("[ServiceWallpaper] Download failed for:", root._pendingDownloadPath)
            }
            root._pendingDownloadPath = ""
            root.downloadingWallpaperId = ""
        }
    }

    // What's already in the full-resolution cache (from earlier sessions).
    Process {
        id: fullScanProc
        running: true
        command: ["bash", "-c", "mkdir -p \"$1\" && ls \"$1\"", "bash", root.fullCacheDir]
        stdout: SplitParser {
            onRead: line => { root._fullScan += line + "\n" }
        }
        onExited: (exitCode) => {
            if (exitCode !== 0)
                return
            const found = {}
            for (const name of root._fullScan.split("\n")) {
                const clean = name.trim()
                const dot = clean.lastIndexOf(".")
                if (dot > 0)
                    found[clean.substring(0, dot)] = "file://" + root.fullCacheDir + "/" + clean
            }
            root._fullScan = ""
            root.cachedFull = found
            if (Object.keys(found).length > 0)
                console.log("[ServiceWallpaper] Full cache:", Object.keys(found).length, "wallpapers")
        }
    }

    Process {
        id: fullDownloadProc
        property var job: null
        onExited: (exitCode) => {
            const done = job
            job = null
            root._fullDownloading = false
            root._fullCurrentId = ""
            if (done && exitCode === 0) {
                const found = Object.assign({}, root.cachedFull)
                found[done.id] = "file://" + done.path
                root.cachedFull = found
                root.fullCached(done.id)
            } else if (done) {
                console.warn("[ServiceWallpaper] Full-cache download failed for", done.id, "exit", exitCode)
            }
            root._pumpFullQueue()
        }
    }
    // ── End Wallhaven processes ─────────────────────────────────────────────
}
