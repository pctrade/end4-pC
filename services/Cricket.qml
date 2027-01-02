pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root
    readonly property string scriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cricket/cricket.py`
    readonly property string cachePath: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/quickshell/cricket/matches.json`
    readonly property bool watching: Config.options.sidebar.cricket.enable && GlobalStates.sidebarLeftOpen
    readonly property bool stale: DateTime.clock.date.getTime() - generatedAt > 120000
    readonly property var liveMatches: root.stale || root.failed ? [] : root.matches.filter(match => match.state === "in")
    property var matches: []
    property real generatedAt: 0
    property bool loading: false
    property bool failed: false
    property bool partial: false
    property var scorecards: ({})
    property string detailMatchId: ""
    property string detailQueued: ""
    property string detailFailedId: ""
    readonly property bool detailLoading: detailProc.running

    function loadScorecard(matchId, force) {
        const cached = root.scorecards[matchId];
        if (!force && cached && Date.now() / 1000 - cached.fetched < 60 && !cached.stale) return;
        if (detailProc.running) {
            root.detailQueued = matchId;
            return;
        }
        root.detailMatchId = matchId;
        root.detailFailedId = "";
        detailProc.command = ["python3", "-B", root.scriptPath.replace(/cricket\.py$/, "scorecard.py"), matchId, ...(force ? ["--force"] : [])];
        detailProc.running = true;
    }

    function apply(raw) {
        try {
            const data = JSON.parse(raw);
            const timestamp = new Date(data.generated).getTime();
            if (!Array.isArray(data.matches) || !Number.isFinite(timestamp)) return false;
            if (timestamp < root.generatedAt) return true;
            root.matches = data.matches;
            root.generatedAt = timestamp;
            root.partial = data.partial === true;
            return true;
        } catch (error) {
            return false;
        }
    }

    function refresh(force) {
        if (fetchProc.running || !Config.options.sidebar.cricket.enable) return;
        root.loading = true;
        fetchProc.command = ["python3", "-B", root.scriptPath, ...(force ? ["--force"] : [])];
        fetchProc.running = true;
    }

    function ensureFresh() {
        if (Date.now() - root.generatedAt >= 60000 || root.failed) root.refresh(false);
    }

    onWatchingChanged: if (watching) root.ensureFresh()
    Component.onCompleted: cacheFile.reload()

    FileView {
        id: cacheFile
        path: root.cachePath
        printErrors: false
        onLoaded: {
            root.apply(cacheFile.text());
            if (root.watching) root.ensureFresh();
        }
        onLoadFailed: if (root.watching) root.ensureFresh()
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.watching
        onTriggered: root.ensureFresh()
    }

    Process {
        id: fetchProc
        stdout: StdioCollector { id: fetchOut }
        onExited: code => {
            root.loading = false;
            root.failed = code !== 0 || !root.apply(fetchOut.text);
        }
    }
    Process {
        id: detailProc
        stdout: StdioCollector { id: detailOut }
        onExited: code => {
            try {
                const data = JSON.parse(detailOut.text);
                if (code !== 0 || data.id !== root.detailMatchId || !Array.isArray(data.innings)) throw new Error("scorecard unavailable");
                root.scorecards = Object.assign({}, root.scorecards, { [data.id]: data });
            } catch (error) {
                root.detailFailedId = root.detailMatchId;
            }
            if (root.detailQueued !== "") {
                const next = root.detailQueued;
                root.detailQueued = "";
                root.loadScorecard(next);
            }
        }
    }
}
