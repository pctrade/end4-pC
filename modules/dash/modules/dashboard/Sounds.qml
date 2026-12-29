pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// خدمة الأصوات: بتفضل شغالة حتى لو الداشبورد اتقفل.
// حط الملف ده في فولدر services جنب باقي الخدمات (Toggles, Power, ...)
Singleton {
    id: root

    // حط ملفات الأصوات هنا (ogg / mp3 / wav / flac / opus / m4a)
    readonly property string dir: Quickshell.env("HOME") + "/.local/share/qs-sounds"

    property real master: 0.7
    property int activeCount: 0
    property var lastActive: []

    property alias items: list
    readonly property int count: list.count
    readonly property bool anyActive: activeCount > 0
    readonly property bool allActive: list.count > 0 && activeCount === list.count
    readonly property string summary: activeCount === 0 ? "Off" : activeCount + " playing"

    property var saved: ({})
    property bool stateReady: false

    // روولز الموديل: fname, furl, fvol, fon
    ListModel { id: list }

    // ---------- أدوات ----------
    function pretty(file) {
        const n = file.replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ");
        return n.charAt(0).toUpperCase() + n.slice(1);
    }

    function recount() {
        let c = 0;
        for (let i = 0; i < list.count; i++)
            if (list.get(i).fon)
                c++;
        activeCount = c;
    }

    function setOn(i, v) {
        list.setProperty(i, "fon", v);
        recount();
    }

    function toggle(i) {
        setOn(i, !list.get(i).fon);
    }

    function setVol(i, v) {
        list.setProperty(i, "fvol", v);
        save();
    }

    function setMaster(v) {
        master = v;
        save();
    }

    function move(i, d) {
        const j = i + d;
        if (j < 0 || j >= list.count)
            return;
        list.move(i, j, 1);
        save();
    }

    function setAll(v) {
        for (let i = 0; i < list.count; i++)
            list.setProperty(i, "fon", v);
        recount();
    }

    function toggleAll() {
        setAll(!allActive);
    }

    // للـ Quick tile: الإيقاف بيفتكر اللي كان شغال، والتشغيل بيرجعه
    function stopAll() {
        const names = [];
        for (let i = 0; i < list.count; i++)
            if (list.get(i).fon)
                names.push(list.get(i).fname);
        if (names.length > 0)
            lastActive = names;
        setAll(false);
    }

    function resume() {
        let any = false;
        for (let i = 0; i < list.count; i++) {
            if (lastActive.indexOf(list.get(i).fname) >= 0) {
                list.setProperty(i, "fon", true);
                any = true;
            }
        }
        if (!any && list.count > 0)
            list.setProperty(0, "fon", true);
        recount();
    }

    function toggleQuick() {
        if (anyActive)
            stopAll();
        else
            resume();
    }

    function openFolder() {
        opener.running = true;
    }

    // ---------- مزامنة الفولدر ----------
    function sync() {
        if (!stateReady || folder.status !== FolderListModel.Ready)
            return;

        const files = {};
        for (let i = 0; i < folder.count; i++)
            files[folder.get(i, "fileName")] = folder.get(i, "fileUrl").toString();

        for (let i = list.count - 1; i >= 0; i--)
            if (!(list.get(i).fname in files))
                list.remove(i);

        const have = {};
        for (let i = 0; i < list.count; i++)
            have[list.get(i).fname] = true;

        const add = n => {
            const v = saved.vols && saved.vols[n] !== undefined ? saved.vols[n] : 0.5;
            list.append({ fname: n, furl: files[n], fvol: v, fon: false });
            have[n] = true;
        };
        for (const n of (saved.order || []))
            if (files[n] && !have[n])
                add(n);
        for (const n in files)
            if (!have[n])
                add(n);
        recount();
    }

    function save() {
        saveTimer.restart();
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: {
            const vols = {}, order = [];
            for (let i = 0; i < list.count; i++) {
                const s = list.get(i);
                vols[s.fname] = s.fvol;
                order.push(s.fname);
            }
            store.setText(JSON.stringify({ master: root.master, vols: vols, order: order }));
        }
    }

    Process {
        id: mk
        command: ["mkdir", "-p", root.dir]
        running: true
    }

    Process {
        id: opener
        command: ["xdg-open", root.dir]
    }

    FileView {
        id: store
        path: root.dir + "/.state.json"
        onLoaded: {
            try {
                root.saved = JSON.parse(text());
            } catch (e) {
                root.saved = {};
            }
            if (root.saved.master !== undefined)
                root.master = root.saved.master;
            root.stateReady = true;
            root.sync();
        }
        onLoadFailed: {
            root.saved = {};
            root.stateReady = true;
            root.sync();
        }
    }

    FolderListModel {
        id: folder
        folder: "file://" + root.dir
        nameFilters: ["*.ogg", "*.mp3", "*.wav", "*.flac", "*.opus", "*.m4a"]
        showDirs: false
        onStatusChanged: root.sync()
        onCountChanged: root.sync()
    }

    // ---------- المشغّلات: واحد لكل صوت، loop ----------
    Instantiator {
        model: list

        delegate: MediaPlayer {
            id: player

            required property string furl
            required property real fvol
            required property bool fon

            readonly property bool want: fon

            source: furl
            loops: MediaPlayer.Infinite
            audioOutput: AudioOutput {
                volume: player.fvol * root.master
            }

            onWantChanged: want ? play() : pause()
            Component.onCompleted: if (want)
                play()
        }
    }
}
