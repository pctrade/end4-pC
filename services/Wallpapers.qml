import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    function getCleanDirPath(path) {
        if (!path) return "";
        return FileUtils.trimFileProtocol(path.toString()).replace(/\/+$/, "");
    }

    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: getCleanDirPath(folderModel.folder)
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property alias wallpaperModel: wallpaperModel
    property string sortMode: Config.options.wallpaperSelector?.sortMode || "custom"
    onSortModeChanged: debounceFilterTimer.restart()
    property var orderMap: ({})
    property bool orderLoaded: false
    property string searchQuery: ""
    readonly property list<string> extensions: [ // videos: the ones Background.qml plays (switchwall.sh → mpvpaper)
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg", "mp4", "webm", "mkv", "mov", "avi", "gif"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0
    property string previewPath: ""  // Set during arrow navigation; empty by default
    property string confirmedPath: ""  // Holds confirmed path until config catches up

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization

    function startPreview(path) {
        if (!path || path.length === 0) return;
        root.previewPath = path;
    }

    function stopPreview() {
        root.previewPath = "";
    }

    // Executions
    Process {
        id: applyProc
    }
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode, startDir = "") {
        const args = [Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light"];
        if (startDir !== "") {
            args.push("--start-dir", startDir);
        }
        Quickshell.execDetached(args);
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        // A preview shown from a temporary copy (a kpopping photo before Keep) and applied from another file:
        // keep the widget spots you set while previewing.
        if (root.previewPath && root.previewPath !== path && root.previewPath.startsWith(FileUtils.trimFileProtocol(Directories.cache)))
            WidgetPositions.move(root.previewPath, path);
        root.confirmedPath = path;
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path]);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        property var onFileSelected: null
        function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.onFileSelected = onFileSelected
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            if (selectProc.onFileSelected) {
                selectProc.onFileSelected(selectProc.filePath);
            } else {
                root.apply(selectProc.filePath, selectProc.darkMode);
            }
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
        selectProc.select(filePath, darkMode, onFileSelected);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        const count = wallpaperModel.count > 0 ? wallpaperModel.count : folderModel.count;
        if (count === 0) return;
        const randomIndex = Math.floor(Math.random() * count);
        const item = wallpaperModel.count > 0 ? wallpaperModel.get(randomIndex) : null;
        const filePath = item ? item.filePath : folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        if (filePath) root.select(filePath, darkMode);
    }

    // Random wallpaper (picker's Random button, Super+Shift+W, dice button, timed rotation): any file in the
    // chosen folders, subfolders included (none chosen = all of ~/Pictures/Wallpapers), of the chosen file types.
    readonly property string poolRoot: FileUtils.trimFileProtocol(`${Directories.pictures}/Wallpapers`)
    // chosen folders as absolute paths (older entries were top-level folder names of poolRoot)
    readonly property var poolDirs: Persistent.states.wallpaperRandom.folders.map(f => f.startsWith("/") ? f : `${poolRoot}/${f}`)
    property list<string> poolFiles: [] // absolute paths in the chosen folders
    property list<string> poolTopFolders: [] // top-level folders of poolRoot, offered as quick chips
    readonly property int poolCount: poolFiles.filter(p => poolMatches(p)).length
    function fileKind(path) {
        const ext = path.slice(path.lastIndexOf(".") + 1).toLowerCase();
        return ext === "gif" ? "gif" : ["mp4", "webm", "mkv", "mov", "avi"].includes(ext) ? "video" : "image";
    }
    function poolMatches(path) {
        const types = Persistent.states.wallpaperRandom.types;
        return types.length === 0 || types.includes(fileKind(path));
    }
    function poolLabel(dir) { // how a chosen folder is shown: relative to Wallpapers, else to ~
        const home = FileUtils.trimFileProtocol(Directories.home).replace(/\/$/, "");
        return dir.startsWith(poolRoot + "/") ? dir.slice(poolRoot.length + 1) : dir.startsWith(home + "/") ? "~" + dir.slice(home.length) : dir;
    }
    function togglePoolType(value) { // "" = all types
        const f = Persistent.states.wallpaperRandom;
        f.types = value === "" ? [] : f.types.includes(value) ? f.types.filter(v => v !== value) : [...f.types, value];
    }
    function togglePoolDir(dir) { // absolute path; "" = all of Wallpapers
        dir = dir.replace(/\/+$/, "");
        const f = Persistent.states.wallpaperRandom;
        f.folders = dir === "" ? [] : poolDirs.includes(dir) ? poolDirs.filter(d => d !== dir) : [...poolDirs, dir];
        scanPool();
    }
    function scanPool() { poolProc.pick = false; poolProc.running = false; poolProc.running = true; topFoldersProc.running = true; }
    function randomFromPool() { poolProc.pick = true; poolProc.running = false; poolProc.running = true; }
    Process {
        id: topFoldersProc
        command: ["find", root.poolRoot + "/", "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\\n"]
        stdout: StdioCollector {
            onStreamFinished: root.poolTopFolders = text.split("\n").filter(line => line.length > 0 && !line.startsWith(".")).sort()
        }
    }
    Process {
        id: poolProc
        property bool pick: false
        // trailing "/" so symlinked folders are entered too; a folder that no longer exists is just skipped
        command: ["find", ...(root.poolDirs.length ? root.poolDirs : [root.poolRoot]).map(d => d + "/"), "-type", "f", "(",
            ...Array.from(root.extensions).reduce((args, ext, i) => args.concat(i ? ["-o"] : [], ["-iname", `*.${ext}`]), []),
            ")", "-printf", "%p\\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.poolFiles = [...new Set(text.split("\n").filter(line => line.length > 0).map(p => p.replace(/\/\/+/g, "/")))];
                if (!poolProc.pick) return;
                const current = FileUtils.trimFileProtocol(Config.options.background.wallpaperPath ?? "");
                const candidates = root.poolFiles.filter(p => root.poolMatches(p) && p !== current);
                if (candidates.length === 0) {
                    Quickshell.execDetached(["notify-send", "-a", "Wallpaper", Translation.tr("No wallpapers to pick from"), Translation.tr("Nothing matches the Random choices in the wallpaper picker (right-click Random)")]);
                    return;
                }
                root.select(candidates[Math.floor(Math.random() * candidates.length)]);
            }
        }
    }

    function getRandomWallpaperPath(excludePath = "") {
        const count = wallpaperModel.count > 0 ? wallpaperModel.count : folderModel.count;
        if (count === 0) return "";
        const excludeClean = FileUtils.trimFileProtocol(excludePath);
        const candidates = [];
        for (let i = 0; i < count; i++) {
            const item = wallpaperModel.count > 0 ? wallpaperModel.get(i) : null;
            const path = item ? item.filePath : (folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL")));
            if (path && path.length && FileUtils.trimFileProtocol(path) !== excludeClean) {
                candidates.push(path);
            }
        }
        if (candidates.length === 0) return "";
        return candidates[Math.floor(Math.random() * candidates.length)];
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: debounceRebuildTimer.restart()
        onStatusChanged: {
            if (status === FolderListModel.Ready) debounceRebuildTimer.restart();
        }
    }

    onEffectiveDirectoryChanged: {
        debounceRebuildTimer.restart();
        if (root.searching) root.scanNestedFiles();
    }
    onSearchQueryChanged: debounceFilterTimer.restart()

    // Search looks through every subfolder of the current folder, matching folder names too
    // (e.g. "twice mina"), not only the files directly in it. Rescanned at the start of each search.
    readonly property bool searching: searchQuery.trim().length > 0
    onSearchingChanged: if (searching) scanNestedFiles()
    property var nestedItems: []
    property string nestedItemsDir: ""

    function scanNestedFiles() {
        nestedFilesProc.running = false;
        nestedFilesProc.dir = root.effectiveDirectory;
        nestedFilesProc.running = true;
    }

    Process {
        id: nestedFilesProc
        property string dir
        readonly property string fsDir: { try { return decodeURIComponent(dir); } catch (e) { return dir; } }
        command: ["find", fsDir, "-type", "f", "(",
            ...Array.from(root.extensions).reduce((args, ext, i) => args.concat(i ? ["-o"] : [], ["-iname", `*.${ext}`]), []),
            ")", "-printf", "%T@\\t%s\\t%p\\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const base = nestedFilesProc.fsDir;
                root.nestedItems = text.split("\n").filter(line => line.length > 0).map(line => {
                    const a = line.indexOf("\t");
                    const b = line.indexOf("\t", a + 1);
                    const path = line.slice(b + 1);
                    const url = "file://" + path;
                    return {
                        fileName: path.slice(path.lastIndexOf("/") + 1),
                        filePath: path,
                        fileUrl: url,
                        fileURL: url,
                        fileIsDir: false,
                        fileSize: Number(line.slice(a + 1, b)) || 0,
                        fileModified: new Date(parseFloat(line.slice(0, a)) * 1000).toString(),
                        searchKey: root.searchKeyFor(path.startsWith(base + "/") ? path.slice(base.length + 1) : path)
                    };
                });
                root.nestedItemsDir = nestedFilesProc.dir;
                debounceFilterTimer.restart();
            }
        }
    }

    ListModel {
        id: wallpaperModel
    }

    FileView {
        id: orderFileView
        path: `${Directories.shellConfig}/wallpaper_order.json`
        watchChanges: false
        onLoaded: {
            try {
                const txt = orderFileView.text();
                if (txt && txt.trim().length > 0) {
                    root.orderMap = JSON.parse(txt);
                } else {
                    root.orderMap = {};
                }
            } catch (e) {
                console.log("[Wallpapers] Error parsing wallpaper_order.json:", e);
                root.orderMap = {};
            }
            root.orderLoaded = true;
            debounceRebuildTimer.restart();
        }
        onLoadFailed: (error) => {
            root.orderMap = {};
            root.orderLoaded = true;
            debounceRebuildTimer.restart();
        }
    }

    Connections {
        target: Config.options.wallpaperSelector ?? null
        function onSortModeChanged() {
            if (Config.options.wallpaperSelector?.sortMode && root.sortMode !== Config.options.wallpaperSelector.sortMode) {
                root.sortMode = Config.options.wallpaperSelector.sortMode;
                debounceFilterTimer.restart();
            }
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) {
                if (Config.options.wallpaperSelector?.sortMode) {
                    root.sortMode = Config.options.wallpaperSelector.sortMode;
                }
                debounceRebuildTimer.restart();
            }
        }
    }

    function saveCustomOrder() {
        const jsonStr = JSON.stringify(root.orderMap, null, 2);
        if (orderFileView) {
            try {
                orderFileView.setText(jsonStr);
            } catch (e) {
                console.log("[Wallpapers] Failed to save wallpaper_order.json:", e);
            }
        }
        const filePath = `${Directories.shellConfig}/wallpaper_order.json`;
        Quickshell.execDetached(["bash", "-c", `mkdir -p '${Directories.shellConfig}' && cat << 'EOF' > '${filePath}.tmp' && mv '${filePath}.tmp' '${filePath}'\n${jsonStr}\nEOF`]);
    }

    function moveWallpaper(fromIndex, toIndex) {
        if (root.searchQuery.trim().length > 0) return;
        if (fromIndex < 0 || toIndex < 0 || fromIndex >= wallpaperModel.count || toIndex >= wallpaperModel.count || fromIndex === toIndex)
            return;

        wallpaperModel.move(fromIndex, toIndex, 1);
        root.sortMode = "custom";
        if (Config.options.wallpaperSelector) {
            Config.options.wallpaperSelector.sortMode = "custom";
        }
        Config.setNestedValue("wallpaperSelector.sortMode", "custom");

        const list = [];
        const paths = [];
        for (let i = 0; i < wallpaperModel.count; i++) {
            const it = wallpaperModel.get(i);
            list.push(it.fileName);
            if (it.filePath) paths.push(it.filePath);
        }
        const cleanDir = getCleanDirPath(folderModel.folder);
        root.orderMap[cleanDir] = list;
        root.wallpapers = paths;
        root.saveCustomOrder();
    }

    function moveToTop(index) {
        moveWallpaper(index, 0);
    }

    function moveToBottom(index) {
        moveWallpaper(index, wallpaperModel.count - 1);
    }

    function setSortMode(mode) {
        root.sortMode = mode;
        if (Config.options.wallpaperSelector) {
            Config.options.wallpaperSelector.sortMode = mode;
        }
        Config.setNestedValue("wallpaperSelector.sortMode", mode);
        applyFilter();
    }

    Timer {
        id: debounceRebuildTimer
        interval: 20
        repeat: false
        onTriggered: root.rebuildWallpaperModel()
    }

    Timer {
        id: debounceFilterTimer
        interval: 120
        repeat: false
        onTriggered: root.applyFilter()
    }

    function sortItems(items, mode, customList) {
        if (mode === "custom") {
            if (!customList || customList.length === 0) {
                return items.slice().sort((a, b) => {
                    if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                    return new Date(b.fileModified) - new Date(a.fileModified);
                });
            }
            const orderLookup = {};
            for (let i = 0; i < customList.length; i++) {
                orderLookup[customList[i]] = i;
            }
            const dirs = [];
            const orderedFiles = [];
            const remainingFiles = [];
            for (let i = 0; i < items.length; i++) {
                const it = items[i];
                if (it.fileIsDir) {
                    dirs.push(it);
                } else if (typeof orderLookup[it.fileName] !== "undefined") {
                    orderedFiles.push(it);
                } else {
                    remainingFiles.push(it);
                }
            }
            dirs.sort((a, b) => a.fileName.localeCompare(b.fileName, undefined, { numeric: true, sensitivity: "base" }));
            orderedFiles.sort((a, b) => orderLookup[a.fileName] - orderLookup[b.fileName]);
            remainingFiles.sort((a, b) => new Date(b.fileModified) - new Date(a.fileModified));
            return dirs.concat(orderedFiles, remainingFiles);
        } else if (mode === "name") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return a.fileName.localeCompare(b.fileName, undefined, { numeric: true, sensitivity: "base" });
            });
        } else if (mode === "name_rev") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return b.fileName.localeCompare(a.fileName, undefined, { numeric: true, sensitivity: "base" });
            });
        } else if (mode === "time") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return new Date(b.fileModified) - new Date(a.fileModified);
            });
        } else if (mode === "time_rev") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return new Date(a.fileModified) - new Date(b.fileModified);
            });
        } else if (mode === "size") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return (b.fileSize || 0) - (a.fileSize || 0);
            });
        } else if (mode === "size_rev") {
            return items.slice().sort((a, b) => {
                if (a.fileIsDir !== b.fileIsDir) return a.fileIsDir ? -1 : 1;
                return (a.fileSize || 0) - (b.fileSize || 0);
            });
        }
        return items;
    }

    property var allItems: []
    signal resultsUpdated()

    function normalizeText(text) {
        return String(text ?? "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }

    function searchKeyFor(name) {
        return root.normalizeText(name.replace(/\.[^.]+$/, "")).replace(/[_\-./]+/g, " ");
    }

    function scoreToken(key, token) {
        const index = key.indexOf(token);
        if (index >= 0) {
            const wordStart = index === 0 || key.charAt(index - 1) === " ";
            return 200 + (wordStart ? 60 : 0) - Math.min(index, 40) + Math.min(token.length, 12);
        }
        if (token.length < 3) return -1;
        let position = 0;
        let gaps = 0;
        let last = -1;
        for (let i = 0; i < token.length; i++) {
            const found = key.indexOf(token.charAt(i), position);
            if (found < 0) return -1;
            if (last >= 0) gaps += found - last - 1;
            last = found;
            position = found + 1;
        }
        return Math.max(1, 100 - gaps * 3 - token.length);
    }

    function scoreItem(key, tokens) {
        let total = 0;
        for (const token of tokens) {
            const score = root.scoreToken(key, token);
            if (score < 0) return -1;
            total += score;
        }
        return total;
    }

    function itemKey(item) {
        return item.filePath || item.fileName;
    }

    function syncModel(list) {
        const wanted = new Set(list.map(item => root.itemKey(item)));
        for (let i = wallpaperModel.count - 1; i >= 0; i--) {
            if (!wanted.has(root.itemKey(wallpaperModel.get(i)))) wallpaperModel.remove(i);
        }
        for (let target = 0; target < list.length; target++) {
            const item = list[target];
            const key = root.itemKey(item);
            if (target < wallpaperModel.count && root.itemKey(wallpaperModel.get(target)) === key) {
                const current = wallpaperModel.get(target);
                if (current.fileModified !== item.fileModified || current.fileSize !== item.fileSize) wallpaperModel.set(target, item);
                continue;
            }
            let found = -1;
            for (let j = target + 1; j < wallpaperModel.count; j++) {
                if (root.itemKey(wallpaperModel.get(j)) === key) {
                    found = j;
                    break;
                }
            }
            if (found >= 0) wallpaperModel.move(found, target, 1);
            else wallpaperModel.insert(target, item);
        }
    }

    function applyFilter() {
        const tokens = root.normalizeText(root.searchQuery).split(/\s+/).filter(token => token.length > 0);
        let sorted;
        if (tokens.length > 0) {
            const scored = [];
            // Until the subfolder scan for this folder is done, search what is already listed
            const pool = root.nestedItemsDir === root.effectiveDirectory ? root.nestedItems : root.allItems;
            for (const item of pool) {
                const score = root.scoreItem(item.searchKey, tokens);
                if (score >= 0) scored.push({ item: item, score: score });
            }
            scored.sort((a, b) => b.score - a.score || a.item.fileName.localeCompare(b.item.fileName, undefined, { numeric: true, sensitivity: "base" }));
            sorted = scored.map(entry => entry.item);
        } else {
            const cleanDir = getCleanDirPath(folderModel.folder);
            const savedOrder = root.orderMap[cleanDir] || root.orderMap[cleanDir + "/"] || [];
            const effectiveMode = (root.sortMode === "custom" || (!root.sortMode && savedOrder.length > 0)) ? "custom" : root.sortMode;
            sorted = sortItems(root.allItems, effectiveMode, savedOrder);
        }

        root.syncModel(sorted);
        root.wallpapers = sorted.filter(item => item.filePath && item.filePath.length).map(item => item.filePath);
        root.resultsUpdated();
    }

    function rebuildWallpaperModel() {
        const count = folderModel.count;
        const items = [];
        for (let i = 0; i < count; i++) {
            const fn = folderModel.get(i, "fileName") || "";
            const fp = folderModel.get(i, "filePath") || "";
            const fu = (fp && fp.length) ? ("file://" + fp) : (folderModel.get(i, "fileUrl") || "");
            const modified = folderModel.get(i, "fileModified");
            items.push({
                fileName: fn,
                filePath: fp,
                fileUrl: fu,
                fileURL: fu,
                fileIsDir: Boolean(folderModel.get(i, "fileIsDir")),
                fileSize: folderModel.get(i, "fileSize") || 0,
                fileModified: modified ? modified.toString() : "",
                searchKey: root.searchKeyFor(fn)
            });
        }
        root.allItems = items;
        root.applyFilter();
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }

        function setSortMode(mode: string): void {
            root.setSortMode(mode);
        }

        function moveWallpaper(fromIndex: int, toIndex: int): void {
            root.moveWallpaper(fromIndex, toIndex);
        }
    }
}