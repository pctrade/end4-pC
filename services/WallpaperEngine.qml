pragma Singleton
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common
import qs.settings

// The wallpaper picker's view of the wallpaper end4-pC already owns.
//
// The standalone picker drew (and transitioned) the wallpaper itself. Here
// the shell's own background (modules/ii/background) stays in charge:
// applying a wallpaper goes through services/Wallpapers.qml and
// switchwall.sh, exactly like the built-in selector, so the theme, the lock
// screen, videos and the rest keep working as before. The picker only needs
// the folder it lists and the path currently on screen.
Singleton {
    id: root

    // The wallpaper folder (the picker's own setting), as an absolute path.
    readonly property string dir: expandHome(SettingsConfig.wallpaperDir).replace(/\/+$/, "")
        || Quickshell.env("HOME") + "/Pictures/wallpapers"

    // The wallpaper on screen, kept by switchwall.sh in config.json.
    readonly property string current: Config.options?.background?.wallpaperPath ?? ""

    // end4-pC draws the wallpaper: the picker never creates a background
    // window, and a chosen card can close as soon as it has bloomed.
    readonly property bool external: true
    // The wallpaper drawn under a chosen card: always the current one here,
    // the shell's background has already changed by then.
    readonly property string drawn: current
    // Kept for the picker's choreography; the shell's background does not
    // need to pause a video under the card.
    property string pickerCovers: ""

    // Bumped on every change, like the standalone engine's.
    property int serial: 0

    signal changed(string path)

    // What a file is drawn as: "video", "animated" (GIF/WebP, which may
    // still be one frame) or "image".
    function kind(path) {
        const p = String(path ?? "").toLowerCase();
        if (/\.(mp4|webm|mkv|mov|m4v)$/.test(p))
            return "video";
        if (/\.(gif|webp)$/.test(p))
            return "animated";
        return "image";
    }

    // "~" and "~/…" to absolute paths.
    function expandHome(path) {
        const p = String(path ?? "").trim();
        if (p === "~" || p.startsWith("~/"))
            return Quickshell.env("HOME") + p.substring(1);
        return p;
    }

    // A path the other way round, for showing.
    function tildeHome(path) {
        const home = Quickshell.env("HOME");
        return path === home || path.startsWith(home + "/") ? "~" + path.substring(home.length) : path;
    }

    function resolve(path) {
        let p = expandHome(String(path ?? "").trim().replace(/^file:\/\//, ""));
        if (p.length > 0 && !p.startsWith("/"))
            p = dir + "/" + p;
        return p;
    }

    function set(path) {
        const p = resolve(path);
        if (!p)
            return;
        serial++;
        changed(p);
        // The shell applies it: config.json's background.wallpaperPath
        // changes, `current` follows, and the background transitions.
        Wallpapers.apply(p);
    }
}
