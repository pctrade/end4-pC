pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common.functions

Singleton {
    id: root

    property var entriesByPage: ({})

    readonly property var labelledTypes: [
        "ConfigSwitch", "ConfigSpinBox", "ConfigTextArea", "ConfigSelectionArray",
        "ConfigComboBox", "ConfigSlider", "ConfigSelectionShapeArray", "ConfigRow",
        "ColorSelectionArray", "ContentSubsection",
        "HyprOptionSwitch", "HyprOptionSpinBox", "HyprOptionSelection", "HyprOptionText", "IdleTimerRow"
    ]

    function parsePage(source) {
        const typeOpen = /^\s*([A-Z][\w.]*)\s*\{/;
        const labelProp = /^\s*(title|text|label):\s*Translation\.tr\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')\s*\)/;
        // choice names, hints and tooltips: extra words for the entry they belong to (the last one found)
        const keywordProp = /(?:displayName|hint|tooltip|placeholderText):\s*Translation\.tr\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')/g;
        const entries = [];
        const stack = [];
        let section = "";
        let subsection = "";
        for (const line of source.split("\n")) {
            keywordProp.lastIndex = 0;
            for (let k = keywordProp.exec(line); k; k = keywordProp.exec(line)) {
                if (entries.length > 0) entries[entries.length - 1].keywords += " " + (k[1] ?? k[2]).replace(/\\(["'])/g, "$1");
            }
            const prop = line.match(labelProp);
            const type = stack.length > 0 ? stack[stack.length - 1] : null;
            if (prop && type) {
                const label = (prop[2] ?? prop[3]).replace(/\\(["'])/g, "$1");
                if (type === "ContentSection" && prop[1] === "title") {
                    section = label;
                    subsection = "";
                    entries.push({ kind: "section", section: label, subsection: "", label: label, keywords: "" });
                } else if (root.labelledTypes.includes(type)) {
                    entries.push({ kind: "option", section: section, subsection: type === "ContentSubsection" ? "" : subsection, label: label, keywords: "" });
                    if (type === "ContentSubsection") subsection = label;
                }
            }
            const opens = (line.match(/\{/g) || []).length;
            const closes = (line.match(/\}/g) || []).length;
            for (let i = 0; i < closes; i++) stack.pop();
            const typeMatch = line.match(typeOpen);
            for (let i = 0; i < opens; i++) stack.push(i === 0 && typeMatch ? typeMatch[1] : null);
        }
        return entries;
    }

    function indexPage(pageId, source) {
        const next = Object.assign({}, root.entriesByPage);
        next[pageId] = root.parsePage(source);
        root.entriesByPage = next;
    }

    // Words that say nothing about which setting ("how do i change the night light") and would match everything
    readonly property var stopWords: ["how", "do", "does", "i", "can", "could", "you", "where", "is", "are", "the", "a", "an",
        "to", "my", "me", "what", "which", "change", "set", "turn", "make", "find", "get", "please", "want", "of", "for", "in", "it"]
    function searchTokens(query) {
        return query.toLowerCase().trim().split(/[\s?!.,]+/).filter(t => t.length > 1 && !root.stopWords.includes(t));
    }

    function search(query, limit) {
        const tokens = root.searchTokens(query);
        if (tokens.length === 0) return [];

        const results = [];
        for (const page of SettingsPages.pages) {
            const pageName = page.name.toLowerCase();
            const pageScore = tokens.every(t => pageName.includes(t)) ? root.scoreText(pageName, tokens) : 0;
            if (pageScore > 0) {
                results.push({
                    pageId: page.id, pageName: page.name, icon: page.icon,
                    kind: "page", section: "", label: page.name, score: pageScore + 50
                });
            }
            for (const entry of (root.entriesByPage[page.id] ?? [])) {
                const label = Translation.tr(entry.label);
                const section = Translation.tr(entry.section);
                const keywords = (entry.keywords ?? "").toLowerCase();
                let haystack = (label + " " + entry.label + " " + section + " " + (entry.subsection ?? "") + " " + keywords + " " + pageName).toLowerCase();
                haystack += " " + haystack.replace(/ /g, ""); // "nightlight" finds "Night light"
                if (!tokens.every(t => haystack.includes(t))) continue;
                const labelScore = Math.max(
                    root.scoreText(label.toLowerCase(), tokens),
                    root.scoreText(entry.label.toLowerCase(), tokens),
                    root.scoreText(keywords, tokens) / 2
                );
                results.push({
                    pageId: page.id, pageName: page.name, icon: page.icon,
                    kind: entry.kind, section: section, label: label, rawLabel: entry.label, rawSection: entry.section, subsection: Translation.tr(entry.subsection ?? ""), rawSubsection: entry.subsection ?? "",
                    score: labelScore + (entry.kind === "section" ? 10 : 0)
                });
            }
        }
        results.sort((a, b) => b.score - a.score);
        return results.slice(0, limit);
    }

    function scoreText(text, tokens) {
        let score = 0;
        for (const token of tokens) {
            const at = text.indexOf(token);
            if (at < 0) {
                if (text.replace(/ /g, "").includes(token)) score += 30;
                continue;
            }
            if (text === token) score += 100;
            else if (at === 0) score += 60;
            else if (text[at - 1] === " ") score += 40;
            else score += 20;
        }
        return score;
    }

    Instantiator {
        model: SettingsPages.pages
        delegate: FileView {
            required property var modelData
            path: FileUtils.trimFileProtocol(Quickshell.shellPath(modelData.path))
            onLoaded: root.indexPage(modelData.id, text())
        }
    }
}
