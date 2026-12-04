pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * A service that provides access to Hyprland keybinds.
 * Uses the `get_keybinds.py` script to parse comments in config files in a certain format and convert to JSON.
 */
Singleton {
    id: root
    property string keybindParserPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/hyprland/get_keybinds.py`)
    property string defaultKeybindConfigPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/keybinds.lua`)
    property string userKeybindConfigPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/custom`)
    property var defaultKeybinds: {"children": []}
    property var userKeybinds: {"children": []}
    property var keybinds: ({
        children: [
            ...root.asColumns(root.withoutUnbound(defaultKeybinds, (userKeybinds.unbinds ?? []).map(root.comboId)), "General"),
            ...root.asColumns(userKeybinds, "Custom", Infinity), // one "Yours" chip
        ]
    })

    function comboId(kb) {
        return (kb.mods ?? []).map(m => m.toUpperCase()).sort().join("+") + "|" + (kb.key ?? "").toLowerCase();
    }

    // Defaults the user removed with hl.unbind() in hypr/custom no longer exist
    function withoutUnbound(section, unbound) {
        return {
            name: section.name,
            keybinds: (section.keybinds ?? []).filter(kb => !unbound.includes(root.comboId(kb))),
            children: (section.children ?? []).map(c => root.withoutUnbound(c, unbound)),
        };
    }

    // The cheatsheet shows top-level children as columns and their children as sections. Binds
    // above the first "--#!" column marker (or in a file without one) would never show, so pack
    // them into columns of at most ~26 rows (the cheatsheet does not scroll).
    function asColumns(tree, looseName, maxRows = 26) {
        const loose = (tree.keybinds?.length ?? 0) ? [{ name: looseName, keybinds: tree.keybinds, children: [] }] : [];
        const columns = [];
        for (const c of tree.children ?? []) {
            if (!(c.children?.length)) {
                if (c.keybinds?.length) loose.push(c);
                continue;
            }
            columns.push(c.keybinds?.length
                ? { name: c.name, keybinds: [], children: [{ name: c.name, keybinds: c.keybinds, children: [] }, ...c.children] }
                : c);
        }
        const packed = [];
        let rows = Infinity;
        for (const s of loose) {
            if (!packed.length || rows + s.keybinds.length > maxRows) {   // Infinity + n > Infinity is false
                packed.push({ name: "", keybinds: [], children: [] });
                rows = 0;
            }
            packed[packed.length - 1].children.push(s);
            rows += s.keybinds.length;
        }
        return [...packed, ...columns];
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name == "configreloaded") {
                getDefaultKeybinds.running = true
                getUserKeybinds.running = true
            }
        }
    }

    Process {
        id: getDefaultKeybinds
        running: true
        command: [root.keybindParserPath, "--path", root.defaultKeybindConfigPath]
        
        stdout: SplitParser {
            onRead: data => {
                try {
                    root.defaultKeybinds = JSON.parse(data)
                } catch (e) {
                    console.error("[CheatsheetKeybinds] Error parsing keybinds:", e)
                }
            }
        }
    }

    Process {
        id: getUserKeybinds
        running: true
        command: [root.keybindParserPath, "--path", root.userKeybindConfigPath]
        
        stdout: SplitParser {
            onRead: data => {
                try {
                    root.userKeybinds = JSON.parse(data)
                } catch (e) {
                    console.error("[CheatsheetKeybinds] Error parsing keybinds:", e)
                }
            }
        }
    }
}

