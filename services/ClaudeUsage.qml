pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var sessions: []
    // plan limits used (0-1), from Anthropic's usage endpoint (scripts/ai/claude-usage.py)
    property bool available: false
    property string error: ""
    property real percentage: 0          // 5-hour session limit
    property int resetsAt: 0
    property real weeklyPercentage: 0
    property int weeklyResetsAt: 0
    readonly property int activeSessions: root.sessions.length

    function refresh() {
        if (Config.options.bar.aiUsage.claudeEnabled && !usageProc.running) usageProc.running = true;
    }

    Timer {
        interval: Config.options.bar.aiUsage.updateInterval * 1000
        repeat: true
        running: Config.ready && Config.options.bar.aiUsage.claudeEnabled
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: usageProc
        command: ["python3", Quickshell.shellPath("scripts/ai/claude-usage.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.sessions = data.sessions;
                    root.error = data.error ?? "";
                    if (data.error)
                        return;   // keep the last good numbers
                    root.available = true;
                    root.percentage = data.percentage;
                    root.resetsAt = data.resetsAt;
                    root.weeklyPercentage = data.weeklyPercentage;
                    root.weeklyResetsAt = data.weeklyResetsAt;
                } catch (e) {}
            }
        }
    }
}
