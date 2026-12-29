pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Shared persistence + window list for sticky notes.
 *
 * The file format is backwards compatible with the old single-note file:
 *   legacy: { x: ..., currentDisplayText: ..., ... }
 *   v2:     { version: 2, defaultFonts: { ... }, notes: [ { id: ..., ... }, ... ] }
 */
Singleton {
    id: root

    readonly property string filePath: Quickshell.env("HOME") + "/.config/illogical-impulse/sticky-note.json"

    property var notes: []
    property var noteIds: []
    property var defaultFonts: ({
        arabic: "",
        chinese: "",
        japanese: "",
        korean: "",
        hebrew: "",
        devanagari: "",
        thai: "",
        greek: "",
        cyrillic: "",
        latin: ""
    })
    property bool loaded: false
    property string activeNoteId: ""
    property string lastWrittenText: ""

    signal reloaded(bool external)
    signal requestShow()
    signal requestHide()
    signal requestToggle()
    signal requestAction(string action)

    function defaultFontMap() {
        return {
            arabic: "",
            chinese: "",
            japanese: "",
            korean: "",
            hebrew: "",
            devanagari: "",
            thai: "",
            greek: "",
            cyrillic: "",
            latin: ""
        };
    }

    function normalizeDefaultFonts(value) {
        const result = root.defaultFontMap();
        if (!value || typeof value !== "object") return result;
        const keys = Object.keys(result);
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            if (typeof value[key] === "string") result[key] = value[key];
        }
        return result;
    }

    function makeId() {
        return "note-" + Date.now().toString(36) + "-" + Math.floor(Math.random() * 0x7fffffff).toString(36);
    }

    function normalizeNotes(rawNotes) {
        const out = [];
        const used = {};
        let migrated = false;
        const list = Array.isArray(rawNotes) ? rawNotes : [];
        for (let i = 0; i < list.length; i++) {
            const raw = list[i];
            if (!raw || typeof raw !== "object") {
                migrated = true;
                continue;
            }
            const obj = Object.assign({}, raw);
            let id = (typeof obj.id === "string" && obj.id.trim() !== "") ? obj.id.trim() : "";
            if (id === "") {
                migrated = true;
                id = "note-" + (i + 1);
            }
            while (used[id]) {
                migrated = true;
                id = id + "-" + i;
            }
            used[id] = true;
            obj.id = id;
            out.push(obj);
        }
        if (out.length === 0) {
            migrated = true;
            out.push({ id: "note-1" });
        }
        return { notes: out, migrated: migrated };
    }

    function parseFileText(text) {
        const trimmed = String(text || "").trim();
        if (trimmed === "") {
            return {
                valid: true,
                migrate: true,
                notes: [{ id: "note-1" }],
                defaultFonts: root.defaultFontMap()
            };
        }
        let data;
        try {
            data = JSON.parse(trimmed);
        } catch (e) {
            console.log("sticky-notes: failed to parse file:", e);
            return { valid: false };
        }
        if (!data || typeof data !== "object") return { valid: false };

        let rawNotes = [];
        let rawFonts = null;
        let migrate = false;
        if (Array.isArray(data)) {
            rawNotes = data;
            migrate = true;
        } else if (Array.isArray(data.notes)) {
            rawNotes = data.notes;
            rawFonts = data.defaultFonts;
            if (data.version !== 2) migrate = true;
        } else {
            // Old single-note format.
            rawNotes = [data];
            migrate = true;
        }

        const normalized = root.normalizeNotes(rawNotes);
        if (normalized.migrated) migrate = true;
        return {
            valid: true,
            migrate: migrate,
            notes: normalized.notes,
            defaultFonts: root.normalizeDefaultFonts(rawFonts)
        };
    }

    function applyFileText(text, external) {
        const parsed = root.parseFileText(text);
        if (!parsed.valid) return false;

        const sameNotes = JSON.stringify(parsed.notes) === JSON.stringify(root.notes);
        const sameFonts = JSON.stringify(parsed.defaultFonts) === JSON.stringify(root.defaultFonts);
        if (root.loaded && sameNotes && sameFonts) return false;

        root.notes = parsed.notes;
        root.noteIds = parsed.notes.map(n => n.id);
        root.defaultFonts = parsed.defaultFonts;
        root.loaded = true;
        if (root.activeNoteId === "" || root.noteIds.indexOf(root.activeNoteId) === -1)
            root.activeNoteId = root.noteIds.length > 0 ? root.noteIds[0] : "";
        if (!external || parsed.migrate) root.scheduleWrite();
        root.reloaded(external);
        return true;
    }

    function noteFor(id) {
        for (let i = 0; i < root.notes.length; i++) {
            if (root.notes[i].id === id) return root.notes[i];
        }
        return null;
    }

    function stateFor(id) {
        const note = root.noteFor(id);
        if (!note) return null;
        const copy = Object.assign({}, note);
        delete copy.id;
        return copy;
    }

    function activeTargetId() {
        if (root.activeNoteId !== "" && root.noteIds.indexOf(root.activeNoteId) !== -1)
            return root.activeNoteId;
        return root.noteIds.length > 0 ? root.noteIds[0] : "";
    }

    function setActive(id) {
        if (!id || root.activeNoteId === id) return;
        if (root.noteIds.indexOf(id) !== -1) root.activeNoteId = id;
    }

    function updateNote(id, state) {
        if (!root.loaded || !id || !state || typeof state !== "object") return;
        const idx = root.notes.findIndex(n => n.id === id);
        if (idx < 0) return;
        const merged = Object.assign({}, root.notes[idx], state);
        merged.id = id;
        const next = root.notes.slice();
        next[idx] = merged;
        root.notes = next;
        root.scheduleWrite();
    }

    function addNote(state, blank) {
        if (!root.loaded) return "";
        const next = root.notes.slice();
        let id = root.makeId();
        while (next.some(n => n.id === id)) id = root.makeId();
        const obj = Object.assign({}, state || {});
        delete obj.id;
        obj.id = id;
        if (blank) {
            obj.currentDisplayText = "";
            obj.rawSlideshowText = "";
            obj.slideshowEnabled = false;
        }
        next.push(obj);
        root.notes = next;
        root.noteIds = next.map(n => n.id);
        root.activeNoteId = id;
        root.scheduleWrite();
        return id;
    }

    function removeNote(id) {
        if (!root.loaded || root.notes.length <= 1) return false;
        const next = root.notes.filter(n => n.id !== id);
        if (next.length === root.notes.length) return false;
        root.notes = next;
        root.noteIds = next.map(n => n.id);
        if (root.activeNoteId === id)
            root.activeNoteId = root.noteIds.length > 0 ? root.noteIds[0] : "";
        root.scheduleWrite();
        return true;
    }

    function setDefaultFont(key, family) {
        if (!key) return;
        const next = Object.assign({}, root.defaultFonts);
        next[key] = typeof family === "string" ? family : "";
        root.defaultFonts = next;
        root.scheduleWrite();
    }

    function flush() {
        if (!root.loaded) return;
        const payload = {
            version: 2,
            defaultFonts: root.defaultFonts,
            notes: root.notes
        };
        const text = JSON.stringify(payload, null, 2);
        if (text === root.lastWrittenText) return;
        root.lastWrittenText = text;
        try {
            noteFile.setText(text);
        } catch (e) {
            console.log("sticky-notes: failed to write file:", e);
            root.lastWrittenText = "";
            writeTimer.restart();
        }
    }

    function scheduleWrite() {
        if (!root.loaded) return;
        writeTimer.restart();
    }

    FileView {
        id: noteFile
        path: root.filePath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: externalReloadTimer.restart()
        onLoaded: {
            const t = text() || "";
            const isExternal = root.loaded;
            root.applyFileText(t, isExternal);
            if (!root.loaded) {
                root.loaded = true;
                root.notes = [{ id: "note-1" }];
                root.noteIds = ["note-1"];
                root.defaultFonts = root.defaultFontMap();
                root.activeNoteId = "note-1";
                root.scheduleWrite();
                root.reloaded(false);
            }
        }
        onLoadFailed: (error) => {
            if (!root.loaded) {
                root.loaded = true;
                root.notes = [{ id: "note-1" }];
                root.noteIds = ["note-1"];
                root.defaultFonts = root.defaultFontMap();
                root.activeNoteId = "note-1";
                root.scheduleWrite();
                root.reloaded(false);
            }
        }
        onSaveFailed: (error) => {
            console.log("sticky-notes: save failed", error);
            root.lastWrittenText = "";
            writeTimer.restart();
        }
    }

    Timer {
        id: externalReloadTimer
        interval: 160
        repeat: false
        onTriggered: noteFile.reload()
    }

    Timer {
        id: writeTimer
        interval: 250
        repeat: false
        onTriggered: root.flush()
    }

    Process {
        id: ensureDirProc
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.config/illogical-impulse"]
        onExited: noteFile.reload()
    }

    Component.onCompleted: {
        ensureDirProc.running = true;
    }

    IpcHandler {
        target: "sticky"

        function show(): void {
            root.requestShow();
        }
        function hide(): void {
            root.requestHide();
        }
        function toggle(): void {
            root.requestToggle();
        }
        function edit(): void {
            root.requestAction("edit");
        }
        function settings(): void {
            root.requestAction("settings");
        }
        function reset(): void {
            root.requestAction("reset");
        }
        function copy(): void {
            root.requestAction("copy");
        }
        function center(): void {
            root.requestAction("center");
        }
    }
}
