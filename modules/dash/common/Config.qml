pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// User settings, persisted to ~/.config/quickshell/config.json.
// Edit that file (or the Settings tab in the dashboard) and everything updates live.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string shellDir: Quickshell.shellDir + "/modules/dash"
    readonly property string cacheDir: shellDir + "/.cache"
    readonly property string stateDir: shellDir + "/.state"

    property alias user: adapter.user
    property alias apps: adapter.apps
    property alias bar: adapter.bar
    property alias fx: adapter.fx
    property alias drawers: adapter.drawers
    property alias notifications: adapter.notifications
    property alias wallpaper: adapter.wallpaper
    property alias paths: adapter.paths
    property alias weather: adapter.weather
    property alias lock: adapter.lock
    property alias polkit: adapter.polkit
    property alias battery: adapter.battery
    property alias focus: adapter.focus
    property alias breaks: adapter.breaks
    property alias idle: adapter.idle

    property bool loaded: false

    // Read the avatar selected in end4-pC
    readonly property string end4AvatarPath: end4ProfileAdapter.profile.avatarPath
    readonly property string end4AvatarPicture: end4ProfileAdapter.profile.avatarPicture

    FileView {
        id: end4ConfigFile
        path: root.home + "/.config/illogical-impulse/config.json"
        watchChanges: true

        onFileChanged: reload()

        JsonAdapter {
            id: end4ProfileAdapter

            property JsonObject profile: JsonObject {
                property string avatarPath: ""
                property string avatarPicture: ""
            }
        }
    }

    FileView {
        id: file
        path: root.shellDir + "/config.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loaded = true
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
            root.loaded = true;
        }

        JsonAdapter {
            id: adapter

            property JsonObject user: JsonObject {
                property string name: Quickshell.env("USER") ?? "friend"
                property string avatar: root.home + "/.face"
            }

            property JsonObject apps: JsonObject {
                property string terminal: "kitty"
                property string browser: "firefox"
                property string files: "thunar"
                property string editor: "code"
                property string searchUrl: "https://www.google.com/search?q="
                property list<string> editFolders: [
                    root.home + "/.config/hypr",
                    root.home + "/.config/quickshell"
                ]
            }

            property JsonObject bar: JsonObject {
                property int height: 42
                property int margin: 8
                property int workspaces: 10
                property bool showStats: true
                property bool showTitle: true
                property bool workspaceIcons: true
                property list<string> specials: ["minimize", "magic"]
                property real opacity: 0.86
            }

            property JsonObject fx: JsonObject {
                property bool ambient: true
                property bool ambientOnBattery: true
                property bool corners: true
                property bool hotCorner: true
                property int cornerRadius: 18
            }

            property JsonObject drawers: JsonObject {
                property bool left: true
                property bool right: true
                property bool hoverOpen: false
                property var customTiles: []
            }

            property JsonObject notifications: JsonObject {
                property bool server: true
                property int timeout: 6000
            }

            property JsonObject wallpaper: JsonObject {
                property string dir: root.home + "/Pictures/Wallpapers"
                property string videoDir: root.home + "/Videos/Wallpapers"
                property string transition: "random"
                property int matugenIndex: 0
                property string mode: "dark"
                property string scheme: ""
                property string liveGpu: "auto"
                property string nameFile: ""
                property string copyTo: root.stateDir + "/wallpaper"
                property bool useSystemTheme: true
                // تم وضع الخيار هنا ليُقرأ من الإعدادات بشكل مباشر وامن
            }

            property JsonObject paths: JsonObject {
                property string matugenColors: root.stateDir + "/colors.lua"
                property string binds: root.home + "/.config/hypr/hyprland.lua"
                property string extraBinds: ""
                property string screentime: "/home/punpun/.local/share/screentime"
                property string screenshots: root.home + "/Pictures/Screenshots"
                property string recordings: root.home + "/Videos/Recordings"
            }

            property JsonObject weather: JsonObject {
                property string location: ""
                property bool fahrenheit: false
            }

            property JsonObject lock: JsonObject {
                property bool enabled: false
                property string pamConfig: "hyprlock"
            }

            property JsonObject polkit: JsonObject {
                property bool enabled: false
            }

            property JsonObject focus: JsonObject {
                property int workMinutes: 25
                property int breakMinutes: 5
                property int longBreakMinutes: 15
                property string noise: "brown"
                property bool silence: true
            }

            property JsonObject breaks: JsonObject {
                property bool eyeReminder: true
                property int everyMinutes: 20
            }

            property JsonObject idle: JsonObject {
                property bool enabled: true
                property int dimAfter: 180
                property int dimTo: 10
                property int lockAfter: 240
                property int screenOffAfter: 300
                property int suspendAfter: 0
                property bool mediaKeepsAwake: true
                property bool lockBeforeSleep: true
            }

            property JsonObject battery: JsonObject {
                property int warn: 20
                property int critical: 8
            }
        }
    }
}
