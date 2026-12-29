import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.dash.common
import qs.modules.dash.services

Scope {
    IpcHandler {
        target: "dashboard"
        function toggle(): void {
            Panels.toggle("dashboard");
        }
        function tab(name: string): void {
            const tabs = ["home", "media", "system", "screentime", "network", "audio", "settings"];
            const i = tabs.indexOf(name);
            Panels.openDashboard(i < 0 ? 0 : i);
        }
    }
}
