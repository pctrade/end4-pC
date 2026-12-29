import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import qs.modules.dash.common
import qs.colors
import qs.services

PanelWindow {
    id: window

    property string noteId: ""

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quote"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"

    // =====================================================
    //  حالة وقت التشغيل (لا تُحفظ في ملف JSON)
    // =====================================================
    property bool widgetHidden: false
    property bool toolbarActive: false
    property bool reopenSettingsAfterPicker: false
    property bool reopenSettingsAfterEditor: false
    property bool reopenSettingsAfterLangFonts: false
    property bool reopenLangFontsAfterPicker: false
    property var allFonts: []
    property var qtFamilies: []
    property var fontFiles: ({})
    property string loadedFontSourceFamily: ""
    property real toastOpacity: 0

    // "sans-serif" هو الخط الافتراضي القديم؛ نعتبره الآن وضع "تلقائي حسب اللغة"
    // للحفاظ على توافق الملفات القديمة. الاختيار اليدوي لأي خط آخر يبقى ثابتاً.
    readonly property string autoFontSentinel: "sans-serif"
    readonly property var fontCandidates: ({
        arabic: ["Noto Sans Arabic", "Noto Sans Arabic UI", "IBM Plex Sans Arabic", "Noto Naskh Arabic", "Noto Kufi Arabic", "Droid Arabic Kufi", "Adwaita Sans"],
        chinese: ["Noto Sans CJK SC", "Noto Serif CJK SC", "Source Han Sans SC", "Source Han Serif SC", "Noto Sans CJK TC", "Noto Sans SC", "Adwaita Sans"],
        japanese: ["Noto Sans CJK JP", "Noto Serif CJK JP", "Source Han Sans JP", "IBM Plex Sans JP", "Noto Sans CJK SC", "Adwaita Sans"],
        korean: ["Noto Sans CJK KR", "Noto Serif CJK KR", "Source Han Sans KR", "IBM Plex Sans KR", "Noto Sans CJK SC", "Adwaita Sans"],
        hebrew: ["Noto Sans Hebrew", "Noto Serif Hebrew", "IBM Plex Sans Hebrew", "DejaVu Sans", "Adwaita Sans"],
        devanagari: ["Noto Sans Devanagari", "Noto Serif Devanagari", "IBM Plex Sans Devanagari", "DejaVu Sans", "Adwaita Sans"],
        thai: ["Noto Sans Thai", "Noto Serif Thai", "IBM Plex Sans Thai", "DejaVu Sans", "Adwaita Sans"],
        greek: ["Noto Sans", "DejaVu Sans", "Adwaita Sans"],
        cyrillic: ["Noto Sans", "DejaVu Sans", "Adwaita Sans"],
        latin: ["Adwaita Sans", "Noto Sans", "DejaVu Sans"]
    })
    readonly property var languageOptions: [
        { key: "arabic", label: "العربية" },
        { key: "chinese", label: "الصينية" },
        { key: "japanese", label: "اليابانية" },
        { key: "korean", label: "الكورية" },
        { key: "hebrew", label: "العبرية" },
        { key: "devanagari", label: "الديفاناغارية" },
        { key: "thai", label: "التايلاندية" },
        { key: "greek", label: "اليونانية" },
        { key: "cyrillic", label: "السيريلية" },
        { key: "latin", label: "اللاتينية" }
    ]

    readonly property string detectedScript: window.detectScript(rootRect.measuredText)
    readonly property string autoFontFamily: window.fontForScript(window.detectedScript)

    readonly property string activeFontFamily: {
        const mappingMode = fontPickerPanel.opened && fontPickerPanel.targetLanguage !== "";
        if (!mappingMode && fontPickerPanel.opened && fontPickerPanel.previewFamily !== "") {
            if (window.isAutoFont(fontPickerPanel.previewFamily)) return window.autoFontFamily;
            return fontPickerPanel.previewFamily;
        }
        if (rootRect.isAutoFont) return window.autoFontFamily;
        return rootRect.customFontFamily;
    }

    readonly property string resolvedFontFamily: {
        if (loadedFontSourceFamily !== "" && loadedFontSourceFamily === activeFontFamily) {
            if (loadedFontLoader.status === FontLoader.Ready) return loadedFontLoader.name;
            if (loadedFontLoader.status !== FontLoader.Error) return Theme.font;
        }
        return activeFontFamily;
    }

    onActiveFontFamilyChanged: {
        window.ensureFontLoaded(activeFontFamily);
        window.scheduleClamp();
    }

    readonly property bool anyOverlayOpen: menuPanel.opened
        || settingsPanel.opened
        || slideshowEditorPanel.opened
        || fontPickerPanel.opened
        || langFontsPanel.opened

    readonly property bool needsKeyboard: rootRect.isEditing
        || anyOverlayOpen
        || resizeHover.hovered
        || rotateHover.hovered
        || resizeArea.pressed
        || rotateArea.pressed

    readonly property bool fullScreenInteraction: rootRect.isEditing
        || anyOverlayOpen
        || resizeArea.pressed
        || rotateArea.pressed

    readonly property bool toolbarShown: !widgetHidden
        && !anyOverlayOpen
        && (rootRect.isEditing
            || ((rootHover.hovered || toolbarHover.hovered || toolbarActive)
                && !resizeArea.pressed && !rotateArea.pressed))

    // حدود الملاحظة في إحداثيات الشاشة مع مراعاة الدوران
    readonly property rect noteBounds: {
        const w = rootRect.width;
        const h = rootRect.height;
        const cx = rootRect.x + w / 2;
        const cy = rootRect.y + h / 2;
        const rad = rootRect.rotation * Math.PI / 180;
        const c = Math.cos(rad);
        const s = Math.sin(rad);
        const xs = [-w / 2, w / 2, w / 2, -w / 2];
        const ys = [-h / 2, -h / 2, h / 2, h / 2];
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (let i = 0; i < 4; i++) {
            const px = cx + xs[i] * c - ys[i] * s;
            const py = cy + xs[i] * s + ys[i] * c;
            if (px < minX) minX = px;
            if (px > maxX) maxX = px;
            if (py < minY) minY = py;
            if (py > maxY) maxY = py;
        }
        return Qt.rect(minX, minY, maxX - minX, maxY - minY);
    }

    readonly property point settingsPos: window.placePanel(true, settingsPanel.width, settingsPanel.height)

    // قناع الإدخال: المنطقة الكاملة عند التفاعل، وإلا الملاحظة + شريط الأدوات فقط
    mask: Region {
        item: window.fullScreenInteraction ? fullScreenMask : emptyMaskItem
        Region {
            item: (!window.fullScreenInteraction && !window.widgetHidden) ? noteMaskItem : emptyMaskItem
        }
        Region {
            item: (!window.fullScreenInteraction && !window.widgetHidden && window.toolbarShown) ? toolbar : emptyMaskItem
        }
    }

    WlrLayershell.keyboardFocus: window.needsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onWidthChanged: clampTimer.restart()
    onHeightChanged: clampTimer.restart()

    // =====================================================
    //  دوال مساعدة
    // =====================================================
    function colorHex(c) {
        const k = Qt.color(c);
        const h = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0");
        const a = k.a;
        return "#" + (a < 0.999 ? h(a) : "") + h(k.r) + h(k.g) + h(k.b);
    }

    function countLabel(n) {
        if (n === 0) return "لا توجد نصوص";
        if (n === 1) return "نص واحد";
        if (n === 2) return "نصان";
        if (n >= 3 && n <= 10) return n + " نصوص";
        return n + " نصاً";
    }

    function isRtlText(value) {
        const s = String(value || "");
        for (let i = 0; i < s.length; i++) {
            const cp = s.codePointAt(i);
            if (cp > 0xFFFF) i++;
            // أول حرف قوي الاتجاه يحدد اتجاه النص (مثل خوارزمية Bidi)
            if ((cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A)) return false;
            if (cp >= 0x00C0 && cp <= 0x058F) return false; // لاتيني ممتد/يوناني/سيريلي/أرمني
            if (cp >= 0x0590 && cp <= 0x08FF) return true;  // عبري/عربي/سرياني/تآنّا/...
            if (cp >= 0x0900 && cp <= 0xDFFF) return false; // هندي/صيني/ياباني/كوري
            if (cp >= 0xFB1D && cp <= 0xFEFE) return true;  // أشكال عرض عبرية/عربية
            if (cp >= 0x10800 && cp <= 0x10FFF) return true;
            if (cp >= 0x1E800 && cp <= 0x1EFFF) return true;
        }
        return false;
    }


    function isAutoFont(family) {
        return !family || family === "" || family === window.autoFontSentinel
            || family === "auto" || family === "default";
    }

    function fontAvailable(family) {
        if (!family) return false;
        if (window.qtFamilies && window.qtFamilies.indexOf(family) !== -1) return true;
        if (window.fontFiles && window.fontFiles[family]) return true;
        return false;
    }

    function detectScript(text) {
        const s = String(text || "");
        if (s.trim() === "") return "latin";
        const count = (re) => {
            const m = s.match(re);
            return m ? m.length : 0;
        };
        const han = count(/[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]/g);
        const kana = count(/[\u3040-\u30FF\u31F0-\u31FF]/g);
        const hangul = count(/[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7AF]/g);
        const arabic = count(/[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/g);
        const hebrew = count(/[\u0590-\u05FF]/g);
        const devanagari = count(/[\u0900-\u097F]/g);
        const thai = count(/[\u0E00-\u0E7F]/g);
        const greek = count(/[\u0370-\u03FF\u1F00-\u1FFF]/g);
        const cyrillic = count(/[\u0400-\u04FF]/g);
        const latin = count(/[A-Za-z\u00C0-\u024F]/g);
        const scores = [
            ["japanese", kana > 0 ? kana + han : 0],
            ["chinese", kana > 0 ? 0 : han],
            ["korean", hangul],
            ["arabic", arabic],
            ["hebrew", hebrew],
            ["devanagari", devanagari],
            ["thai", thai],
            ["greek", greek],
            ["cyrillic", cyrillic],
            ["latin", latin]
        ];
        let best = "latin";
        let bestCount = 0;
        for (let i = 0; i < scores.length; i++) {
            if (scores[i][1] > bestCount) {
                bestCount = scores[i][1];
                best = scores[i][0];
            }
        }
        return bestCount > 0 ? best : "latin";
    }

    function candidateFont(script) {
        const list = window.fontCandidates[script] || window.fontCandidates.latin;
        for (let i = 0; i < list.length; i++) {
            if (window.fontAvailable(list[i])) return list[i];
        }
        return Theme.font;
    }

    function fontForScript(script) {
        const key = script || "latin";
        const mapped = (StickyNotes.defaultFonts && typeof StickyNotes.defaultFonts[key] === "string")
            ? StickyNotes.defaultFonts[key].trim() : "";
        if (mapped !== "" && window.fontAvailable(mapped)) return mapped;
        if (mapped !== "") return mapped;
        return window.candidateFont(key);
    }

    function fontForText(text) {
        return window.fontForScript(window.detectScript(text));
    }

    function languageLabel(key) {
        for (let i = 0; i < window.languageOptions.length; i++) {
            if (window.languageOptions[i].key === key) return window.languageOptions[i].label;
        }
        return key;
    }

    function ensureFonts() {
        if (!window.qtFamilies || window.qtFamilies.length === 0) {
            const families = Qt.fontFamilies();
            window.qtFamilies = families ? Array.from(families) : [];
        }
        if (!window.allFonts || window.allFonts.length === 0) {
            window.allFonts = window.qtFamilies.slice().sort((a, b) => String(a).localeCompare(String(b)));
        }
        if (!fontsProc.running) fontsProc.running = true;
    }

    function parseFontList(text) {
        const files = {};
        const families = [];
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (!line) continue;
            const sep = line.indexOf("\t");
            if (sep <= 0) continue;
            const file = line.slice(0, sep).trim();
            const rawFamily = line.slice(sep + 1).trim();
            if (!file || !rawFamily) continue;
            const family = rawFamily.split(",")[0].trim();
            if (!family) continue;
            if (!(family in files)) {
                files[family] = file;
                families.push(family);
            }
        }
        return { files: files, families: families };
    }

    function applyFontList(text) {
        const parsed = window.parseFontList(text);
        if (parsed.families.length === 0) return;
        parsed.families.sort((a, b) => String(a).localeCompare(String(b)));
        window.fontFiles = parsed.files;
        window.allFonts = parsed.families;
        window.ensureFontLoaded(window.activeFontFamily);
        Qt.callLater(function() {
            if (fontPickerPanel.opened && !fontPickerPanel.hasNavigated)
                fontPickerPanel.syncToCurrent();
        });
    }

    function ensureFontLoaded(family) {
        if (!family) return;
        if (window.qtFamilies && window.qtFamilies.indexOf(family) !== -1) return;
        const file = window.fontFiles ? window.fontFiles[family] : "";
        if (!file) return;
        const url = "file://" + file;
        if (loadedFontLoader.source == url) return;
        window.loadedFontSourceFamily = family;
        loadedFontLoader.source = url;
    }

    function applyFontPreview(family) {
        if (!fontPickerPanel.opened) return;
        fontPickerPanel.previewFamily = family || "";
    }

    function commitFontFamily(family) {
        const value = (family === undefined) ? fontPickerPanel.previewFamily : family;
        if (fontPickerPanel.targetLanguage !== "") {
            const key = fontPickerPanel.targetLanguage;
            const mapped = (value === "" || window.isAutoFont(value)) ? "" : value;
            StickyNotes.setDefaultFont(key, mapped);
            fontPickerPanel.originalFamily = mapped;
            fontPickerPanel.previewFamily = mapped;
            return;
        }
        const chosen = window.isAutoFont(value) ? window.autoFontSentinel : value;
        if (!chosen || chosen === "") return;
        rootRect.customFontFamily = chosen;
        fontPickerPanel.originalFamily = chosen;
        fontPickerPanel.previewFamily = chosen;
    }

    function confirmFontPicker() {
        if (!fontPickerPanel.opened) return;
        window.commitFontFamily(fontPickerPanel.previewSelection());
        window.closeFontPicker();
    }

    function placePanel(preferRight, pw, ph) {
        const m = 12;
        const b = window.noteBounds;
        let x = 0;
        let y = 0;
        if (preferRight) {
            x = b.x + b.width + 14;
            if (x + pw > window.width - m) {
                const left = b.x - pw - 14;
                x = left >= m ? left : (window.width - pw) / 2;
            }
            y = b.y;
        } else {
            x = (window.width - pw) / 2;
            y = (window.height - ph) / 2;
        }
        const maxX = Math.max(m, window.width - pw - m);
        const maxY = Math.max(m, window.height - ph - m);
        x = Math.max(m, Math.min(x, maxX));
        y = Math.max(m, Math.min(y, maxY));
        return Qt.point(x, y);
    }

    function showToast(msg, ms) {
        toast.message = msg;
        window.toastOpacity = 1;
        toastTimer.interval = ms || 2000;
        toastTimer.restart();
    }

    function ensureSlideCursorVisible() {
        if (!slideshowEditorPanel.opened) return;
        const r = slideTextEdit.cursorRectangle;
        const maxY = Math.max(0, slideTextEdit.height - slideFlick.height);
        let cy = Math.max(0, Math.min(slideFlick.contentY, maxY));
        if (r.y < cy) cy = Math.max(0, r.y - 2);
        else if (r.y + r.height > cy + slideFlick.height) cy = Math.min(maxY, r.y + r.height - slideFlick.height + 2);
        slideFlick.contentY = cy;
    }

    function copyCurrentText() {
        const t = rootRect.isEditing ? customInput.text : rootRect.currentDisplayText;
        Quickshell.clipboardText = String(t);
        showToast("تم نسخ النص إلى الحافظة", 1600);
    }

    function centerOnScreen() {
        if (window.width <= 0 || window.height <= 0) return;
        rootRect.x = (window.width - rootRect.width) / 2;
        rootRect.y = (window.height - rootRect.height) / 2;
        window.scheduleClamp();
    }

    function ensureVisible() {
        if (widgetHidden) widgetHidden = false;
    }

    function setHidden(h, silent) {
        if (h) {
            rootRect.cancelEdit();
            closeAllOverlays();
            toolbarActive = false;
            widgetHidden = true;
            if (!silent)
                showToast("تم إخفاء الملاحظة • للاستعادة: qs -c end4-pC ipc call sticky show", 4500);
        } else {
            widgetHidden = false;
            if (!silent) showToast("ظهرت الملاحظة", 1500);
            clampTimer.restart();
        }
    }

    function closeAllOverlays() {
        menuPanel.opened = false;
        settingsPanel.opened = false;
        slideshowEditorPanel.opened = false;
        fontPickerPanel.opened = false;
        fontPickerPanel.previewFamily = "";
        fontPickerPanel.originalFamily = "";
        fontPickerPanel.hasNavigated = false;
        fontPickerPanel.targetLanguage = "";
        langFontsPanel.opened = false;
        reopenSettingsAfterPicker = false;
        reopenSettingsAfterEditor = false;
        reopenSettingsAfterLangFonts = false;
        reopenLangFontsAfterPicker = false;
        toolbarActive = false;
    }

    function dismissOverlays() {
        closeAllOverlays();
        toolbarActive = rootHover.hovered;
    }

    function handleBackdropClick() {
        if (fontPickerPanel.opened) {
            closeFontPicker();
            return;
        }
        if (langFontsPanel.opened) {
            closeLanguageFonts();
            return;
        }
        if (slideshowEditorPanel.opened) {
            closeSlideshowEditor();
            return;
        }
        dismissOverlays();
    }

    function openMenuAt(px, py) {
        closeAllOverlays();
        StickyNotes.setActive(window.noteId);
        menuPanel.anchorX = px;
        menuPanel.anchorY = py;
        menuPanel.opened = true;
        toolbarActive = false;
        Qt.callLater(function() {
            if (menuPanel.opened) menuPanel.forceActiveFocus();
        });
    }

    function openSettings() {
        if (rootRect.isEditing) rootRect.commitEdit();
        closeAllOverlays();
        StickyNotes.setActive(window.noteId);
        settingsPanel.openPos = window.settingsPos;
        settingsPanel.opened = true;
        toolbarActive = false;
        Qt.callLater(function() {
            if (settingsPanel.opened) settingsPanel.forceActiveFocus();
        });
    }

    function openSlideshowEditor(fromSettings) {
        if (rootRect.isEditing) rootRect.commitEdit();
        closeAllOverlays();
        reopenSettingsAfterEditor = fromSettings;
        slideTextEdit.text = rootRect.rawSlideshowText;
        slideFlick.contentY = 0;
        slideshowEditorPanel.opened = true;
        toolbarActive = false;
        Qt.callLater(function() {
            if (slideshowEditorPanel.opened) slideTextEdit.forceActiveFocus();
        });
    }

    function closeSlideshowEditor() {
        if (!slideshowEditorPanel.opened) return;
        slideshowEditorPanel.opened = false;
        if (reopenSettingsAfterEditor) {
            reopenSettingsAfterEditor = false;
            openSettings();
        } else {
            toolbarActive = rootHover.hovered;
        }
    }

    function saveSlideshowEditor() {
        if (!slideshowEditorPanel.opened) return;
        rootRect.rawSlideshowText = slideTextEdit.text;
        rootRect.currentIndex = 0;
        if (rootRect.slideshowEnabled && rootRect.textList.length > 0)
            rootRect.currentDisplayText = rootRect.textList[0];
        closeSlideshowEditor();
        showToast("تم حفظ نصوص التدوير (" + countLabel(rootRect.textList.length) + ")", 1800);
    }

    function openFontPicker(fromSettings) {
        if (rootRect.isEditing) rootRect.commitEdit();
        closeAllOverlays();
        ensureFonts();
        reopenSettingsAfterPicker = fromSettings;
        fontSearch.text = "";
        fontPickerPanel.targetLanguage = "";
        fontPickerPanel.originalFamily = rootRect.customFontFamily;
        fontPickerPanel.previewFamily = rootRect.customFontFamily;
        fontPickerPanel.hasNavigated = false;
        fontPickerPanel.opened = true;
        fontPickerPanel.highlight = 0;
        fontPickerPanel.syncToCurrent();
        toolbarActive = false;
        Qt.callLater(function() {
            if (fontPickerPanel.opened) {
                if (!fontPickerPanel.hasNavigated) fontPickerPanel.syncToCurrent();
                fontSearch.forceActiveFocus();
            }
        });
    }

    function closeFontPicker() {
        if (!fontPickerPanel.opened) return;
        const wasMapping = fontPickerPanel.targetLanguage !== "";
        fontPickerPanel.opened = false;
        fontPickerPanel.previewFamily = "";
        fontPickerPanel.originalFamily = "";
        fontPickerPanel.hasNavigated = false;
        fontPickerPanel.targetLanguage = "";
        if (wasMapping && reopenLangFontsAfterPicker) {
            reopenLangFontsAfterPicker = false;
            openLanguageFonts(false);
        } else if (reopenSettingsAfterPicker) {
            reopenSettingsAfterPicker = false;
            openSettings();
        } else {
            toolbarActive = rootHover.hovered;
        }
    }

    function openLanguageFonts(fromSettings) {
        if (rootRect.isEditing) rootRect.commitEdit();
        closeAllOverlays();
        ensureFonts();
        reopenSettingsAfterLangFonts = fromSettings;
        langFontsPanel.opened = true;
        toolbarActive = false;
        Qt.callLater(function() {
            if (langFontsPanel.opened) langFontsPanel.forceActiveFocus();
        });
    }

    function closeLanguageFonts() {
        if (!langFontsPanel.opened) return;
        langFontsPanel.opened = false;
        if (reopenSettingsAfterLangFonts) {
            reopenSettingsAfterLangFonts = false;
            openSettings();
        } else {
            toolbarActive = rootHover.hovered;
        }
    }

    function openLanguageFontPicker(key) {
        if (!key) return;
        if (rootRect.isEditing) rootRect.commitEdit();
        closeAllOverlays();
        ensureFonts();
        reopenLangFontsAfterPicker = true;
        fontSearch.text = "";
        fontPickerPanel.targetLanguage = key;
        const current = (StickyNotes.defaultFonts && typeof StickyNotes.defaultFonts[key] === "string")
            ? StickyNotes.defaultFonts[key] : "";
        fontPickerPanel.originalFamily = current;
        fontPickerPanel.previewFamily = current;
        fontPickerPanel.hasNavigated = false;
        fontPickerPanel.opened = true;
        fontPickerPanel.highlight = 0;
        fontPickerPanel.syncToCurrent();
        toolbarActive = false;
        Qt.callLater(function() {
            if (fontPickerPanel.opened) {
                if (!fontPickerPanel.hasNavigated) fontPickerPanel.syncToCurrent();
                fontSearch.forceActiveFocus();
            }
        });
    }

    function duplicateNote(blank) {
        if (rootRect.isEditing) rootRect.commitEdit();
        if (!StickyNotes.loaded) return;
        let state;
        try {
            state = JSON.parse(rootRect.serializeState());
        } catch (e) {
            return;
        }
        state.x = (Number(state.x) || 0) + 36;
        state.y = (Number(state.y) || 0) + 36;
        if (blank) {
            state.currentDisplayText = "";
            state.rawSlideshowText = "";
            state.slideshowEnabled = false;
        }
        const id = StickyNotes.addNote(state, !!blank);
        if (id !== "") {
            closeAllOverlays();
            showToast(blank ? "تمت إضافة ملاحظة جديدة" : "تم تكرار الملاحظة", 1600);
        }
    }

    function deleteNote() {
        if (StickyNotes.notes.length <= 1) {
            showToast("لا يمكن حذف الملاحظة الوحيدة", 1800);
            return;
        }
        const id = window.noteId;
        closeAllOverlays();
        StickyNotes.removeNote(id);
    }

    function syncFromStore() {
        if (!window.noteId || !StickyNotes.loaded) return;
        const state = StickyNotes.stateFor(window.noteId);
        if (!state) return;
        let text = "{}";
        try {
            text = JSON.stringify(state);
        } catch (e) {
            return;
        }
        if (rootRect.stateReady && rootRect.sameState(text)) {
            rootRect.lastSavedJson = rootRect.serializeState();
            return;
        }
        const wasReady = rootRect.stateReady;
        if (!wasReady) rootRect.stateReady = true;
        if (rootRect.applyState(text)) {
            rootRect.lastSavedJson = rootRect.serializeState();
            if (!wasReady) rootRect.scheduleSave();
        } else if (!wasReady) {
            rootRect.lastSavedJson = "";
            rootRect.scheduleSave();
        }
    }

    function handleNoteHover(hovered) {
        if (hovered) {
            StickyNotes.setActive(window.noteId);
            toolbarActive = true;
            toolbarHideTimer.stop();
        } else if (!toolbarHover.hovered && !rootRect.isEditing) {
            toolbarHideTimer.restart();
        }
    }

    function handleToolbarHover(hovered) {
        if (hovered) {
            StickyNotes.setActive(window.noteId);
            toolbarActive = true;
            toolbarHideTimer.stop();
        } else if (!rootHover.hovered && !rootRect.isEditing) {
            toolbarHideTimer.restart();
        }
    }

    function scheduleClamp() {
        clampTimer.restart();
    }

    // =====================================================
    //  قنوات الألوان (QtQuick.Dialogs)
    // =====================================================
    ColorDialog {
        id: textColorDialog
        title: "اختر اللون الأساسي للنص"
        onAccepted: rootRect.customColor = window.colorHex(selectedColor)
    }
    ColorDialog {
        id: secondaryColorDialog
        title: "اختر لون التدرج الثاني"
        onAccepted: rootRect.secondaryColor = window.colorHex(selectedColor)
    }
    ColorDialog {
        id: bgColorDialog
        title: "اختر لون الخلفية"
        onAccepted: rootRect.bgColor = window.colorHex(selectedColor)
    }
    ColorDialog {
        id: shadowColorDialog
        title: "اختر لون ظل النص"
        onAccepted: rootRect.shadowColor = window.colorHex(selectedColor)
    }

    // =====================================================
    //  عنصر القناع الخالي (بديل آمن عن null)
    // =====================================================
    Item {
        id: fullScreenMask
        anchors.fill: parent
    }
    Item {
        id: emptyMaskItem
        width: 0
        height: 0
        visible: false
    }
    // حدود الملاحظة المدوّرة (Region.item لا يحسب الدوران صح)
    Item {
        id: noteMaskItem
        readonly property rect bounds: window.noteBounds
        x: Math.floor(bounds.x) - 4
        y: Math.floor(bounds.y) - 4
        width: Math.ceil(bounds.width) + 8
        height: Math.ceil(bounds.height) + 8
    }

    // خلفية الكتابة: أي نقرة خارج الملاحظة تحفظ التعديل
    MouseArea {
        id: editBackdrop
        anchors.fill: parent
        z: 5
        visible: rootRect.isEditing && !window.widgetHidden
        enabled: visible
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: rootRect.commitEdit()
    }

    // =====================================================
    //  الملاحظة نفسها
    // =====================================================
    Item {
        id: rootRect
        z: 10
        visible: !window.widgetHidden

        x: 100
        y: 100
        transformOrigin: Item.Center

        // ---------- الخصائص المحفوظة (متوافقة مع الملف القديم) ----------
        property bool isEditing: false
        property string editOriginalText: ""
        property bool isLocked: false
        property real customFontSize: 16
        property string customColor: "#cdd6f4"
        property string secondaryColor: "#f5c2e7"
        property bool useGradient: false
        property bool useMatugen: false
        property string customFontFamily: "sans-serif"
        readonly property bool isAutoFont: window.isAutoFont(customFontFamily)
        property bool isBold: true
        property bool isItalic: false
        property bool autoAlignment: true
        property int customAlignment: Text.AlignRight
        property real customLineHeight: 1.0
        property real bgOpacity: 0.0
        property string bgColor: "#000000"
        property bool useShadow: false
        property real shadowRadius: 6
        property string shadowColor: "#000000"
        property bool slideshowEnabled: false
        property int slideshowInterval: 5
        property bool randomMode: false
        property string currentDisplayText: "Hello world"
        property string rawSlideshowText: "Hello world\nمرحباً بك\nKeep coding!"
        property var textList: ["Hello world", "مرحباً بك", "Keep coding!"]
        property int currentIndex: 0
        property real maxTextWidth: 560
        property real bgRadius: 16

        // ---------- حالة التخزين ----------
        property bool stateReady: false
        property bool applyingState: false
        property string lastSavedJson: ""

        // ---------- ألوان نشطة ----------
        readonly property color activeColor: rootRect.useMatugen ? Qt.color(Colors.primary) : Qt.color(rootRect.customColor)
        readonly property color activeSecondaryColor: rootRect.useMatugen ? Qt.color(Colors.secondary) : Qt.color(rootRect.secondaryColor)

        // ---------- القياس والتمدد ----------
        readonly property real edgeMargin: 12
        readonly property real padH: 20
        readonly property real padV: 16
        readonly property string measuredText: isEditing ? customInput.text : currentDisplayText
        readonly property bool rtlText: window.isRtlText(measuredText)
        readonly property int resolvedAlignment: autoAlignment
            ? (rtlText ? Text.AlignRight : Text.AlignLeft)
            : customAlignment

        readonly property real effectiveMaxTextWidth: Math.max(80,
            Math.min(maxTextWidth, (window.width > 0 ? window.width - edgeMargin * 2 : 10000) - padH * 2))

        readonly property real naturalTextWidth: Math.min(measureNowrap.implicitWidth, effectiveMaxTextWidth)
        readonly property real contentWidth: Math.max(isEditing ? 220 : 96, naturalTextWidth)

        readonly property real maxContentHeight: Math.max(80,
            (window.height > 0 ? window.height : 900) - edgeMargin * 2 - padV * 2)

        readonly property real fullContentHeight: rootRect.isEditing
            ? Math.max(8, customInput.contentHeight)
            : Math.max(8, measureWrapped.implicitHeight)

        readonly property real contentHeight: Math.max(isEditing ? 24 : 8, Math.min(fullContentHeight, maxContentHeight))

        width: contentWidth + padH * 2
        height: contentHeight + padV * 2

        // =====================================================
        //  الحفظ والاستعادة
        // =====================================================
        function serializeState() {
            return JSON.stringify({
                x: x,
                y: y,
                rotation: rotation,
                customFontSize: customFontSize,
                isLocked: isLocked,
                customColor: customColor,
                secondaryColor: secondaryColor,
                useGradient: useGradient,
                useMatugen: useMatugen,
                customFontFamily: customFontFamily,
                isBold: isBold,
                isItalic: isItalic,
                autoAlignment: autoAlignment,
                customAlignment: customAlignment,
                customLineHeight: customLineHeight,
                bgOpacity: bgOpacity,
                bgColor: bgColor,
                useShadow: useShadow,
                shadowRadius: shadowRadius,
                shadowColor: shadowColor,
                slideshowEnabled: slideshowEnabled,
                slideshowInterval: slideshowInterval,
                randomMode: randomMode,
                currentDisplayText: currentDisplayText,
                rawSlideshowText: rawSlideshowText,
                maxTextWidth: maxTextWidth,
                bgRadius: bgRadius
            }, null, 2);
        }

        function sameState(jsonText) {
            try {
                const a = JSON.parse(jsonText);
                const b = JSON.parse(serializeState());
                return JSON.stringify(a) === JSON.stringify(b);
            } catch (e) {
                return false;
            }
        }

        function scheduleSave() {
            if (!stateReady || applyingState) return;
            saveTimer.restart();
        }

        function applyState(jsonText) {
            let d;
            try {
                d = JSON.parse(jsonText);
            } catch (e) {
                console.log("sticky-note state parse error:", e);
                return false;
            }
            if (!d || typeof d !== "object") return false;

            const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
            const num = (v, fallback) => (typeof v === "number" && isFinite(v)) ? v : fallback;
            const bool = (v, fallback) => (typeof v === "boolean") ? v : fallback;
            const str = (v, fallback) => (typeof v === "string" && v.trim() !== "") ? v : fallback;
            const namedColors = ("aliceblue antiquewhite aqua aquamarine azure beige bisque black blanchedalmond blue blueviolet brown burlywood cadetblue chartreuse chocolate coral cornflowerblue cornsilk crimson cyan darkblue darkcyan darkgoldenrod darkgray darkgreen darkgrey darkkhaki darkmagenta darkolivegreen darkorange darkorchid darkred darksalmon darkseagreen darkslateblue darkslategray darkslategrey darkturquoise darkviolet deeppink deepskyblue dimgray dimgrey dodgerblue firebrick floralwhite forestgreen fuchsia gainsboro ghostwhite gold goldenrod gray green greenyellow grey honeydew hotpink indianred indigo ivory khaki lavender lavenderblush lawngreen lemonchiffon lightblue lightcoral lightcyan lightgoldenrodyellow lightgray lightgreen lightgrey lightpink lightsalmon lightseagreen lightskyblue lightslategray lightslategrey lightsteelblue lightyellow lime limegreen linen magenta maroon mediumaquamarine mediumblue mediumorchid mediumpurple mediumseagreen mediumslateblue mediumspringgreen mediumturquoise mediumvioletred midnightblue mintcream mistyrose moccasin navajowhite navy oldlace olive olivedrab orange orangered orchid palegoldenrod palegreen paleturquoise palevioletred papayawhip peachpuff peru pink plum powderblue purple rebeccapurple red rosybrown royalblue saddlebrown salmon sandybrown seagreen seashell sienna silver skyblue slateblue slategray slategrey snow springgreen steelblue tan teal thistle tomato transparent turquoise violet wheat white whitesmoke yellow yellowgreen").split(" ");
            const color = (v, fallback) => {
                if (typeof v !== "string") return fallback;
                const s = v.trim().toLowerCase();
                if (/^#(?:[0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8}|[0-9a-f]{9}|[0-9a-f]{12})$/.test(s)) return v.trim();
                if (namedColors.indexOf(s) !== -1) return v.trim();
                return fallback;
            };

            applyingState = true;
            let ok = false;
            try {
                if (typeof d.x === "number" && isFinite(d.x)) x = d.x;
                if (typeof d.y === "number" && isFinite(d.y)) y = d.y;
                if (typeof d.rotation === "number" && isFinite(d.rotation)) rotation = d.rotation;
                customFontSize = clamp(num(d.customFontSize, customFontSize), 10, 150);
                isLocked = bool(d.isLocked, isLocked);
                customColor = color(d.customColor, customColor);
                secondaryColor = color(d.secondaryColor, secondaryColor);
                useGradient = bool(d.useGradient, useGradient);
                useMatugen = bool(d.useMatugen, useMatugen);
                const rawFam = (typeof d.customFontFamily === "string" && d.customFontFamily.trim() !== "")
                    ? d.customFontFamily.trim() : customFontFamily;
                customFontFamily = (rawFam === "auto" || rawFam === "default") ? window.autoFontSentinel : rawFam;
                isBold = bool(d.isBold, isBold);
                if (typeof d.isItalic === "boolean") isItalic = d.isItalic;
                const al = num(d.customAlignment, customAlignment);
                customAlignment = (al === Text.AlignLeft || al === Text.AlignHCenter || al === Text.AlignRight) ? al : Text.AlignRight;
                // الملفات القديمة كانت تحفظ AlignRight كافتراضي دائماً؛ نعتبره تلقائياً،
                // أما المحاذاة اليسرى/الوسطى المحفوظة قديماً فتبقى يدوية.
                if (typeof d.autoAlignment === "boolean")
                    autoAlignment = d.autoAlignment;
                else
                    autoAlignment = (typeof d.customAlignment !== "number" || customAlignment === Text.AlignRight);
                customLineHeight = clamp(num(d.customLineHeight, customLineHeight), 0.6, 3.0);
                bgOpacity = clamp(num(d.bgOpacity, bgOpacity), 0, 1);
                bgColor = color(d.bgColor, bgColor);
                useShadow = bool(d.useShadow, useShadow);
                shadowRadius = clamp(num(d.shadowRadius, shadowRadius), 0, 30);
                shadowColor = color(d.shadowColor, shadowColor);
                slideshowEnabled = bool(d.slideshowEnabled, slideshowEnabled);
                slideshowInterval = Math.round(clamp(num(d.slideshowInterval, slideshowInterval), 1, 3600));
                randomMode = bool(d.randomMode, randomMode);
                if (typeof d.currentDisplayText === "string") currentDisplayText = d.currentDisplayText;
                if (typeof d.rawSlideshowText === "string") rawSlideshowText = d.rawSlideshowText;
                if (typeof d.maxTextWidth === "number" && isFinite(d.maxTextWidth))
                    maxTextWidth = clamp(d.maxTextWidth, 160, 4000);
                if (typeof d.bgRadius === "number" && isFinite(d.bgRadius))
                    bgRadius = clamp(d.bgRadius, 0, 60);

                rebuildTextList();
                lastSavedJson = serializeState();
                ok = true;
                return true;
            } catch (e) {
                console.log("sticky-note: failed to apply state:", e);
                return false;
            } finally {
                applyingState = false;
                if (ok) clampTimer.restart();
            }
        }

        function rebuildTextList() {
            const lines = rawSlideshowText.split("\n")
                .map(l => l.trim())
                .filter(l => l !== "");
            textList = lines;
            if (textList.length === 0) currentIndex = 0;
            else if (currentIndex < 0 || currentIndex >= textList.length) currentIndex = 0;
        }

        function boundingBox() {
            const w = width;
            const h = height;
            const cx = x + w / 2;
            const cy = y + h / 2;
            const rad = rotation * Math.PI / 180;
            const c = Math.cos(rad);
            const s = Math.sin(rad);
            const xs = [-w / 2, w / 2, w / 2, -w / 2];
            const ys = [-h / 2, -h / 2, h / 2, h / 2];
            let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
            for (let i = 0; i < 4; i++) {
                const px = cx + xs[i] * c - ys[i] * s;
                const py = cy + xs[i] * s + ys[i] * c;
                if (px < minX) minX = px;
                if (px > maxX) maxX = px;
                if (py < minY) minY = py;
                if (py > maxY) maxY = py;
            }
            return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
        }

        function clampToWindow() {
            if (window.width <= 0 || window.height <= 0) return;
            if (!isFinite(x) || !isFinite(y)) {
                x = 100;
                y = 100;
            }
            const m = edgeMargin;
            const b = boundingBox();
            const availW = window.width - 2 * m;
            const availH = window.height - 2 * m;
            let dx = 0;
            let dy = 0;
            if (b.width >= availW) dx = (window.width - b.width) / 2 - b.x;
            else if (b.x < m) dx = m - b.x;
            else if (b.x + b.width > window.width - m) dx = (window.width - m) - (b.x + b.width);

            if (b.height >= availH) dy = (window.height - b.height) / 2 - b.y;
            else if (b.y < m) dy = m - b.y;
            else if (b.y + b.height > window.height - m) dy = (window.height - m) - (b.y + b.height);

            if (Math.abs(dx) > 0.01) x += dx;
            if (Math.abs(dy) > 0.01) y += dy;
        }

        // =====================================================
        //  التعديل
        // =====================================================
        function beginEdit(selectAll) {
            if (window.widgetHidden) return;
            StickyNotes.setActive(window.noteId);
            if (isEditing) {
                customInput.forceActiveFocus();
                return;
            }
            window.closeAllOverlays();
            editOriginalText = currentDisplayText;
            customInput.text = currentDisplayText;
            editFlick.contentY = 0;
            displayFlick.contentY = 0;
            isEditing = true;
            Qt.callLater(function() {
                if (!rootRect.isEditing) return;
                customInput.forceActiveFocus();
                if (selectAll) customInput.selectAll();
                else customInput.cursorPosition = customInput.text.length;
                ensureCursorVisible();
            });
        }

        function commitEdit() {
            if (!isEditing) return;
            const t = customInput.text;
            isEditing = false;
            currentDisplayText = t;
            customInput.focus = false;
            editFlick.contentY = 0;
            window.scheduleClamp();
        }

        function cancelEdit() {
            if (!isEditing) return;
            isEditing = false;
            customInput.text = editOriginalText;
            customInput.focus = false;
            editFlick.contentY = 0;
        }

        function ensureCursorVisible() {
            if (!rootRect.isEditing) return;
            const r = customInput.cursorRectangle;
            const maxY = Math.max(0, customInput.height - editFlick.height);
            let cy = Math.max(0, Math.min(editFlick.contentY, maxY));
            if (r.y < cy) cy = Math.max(0, r.y - 2);
            else if (r.y + r.height > cy + editFlick.height) cy = Math.min(maxY, r.y + r.height - editFlick.height + 2);
            editFlick.contentY = cy;
        }

        function setFontSizeCentered(nextSize) {
            const size = Math.max(10, Math.min(150, nextSize));
            if (Math.abs(size - customFontSize) < 0.0001) return;
            const cx = x + width / 2;
            const cy = y + height / 2;
            customFontSize = size;
            x = cx - width / 2;
            y = cy - height / 2;
        }

        function snapRotation(raw, modifiers) {
            let r = raw;
            if (modifiers & Qt.ShiftModifier) {
                // Shift: خطوات 15° سريعة
                r = Math.round(r / 15) * 15;
            } else if (modifiers & Qt.ControlModifier) {
                // Ctrl: أرقام صحيحة (خطوة 1°) للتثبيت الدقيق
                r = Math.round(r);
            }
            return r;
        }

        function normalizeRotation(deg) {
            if (!isFinite(deg)) return 0;
            let r = ((deg % 360) + 360) % 360;
            if (r > 180) r -= 360;
            if (Math.abs(r) < 0.0001) r = 0;
            return r;
        }

        function displayAngle(deg) {
            if (!isFinite(deg)) return 0;
            let a = Math.round((((deg % 360) + 360) % 360) * 10) / 10;
            if (a >= 360) a = 0;
            return a;
        }

        function resetDefaults() {
            customFontSize = 16;
            customColor = "#cdd6f4";
            secondaryColor = "#f5c2e7";
            customFontFamily = window.autoFontSentinel;
            isBold = true;
            isItalic = false;
            autoAlignment = true;
            customAlignment = Text.AlignRight;
            customLineHeight = 1.0;
            rotation = 0;
            useGradient = false;
            useMatugen = false;
            bgOpacity = 0.0;
            bgColor = "#000000";
            useShadow = false;
            shadowRadius = 6;
            shadowColor = "#000000";
            maxTextWidth = 560;
            bgRadius = 16;
            slideshowEnabled = false;
            slideshowInterval = 5;
            randomMode = false;
            isLocked = false;
            window.scheduleClamp();
        }

        // ---------- حفظ تلقائي عند أي تغيير في الخصائص المحفوظة ----------
        onXChanged: scheduleSave()
        onYChanged: scheduleSave()
        onRotationChanged: scheduleSave()
        onCustomFontSizeChanged: {
            scheduleSave();
            if (!resizeArea.pressed)
                window.scheduleClamp();
        }
        onIsLockedChanged: scheduleSave()
        onCustomColorChanged: scheduleSave()
        onSecondaryColorChanged: scheduleSave()
        onUseGradientChanged: scheduleSave()
        onUseMatugenChanged: scheduleSave()
        onCustomFontFamilyChanged: scheduleSave()
        onIsBoldChanged: scheduleSave()
        onIsItalicChanged: scheduleSave()
        onAutoAlignmentChanged: scheduleSave()
        onCustomAlignmentChanged: scheduleSave()
        onCustomLineHeightChanged: scheduleSave()
        onBgOpacityChanged: scheduleSave()
        onBgColorChanged: scheduleSave()
        onUseShadowChanged: scheduleSave()
        onShadowRadiusChanged: scheduleSave()
        onShadowColorChanged: scheduleSave()
        onSlideshowEnabledChanged: {
            if (!applyingState && slideshowEnabled && textList.length > 0) {
                currentIndex = 0;
                currentDisplayText = textList[0];
            }
            scheduleSave();
        }
        onSlideshowIntervalChanged: scheduleSave()
        onRandomModeChanged: scheduleSave()
        onCurrentDisplayTextChanged: scheduleSave()
        onRawSlideshowTextChanged: {
            rebuildTextList();
            scheduleSave();
        }
        onMaxTextWidthChanged: scheduleSave()
        onBgRadiusChanged: scheduleSave()

        // =====================================================
        //  عناصر القياس المخفية
        // =====================================================
        Text {
            id: measureNowrap
            visible: false
            text: rootRect.measuredText
            color: "transparent"
            font.family: window.resolvedFontFamily
            font.pixelSize: Math.round(rootRect.customFontSize)
            font.bold: rootRect.isBold
            font.italic: rootRect.isItalic
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
        }

        Text {
            id: measureWrapped
            visible: false
            width: rootRect.contentWidth
            text: rootRect.measuredText
            color: "transparent"
            font.family: window.resolvedFontFamily
            font.pixelSize: Math.round(rootRect.customFontSize)
            font.bold: rootRect.isBold
            font.italic: rootRect.isItalic
            textFormat: Text.PlainText
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            lineHeight: rootRect.customLineHeight
            lineHeightMode: Text.ProportionalHeight
        }

        // =====================================================
        //  المظهر: ظل البطاقة، الخلفية، الإطار
        // =====================================================
        RectangularShadow {
            anchors.fill: bgRect
            z: -1
            radius: bgRect.radius
            blur: 24
            offset: Qt.vector2d(0, 7)
            spread: 0
            color: Qt.rgba(0, 0, 0, 0.5)
            cached: true
            visible: rootRect.bgOpacity > 0 || rootRect.isEditing
        }

        Rectangle {
            id: bgRect
            anchors.fill: parent
            radius: rootRect.bgRadius
            color: rootRect.bgColor
            opacity: rootRect.isEditing ? Math.max(rootRect.bgOpacity, 0.74) : rootRect.bgOpacity
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            id: outlineRect
            anchors.fill: parent
            radius: rootRect.bgRadius
            color: "transparent"
            border.width: rootRect.isEditing ? 1.5 : 1
            border.color: rootRect.isEditing
                ? Theme.primary
                : rootHover.hovered
                    ? Theme.alpha(rootRect.activeColor, 0.42)
                    : (bgRect.visible ? Theme.alpha(rootRect.activeColor, 0.10) : "transparent")
            Behavior on border.color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            enabled: rootRect.isEditing
            acceptedButtons: Qt.LeftButton
            onClicked: customInput.forceActiveFocus()
        }

        // =====================================================
        //  وضع العرض
        // =====================================================
        Flickable {
            id: displayFlick
            x: rootRect.padH
            y: rootRect.padV
            width: rootRect.contentWidth
            height: rootRect.contentHeight
            visible: !rootRect.isEditing
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: textFx.height
            onHeightChanged: displayFlick.clampDisplayScroll()
            onContentHeightChanged: displayFlick.clampDisplayScroll()

            function clampDisplayScroll() {
                const maxY = Math.max(0, contentHeight - height);
                if (contentY > maxY) contentY = maxY;
                if (contentY < 0) contentY = 0;
            }

            Item {
                id: textFx
                width: displayFlick.width
                height: displayText.implicitHeight
                y: Math.max(0, (displayFlick.height - height) / 2)
                layer.enabled: rootRect.useShadow
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: rootRect.shadowColor
                    blurMax: Math.max(1, rootRect.shadowRadius)
                    shadowBlur: 1.0
                    shadowOpacity: 0.9
                    shadowHorizontalOffset: 2
                    shadowVerticalOffset: 2
                    autoPaddingEnabled: true
                }

                Text {
                    id: displayText
                    width: parent.width
                    text: rootRect.currentDisplayText
                    color: rootRect.activeColor
                    font.family: window.resolvedFontFamily
                    font.pixelSize: Math.round(rootRect.customFontSize)
                    font.bold: rootRect.isBold
                    font.italic: rootRect.isItalic
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: rootRect.customLineHeight
                    lineHeightMode: Text.ProportionalHeight
                    horizontalAlignment: rootRect.resolvedAlignment
                    verticalAlignment: Text.AlignVCenter
                }

                LinearGradient {
                    anchors.fill: displayText
                    source: displayText
                    visible: rootRect.useGradient
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: rootRect.activeColor }
                        GradientStop { position: 1.0; color: rootRect.activeSecondaryColor }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: !rootRect.isEditing && rootRect.currentDisplayText.trim() === "" && rootHover.hovered
                text: "ملاحظة فارغة"
                color: Theme.alpha(Theme.fg, 0.55)
                font.family: Theme.font
                font.pixelSize: 12
            }
        }

        // =====================================================
        //  وضع الكتابة
        // =====================================================
        Flickable {
            id: editFlick
            x: rootRect.padH
            y: rootRect.padV
            width: rootRect.contentWidth
            height: rootRect.contentHeight
            visible: rootRect.isEditing
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: customInput.height
            onHeightChanged: rootRect.ensureCursorVisible()
            onContentHeightChanged: {
                const maxY = Math.max(0, contentHeight - height);
                if (contentY > maxY) contentY = maxY;
                if (contentY < 0) contentY = 0;
            }

            TextEdit {
                id: customInput
                width: editFlick.width
                height: Math.max(contentHeight, 1)
                y: Math.max(0, (editFlick.height - height) / 2)
                text: rootRect.currentDisplayText
                color: rootRect.activeColor
                selectionColor: Theme.alpha(Theme.primary, 0.38)
                selectedTextColor: rootRect.activeColor
                font.family: window.resolvedFontFamily
                font.pixelSize: Math.round(rootRect.customFontSize)
                font.bold: rootRect.isBold
                font.italic: rootRect.isItalic
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                horizontalAlignment: rootRect.resolvedAlignment
                verticalAlignment: TextEdit.AlignTop
                selectByMouse: true
                persistentSelection: false
                onCursorRectangleChanged: rootRect.ensureCursorVisible()
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (event.modifiers & Qt.ShiftModifier) return;
                        rootRect.commitEdit();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        rootRect.cancelEdit();
                        event.accepted = true;
                    }
                }
            }
        }

        // مؤشر التمرير للنص الطويل (وضع العرض)
        Rectangle {
            visible: displayFlick.visible && displayFlick.contentHeight > displayFlick.height + 1
            width: 3
            radius: 1.5
            color: Theme.alpha(rootRect.activeColor, 0.38)
            height: Math.max(18, rootRect.contentHeight * rootRect.contentHeight / Math.max(1, displayFlick.contentHeight))
            x: rootRect.width - 8
            y: rootRect.padV + (rootRect.contentHeight - height)
                * (displayFlick.contentY / Math.max(1, displayFlick.contentHeight - displayFlick.height))
        }

        // مؤشر التمرير للنص الطويل (وضع الكتابة)
        Rectangle {
            visible: editFlick.visible && editFlick.contentHeight > editFlick.height + 1
            width: 3
            radius: 1.5
            color: Theme.alpha(rootRect.activeColor, 0.38)
            height: Math.max(18, rootRect.contentHeight * rootRect.contentHeight / Math.max(1, editFlick.contentHeight))
            x: rootRect.width - 8
            y: rootRect.padV + (rootRect.contentHeight - height)
                * (editFlick.contentY / Math.max(1, editFlick.contentHeight - editFlick.height))
        }

        // =====================================================
        //  السحب، النقر المزدوج، عجلة الماوس
        // =====================================================
        HoverHandler {
            id: rootHover
            onHoveredChanged: window.handleNoteHover(hovered)
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            enabled: !rootRect.isEditing && !window.anyOverlayOpen && !resizeArea.pressed && !rotateArea.pressed
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            drag.target: rootRect.isLocked ? null : rootRect
            drag.axis: Drag.XAndYAxis
            cursorShape: rootRect.isLocked
                ? Qt.ArrowCursor
                : (drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    const p = dragArea.mapToItem(null, mouse.x, mouse.y);
                    window.openMenuAt(p.x, p.y);
                }
            }
            onDoubleClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton)
                    rootRect.beginEdit(true);
            }
            onReleased: {
                if (!rootRect.isLocked)
                    clampTimer.restart();
            }
        }

        WheelHandler {
            id: noteWheel
            property real zoomAccum: 0
            onWheel: (event) => {
                if (event.modifiers & Qt.ControlModifier) {
                    const delta = event.angleDelta.y !== 0
                        ? event.angleDelta.y
                        : event.pixelDelta.y * 6;
                    if (delta !== 0) {
                        zoomAccum += delta;
                        const threshold = 120;
                        if (Math.abs(zoomAccum) >= threshold) {
                            const dir = zoomAccum > 0 ? 1 : -1;
                            const steps = Math.floor(Math.abs(zoomAccum) / threshold);
                            zoomAccum -= dir * steps * threshold;
                            const next = rootRect.customFontSize + dir * steps;
                            rootRect.setFontSizeCentered(next);
                        }
                        event.accepted = true;
                    }
                    return;
                }
                if (rootRect.isEditing) {
                    const maxY = Math.max(0, customInput.height - editFlick.height);
                    if (maxY > 0) {
                        editFlick.contentY = Math.max(0, Math.min(maxY, editFlick.contentY - event.angleDelta.y * 0.5));
                        event.accepted = true;
                    }
                } else {
                    const maxY = Math.max(0, displayFlick.contentHeight - displayFlick.height);
                    if (maxY > 0) {
                        displayFlick.contentY = Math.max(0, Math.min(maxY, displayFlick.contentY - event.angleDelta.y * 0.5));
                        event.accepted = true;
                    }
                }
            }
        }

        // =====================================================
        //  مقابض التحجيم والتدوير
        // =====================================================
        Item {
            id: resizeHandle
            width: 26
            height: 26
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 3
            anchors.bottomMargin: 3
            visible: opacity > 0
            opacity: (rootHover.hovered || resizeArea.pressed)
                && !rootRect.isLocked && !rootRect.isEditing && !window.anyOverlayOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

            HoverHandler {
                id: resizeHover
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Theme.alpha(Theme.surfaceHigh, 0.94)
                border.width: 1
                border.color: resizeArea.pressed ? Theme.primary : Theme.alpha(Theme.primary, 0.55)
                Text {
                    anchors.centerIn: parent
                    text: "open_in_full"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 14
                    color: Theme.primary
                }
            }

            MouseArea {
                id: resizeArea
                anchors.fill: parent
                cursorShape: Qt.SizeFDiagCursor
                property real centerX: 0
                property real centerY: 0
                property real initialRotation: 0
                property real initialFontSize: 16
                property real initialVecX: 1
                property real initialVecY: 0
                onPressed: (mouse) => {
                    const mapped = mapToItem(null, mouse.x, mouse.y);
                    const center = rootRect.mapToItem(null, rootRect.width / 2, rootRect.height / 2);
                    centerX = center.x;
                    centerY = center.y;
                    initialFontSize = rootRect.customFontSize;
                    initialRotation = rootRect.rotation;
                    const rad = -initialRotation * Math.PI / 180;
                    const cos = Math.cos(rad);
                    const sin = Math.sin(rad);
                    const dx = mapped.x - centerX;
                    const dy = mapped.y - centerY;
                    initialVecX = dx * cos - dy * sin;
                    initialVecY = dx * sin + dy * cos;
                }
                onPositionChanged: (mouse) => {
                    if (mouse.buttons & Qt.LeftButton) {
                        const mapped = mapToItem(null, mouse.x, mouse.y);
                        const rad = -initialRotation * Math.PI / 180;
                        const cos = Math.cos(rad);
                        const sin = Math.sin(rad);
                        const dx = mapped.x - centerX;
                        const dy = mapped.y - centerY;
                        const localX = dx * cos - dy * sin;
                        const localY = dx * sin + dy * cos;
                        const denom = initialVecX * initialVecX + initialVecY * initialVecY;
                        const projection = denom > 0.001
                            ? (localX * initialVecX + localY * initialVecY) / denom
                            : 1;
                        let rawSize = initialFontSize * Math.max(0, projection);
                        rawSize = Math.max(10, Math.min(150, rawSize));
                        if (mouse.modifiers & Qt.ShiftModifier)
                            rawSize = Math.max(10, Math.min(150, Math.round(rawSize / 5) * 5));
                        else if (mouse.modifiers & Qt.ControlModifier)
                            rawSize = Math.max(10, Math.min(150, Math.round(rawSize)));
                        rootRect.setFontSizeCentered(rawSize);
                    }
                }
                onReleased: {
                    rootRect.setFontSizeCentered(Math.round(rootRect.customFontSize));
                    clampTimer.restart();
                }
                onCanceled: {
                    rootRect.setFontSizeCentered(Math.round(rootRect.customFontSize));
                    clampTimer.restart();
                }
            }
        }

        Item {
            id: rotateHandle
            width: 26
            height: 26
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 3
            anchors.bottomMargin: 3
            visible: opacity > 0
            opacity: (rootHover.hovered || rotateArea.pressed)
                && !rootRect.isLocked && !rootRect.isEditing && !window.anyOverlayOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

            HoverHandler {
                id: rotateHover
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Theme.alpha(Theme.surfaceHigh, 0.94)
                border.width: 1
                border.color: rotateArea.pressed ? Theme.secondary : Theme.alpha(Theme.secondary, 0.55)
                Text {
                    anchors.centerIn: parent
                    text: "rotate_right"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 15
                    color: Theme.secondary
                }
            }

            MouseArea {
                id: rotateArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                property real lastAngle: 0
                property real accumulatedRotation: 0
                onPressed: (mouse) => {
                    const center = rootRect.mapToItem(null, rootRect.width / 2, rootRect.height / 2);
                    const m = mapToItem(null, mouse.x, mouse.y);
                    lastAngle = Math.atan2(m.y - center.y, m.x - center.x) * 180 / Math.PI;
                    accumulatedRotation = rootRect.rotation;
                }
                onPositionChanged: (mouse) => {
                    if (mouse.buttons & Qt.LeftButton) {
                        const center = rootRect.mapToItem(null, rootRect.width / 2, rootRect.height / 2);
                        const m = mapToItem(null, mouse.x, mouse.y);
                        const currentAngle = Math.atan2(m.y - center.y, m.x - center.x) * 180 / Math.PI;
                        let delta = currentAngle - lastAngle;
                        if (delta > 180) delta -= 360;
                        else if (delta < -180) delta += 360;
                        lastAngle = currentAngle;
                        accumulatedRotation += delta;
                        rootRect.rotation = rootRect.normalizeRotation(
                            rootRect.snapRotation(accumulatedRotation, mouse.modifiers));
                    }
                }
                onReleased: {
                    rootRect.rotation = rootRect.normalizeRotation(rootRect.rotation);
                    clampTimer.restart();
                }
                onCanceled: {
                    rootRect.rotation = rootRect.normalizeRotation(rootRect.rotation);
                    clampTimer.restart();
                }
            }
        }

        // =====================================================
        //  مؤقت عرض الشرائح
        // =====================================================
        Timer {
            id: slideshowTimer
            interval: Math.max(1, rootRect.slideshowInterval) * 1000
            running: rootRect.slideshowEnabled
                && !rootRect.isEditing
                && !window.widgetHidden
                && !window.anyOverlayOpen
                && rootRect.textList.length > 1
            repeat: true
            onTriggered: {
                const list = rootRect.textList;
                if (list.length === 0) return;
                if (rootRect.randomMode) {
                    if (list.length > 1) {
                        let next = rootRect.currentIndex;
                        let guard = 0;
                        while (next === rootRect.currentIndex && guard < 20) {
                            next = Math.floor(Math.random() * list.length);
                            guard++;
                        }
                        rootRect.currentIndex = next;
                    } else rootRect.currentIndex = 0;
                } else {
                    rootRect.currentIndex = (rootRect.currentIndex + 1) % list.length;
                }
                rootRect.currentDisplayText = list[rootRect.currentIndex];
            }
        }

        // =====================================================
        //  الحفظ عبر مخزن الملاحظات المشترك (StickyNotes)
        // =====================================================
        Timer {
            id: saveTimer
            interval: 600
            repeat: false
            onTriggered: {
                if (!rootRect.stateReady || rootRect.applyingState) return;
                const json = rootRect.serializeState();
                if (json === rootRect.lastSavedJson) return;
                rootRect.lastSavedJson = json;
                try {
                    StickyNotes.updateNote(window.noteId, JSON.parse(json));
                } catch (e) {
                    console.log("sticky-note: failed to update store:", e);
                }
            }
        }
    }

    // =====================================================
    //  شريط الأدوات العائم
    // =====================================================
    Item {
        id: toolbar
        z: 20
        visible: opacity > 0
        opacity: window.toolbarShown ? 1 : 0
        scale: window.toolbarShown ? 1 : 0.94
        transformOrigin: Item.Center
        width: toolbarRow.implicitWidth + 20
        height: 44
        x: Math.max(8, Math.min(window.noteBounds.x + (window.noteBounds.width - width) / 2,
                Math.max(8, window.width - width - 8)))
        y: {
            const b = window.noteBounds;
            const above = b.y - height - 10;
            if (above >= 8) return above;
            return Math.max(8, Math.min(b.y + b.height + 10, Math.max(8, window.height - height - 8)));
        }
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RectangularShadow {
            anchors.fill: toolbarBg
            z: -1
            radius: toolbarBg.radius
            blur: 20
            offset: Qt.vector2d(0, 6)
            color: Qt.rgba(0, 0, 0, 0.45)
            cached: true
        }

        Rectangle {
            id: toolbarBg
            anchors.fill: parent
            radius: 16
            color: Theme.alpha(Theme.surfaceHigh, 0.97)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        HoverHandler {
            id: toolbarHover
            onHoveredChanged: window.handleToolbarHover(hovered)
        }

        RowLayout {
            id: toolbarRow
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            spacing: 3

            // وضع العرض
            PillBtn {
                visible: !rootRect.isEditing
                text: "تعديل"
                icon: "edit"
                onClicked: rootRect.beginEdit(false)
            }
            PillBtn {
                visible: !rootRect.isEditing
                text: rootRect.isLocked ? "فك التثبيت" : "تثبيت"
                icon: rootRect.isLocked ? "lock" : "lock_open"
                active: rootRect.isLocked
                onClicked: rootRect.isLocked = !rootRect.isLocked
            }
            PillBtn {
                visible: !rootRect.isEditing
                text: rootRect.slideshowEnabled ? "إيقاف التدوير" : "تدوير"
                icon: rootRect.slideshowEnabled ? "pause" : "play_arrow"
                active: rootRect.slideshowEnabled
                onClicked: rootRect.slideshowEnabled = !rootRect.slideshowEnabled
            }
            PillBtn {
                visible: !rootRect.isEditing
                text: "نسخ"
                icon: "content_copy"
                onClicked: window.copyCurrentText()
            }
            PillBtn {
                visible: !rootRect.isEditing
                text: "تكرار"
                icon: "copy_all"
                onClicked: window.duplicateNote(false)
            }
            PillBtn {
                visible: !rootRect.isEditing
                text: "إعدادات"
                icon: "settings"
                onClicked: window.openSettings()
            }

            // وضع الكتابة
            PillBtn {
                visible: rootRect.isEditing
                text: "حفظ"
                icon: "check"
                active: true
                onClicked: rootRect.commitEdit()
            }
            PillBtn {
                visible: rootRect.isEditing
                text: "إلغاء"
                icon: "close"
                onClicked: rootRect.cancelEdit()
            }
            Text {
                visible: rootRect.isEditing
                text: "Enter للحفظ • Shift+Enter لسطر جديد • Esc للإلغاء"
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: 11
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    // شارة تعرض الحجم/الزاوية أثناء التحجيم أو التدوير
    Rectangle {
        id: transformBadge
        z: 30
        visible: resizeArea.pressed || rotateArea.pressed
        opacity: visible ? 1 : 0
        width: badgeText.implicitWidth + 22
        height: 28
        radius: 14
        color: Theme.alpha(Theme.surfaceHigh, 0.97)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.35)
        x: Math.max(8, Math.min(window.noteBounds.x + (window.noteBounds.width - width) / 2,
                Math.max(8, window.width - width - 8)))
        y: {
            const b = window.noteBounds;
            const above = b.y - height - 10;
            if (above >= 8) return above;
            return Math.max(8, Math.min(b.y + b.height + 10, Math.max(8, window.height - height - 8)));
        }

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: resizeArea.pressed
                ? Math.round(rootRect.customFontSize) + " px"
                : rootRect.displayAngle(rootRect.rotation) + "°"
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    // خلفية الإطباق للنوافذ المنبثقة
    MouseArea {
        id: overlayBackdrop
        anchors.fill: parent
        z: 70
        visible: window.anyOverlayOpen
        enabled: visible
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: window.handleBackdropClick()
    }

    // =====================================================
    //  القائمة السياقية (يمين-كليك)
    // =====================================================
    Item {
        id: menuPanel
        z: 100
        property bool opened: false
        property real anchorX: 0
        property real anchorY: 0
        visible: opened || opacity > 0
        opacity: opened ? 1 : 0
        scale: opened ? 1 : 0.94
        width: 256
        height: menuCol.implicitHeight + 16
        x: Math.max(8, Math.min(anchorX, Math.max(8, window.width - width - 8)))
        y: Math.max(8, Math.min(anchorY, Math.max(8, window.height - height - 8)))
        focus: opened
        Keys.onEscapePressed: window.dismissOverlays()
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RectangularShadow {
            anchors.fill: menuBg
            z: -1
            radius: menuBg.radius
            blur: 28
            offset: Qt.vector2d(0, 9)
            color: Qt.rgba(0, 0, 0, 0.5)
            cached: true
        }

        Rectangle {
            id: menuBg
            anchors.fill: parent
            radius: 18
            color: Theme.alpha(Theme.surfaceHigh, 0.97)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Column {
            id: menuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.topMargin: 8
            spacing: 2

            MenuRow {
                icon: "edit"
                text: "تعديل النص"
                onClicked: {
                    window.closeAllOverlays();
                    rootRect.beginEdit(false);
                }
            }
            MenuRow {
                icon: rootRect.isLocked ? "lock" : "lock_open"
                text: rootRect.isLocked ? "فك تثبيت المكان" : "تثبيت المكان"
                active: rootRect.isLocked
                onClicked: {
                    window.closeAllOverlays();
                    rootRect.isLocked = !rootRect.isLocked;
                }
            }
            MenuRow {
                icon: "content_copy"
                text: "نسخ النص"
                onClicked: {
                    window.closeAllOverlays();
                    window.copyCurrentText();
                }
            }
            MenuRow {
                icon: "copy_all"
                text: "تكرار الملاحظة"
                onClicked: {
                    window.closeAllOverlays();
                    window.duplicateNote(false);
                }
            }
            MenuRow {
                icon: "add"
                text: "ملاحظة جديدة"
                onClicked: {
                    window.closeAllOverlays();
                    window.duplicateNote(true);
                }
            }

            Item {
                width: parent.width
                height: 9
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }
            }

            MenuRow {
                icon: rootRect.slideshowEnabled ? "pause" : "play_arrow"
                text: rootRect.slideshowEnabled ? "إيقاف التدوير" : "تشغيل التدوير"
                active: rootRect.slideshowEnabled
                onClicked: {
                    window.closeAllOverlays();
                    rootRect.slideshowEnabled = !rootRect.slideshowEnabled;
                }
            }
            MenuRow {
                icon: "slideshow"
                text: "تعديل نصوص التدوير..."
                onClicked: window.openSlideshowEditor(false)
            }

            Item {
                width: parent.width
                height: 9
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }
            }

            MenuRow {
                icon: "center_focus_strong"
                text: "توسيط الملاحظة"
                onClicked: {
                    window.closeAllOverlays();
                    window.centerOnScreen();
                }
            }
            MenuRow {
                icon: "settings"
                text: "الإعدادات..."
                onClicked: window.openSettings()
            }

            Item {
                width: parent.width
                height: 9
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }
            }

            MenuRow {
                icon: "visibility_off"
                text: "إخفاء الملاحظة"
                onClicked: {
                    window.closeAllOverlays();
                    window.setHidden(true);
                }
            }
            MenuRow {
                icon: "delete"
                text: "حذف الملاحظة"
                danger: true
                enabled: StickyNotes.notes.length > 1
                onClicked: {
                    window.closeAllOverlays();
                    window.deleteNote();
                }
            }
            MenuRow {
                icon: "restart_alt"
                text: "استعادة الإعدادات الافتراضية"
                danger: true
                onClicked: {
                    window.closeAllOverlays();
                    rootRect.resetDefaults();
                    window.showToast("تمت استعادة الإعدادات الافتراضية", 1800);
                }
            }
        }
    }

    // =====================================================
    //  لوحة الإعدادات الكاملة
    // =====================================================
    Item {
        id: settingsPanel
        z: 100
        property bool opened: false
        property point openPos: Qt.point(8, 8)
        visible: opened || opacity > 0
        opacity: opened ? 1 : 0
        scale: opened ? 1 : 0.97
        width: Math.min(408, Math.max(280, window.width - 16))
        height: Math.min(660, Math.max(240, window.height - 24))
        x: openPos.x
        y: openPos.y
        focus: opened
        Keys.onEscapePressed: window.dismissOverlays()
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RectangularShadow {
            anchors.fill: settingsBg
            z: -1
            radius: settingsBg.radius
            blur: 34
            offset: Qt.vector2d(0, 12)
            color: Qt.rgba(0, 0, 0, 0.52)
            cached: true
        }

        Rectangle {
            id: settingsBg
            anchors.fill: parent
            radius: 22
            color: Theme.alpha(Theme.surfaceContainer, 0.98)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: settingsHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                IconBtn {
                    icon: "close"
                    size: 30
                    onClicked: window.dismissOverlays()
                }
                Text {
                    text: "إعدادات الملاحظة"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
                Text {
                    text: "sticky_note_2"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 22
                    color: Theme.primary
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                height: 1
                color: Theme.alpha(Theme.fg, 0.08)
            }
        }

        Flickable {
            id: settingsFlick
            anchors.top: settingsHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 0
            anchors.rightMargin: 0
            anchors.topMargin: 6
            anchors.bottomMargin: 10
            clip: true
            interactive: true
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: settingsCol.implicitHeight + 20
            ScrollBar.vertical: SlimScrollBar {}

            ColumnLayout {
                id: settingsCol
                x: 16
                y: 6
                width: settingsFlick.width - 32
                spacing: 12

                SectionLabel { text: "التدوير التلقائي" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ToggleSwitch {
                        checked: rootRect.slideshowEnabled
                        onToggled: (v) => rootRect.slideshowEnabled = v
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "تشغيل التدوير"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                        }
                        Text {
                            text: "تبديل الملاحظة تلقائياً بين النصوص"
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "الفترة بين كل نص"
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        PillBtn {
                            Layout.fillWidth: true
                            compact: true
                            text: "3 ث"
                            active: rootRect.slideshowInterval === 3
                            onClicked: rootRect.slideshowInterval = 3
                        }
                        PillBtn {
                            Layout.fillWidth: true
                            compact: true
                            text: "5 ث"
                            active: rootRect.slideshowInterval === 5
                            onClicked: rootRect.slideshowInterval = 5
                        }
                        PillBtn {
                            Layout.fillWidth: true
                            compact: true
                            text: "10 ث"
                            active: rootRect.slideshowInterval === 10
                            onClicked: rootRect.slideshowInterval = 10
                        }
                        PillBtn {
                            Layout.fillWidth: true
                            compact: true
                            text: "30 ث"
                            active: rootRect.slideshowInterval === 30
                            onClicked: rootRect.slideshowInterval = 30
                        }
                        PillBtn {
                            Layout.fillWidth: true
                            compact: true
                            text: "60 ث"
                            active: rootRect.slideshowInterval === 60
                            onClicked: rootRect.slideshowInterval = 60
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillBtn {
                        text: "تعديل النصوص..."
                        icon: "edit_note"
                        compact: true
                        onClicked: window.openSlideshowEditor(true)
                    }
                    Item { Layout.fillWidth: true }
                    PillBtn {
                        text: rootRect.randomMode ? "عشوائي" : "بالترتيب"
                        icon: "shuffle"
                        active: rootRect.randomMode
                        compact: true
                        onClicked: rootRect.randomMode = !rootRect.randomMode
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }

                SectionLabel { text: "الخط والنص" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillBtn {
                        text: "تغيير الخط..."
                        icon: "font_download"
                        compact: true
                        onClicked: window.openFontPicker(true)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: rootRect.isAutoFont ? "تلقائي حسب اللغة" : "خط مخصص"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                        Text {
                            text: rootRect.isAutoFont
                                ? (window.languageLabel(window.detectedScript) + " • " + window.resolvedFontFamily)
                                : rootRect.customFontFamily
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillBtn {
                        text: "خطوط اللغات الافتراضية..."
                        icon: "language"
                        compact: true
                        onClicked: window.openLanguageFonts(true)
                    }
                    Text {
                        text: "تُستخدم مع الخط التلقائي"
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 11
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Math.round(rootRect.customFontSize) + " px"
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "حجم الخط"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    SlimSlider {
                        Layout.fillWidth: true
                        from: 10
                        to: 150
                        step: 1
                        controlledValue: rootRect.customFontSize
                        onValueEdited: (v) => rootRect.setFontSizeCentered(v)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    PillBtn {
                        text: "عريض"
                        icon: "format_bold"
                        compact: true
                        active: rootRect.isBold
                        onClicked: rootRect.isBold = !rootRect.isBold
                    }
                    PillBtn {
                        text: "مائل"
                        icon: "format_italic"
                        compact: true
                        active: rootRect.isItalic
                        onClicked: rootRect.isItalic = !rootRect.isItalic
                    }
                    Item { Layout.fillWidth: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "المحاذاة"
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                    Item { Layout.fillWidth: true }
                    PillBtn {
                        text: "تلقائي"
                        icon: "auto_awesome"
                        compact: true
                        active: rootRect.autoAlignment
                        onClicked: rootRect.autoAlignment = true
                    }
                    PillBtn {
                        icon: "format_align_right"
                        compact: true
                        active: !rootRect.autoAlignment && rootRect.customAlignment === Text.AlignRight
                        onClicked: {
                            rootRect.autoAlignment = false;
                            rootRect.customAlignment = Text.AlignRight;
                        }
                    }
                    PillBtn {
                        icon: "format_align_center"
                        compact: true
                        active: !rootRect.autoAlignment && rootRect.customAlignment === Text.AlignHCenter
                        onClicked: {
                            rootRect.autoAlignment = false;
                            rootRect.customAlignment = Text.AlignHCenter;
                        }
                    }
                    PillBtn {
                        icon: "format_align_left"
                        compact: true
                        active: !rootRect.autoAlignment && rootRect.customAlignment === Text.AlignLeft
                        onClicked: {
                            rootRect.autoAlignment = false;
                            rootRect.customAlignment = Text.AlignLeft;
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Number(rootRect.customLineHeight).toFixed(2) + "×"
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "تباعد الأسطر"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    SlimSlider {
                        Layout.fillWidth: true
                        from: 0.6
                        to: 3.0
                        step: 0.05
                        controlledValue: rootRect.customLineHeight
                        onValueEdited: (v) => rootRect.customLineHeight = v
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }

                SectionLabel { text: "الألوان والتأثيرات" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ToggleSwitch {
                        checked: rootRect.useMatugen
                        onToggled: (v) => rootRect.useMatugen = v
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "ألوان Matugen"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                        }
                        Text {
                            text: "يتبع ألوان الخلفية الحالية تلقائياً"
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                ColorRow {
                    Layout.fillWidth: true
                    label: "اللون الأساسي"
                    swatch: rootRect.activeColor
                    valueText: rootRect.useMatugen ? window.colorHex(Colors.primary) : rootRect.customColor
                    dimmed: rootRect.useMatugen
                    onPick: {
                        textColorDialog.selectedColor = Qt.color(rootRect.customColor);
                        textColorDialog.open();
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ToggleSwitch {
                        checked: rootRect.useGradient
                        onToggled: (v) => rootRect.useGradient = v
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "تدرج لوني (Gradient)"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                        }
                        Text {
                            text: "من اللون الأساسي إلى اللون الثاني"
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                ColorRow {
                    Layout.fillWidth: true
                    label: "لون التدرج الثاني"
                    swatch: rootRect.activeSecondaryColor
                    valueText: rootRect.useMatugen ? window.colorHex(Colors.secondary) : rootRect.secondaryColor
                    dimmed: rootRect.useMatugen
                    onPick: {
                        secondaryColorDialog.selectedColor = Qt.color(rootRect.secondaryColor);
                        secondaryColorDialog.open();
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Math.round(rootRect.bgOpacity * 100) + "%"
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "شفافية الخلفية"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    SlimSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: 100
                        step: 1
                        controlledValue: rootRect.bgOpacity * 100
                        onValueEdited: (v) => rootRect.bgOpacity = v / 100
                    }
                }

                ColorRow {
                    Layout.fillWidth: true
                    label: "لون الخلفية"
                    swatch: rootRect.bgColor
                    valueText: rootRect.bgColor
                    onPick: {
                        bgColorDialog.selectedColor = Qt.color(rootRect.bgColor);
                        bgColorDialog.open();
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Math.round(rootRect.bgRadius) + " px"
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "استدارة زوايا الخلفية"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    SlimSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: 40
                        step: 1
                        controlledValue: rootRect.bgRadius
                        onValueEdited: (v) => rootRect.bgRadius = v
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }

                SectionLabel { text: "ظل النص" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ToggleSwitch {
                        checked: rootRect.useShadow
                        onToggled: (v) => rootRect.useShadow = v
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "ظل خلف النص"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                        }
                        Text {
                            text: "يحسّن وضوح النص فوق أي خلفية"
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Math.round(rootRect.shadowRadius) + " px"
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "شدة الظل"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    SlimSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: 30
                        step: 1
                        controlledValue: rootRect.shadowRadius
                        onValueEdited: (v) => rootRect.shadowRadius = v
                    }
                }

                ColorRow {
                    Layout.fillWidth: true
                    label: "لون الظل"
                    swatch: rootRect.shadowColor
                    valueText: rootRect.shadowColor
                    onPick: {
                        shadowColorDialog.selectedColor = Qt.color(rootRect.shadowColor);
                        shadowColorDialog.open();
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.alpha(Theme.fg, 0.08)
                }

                SectionLabel { text: "إجراءات" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    PillBtn {
                        text: "توسيط"
                        icon: "center_focus_strong"
                        compact: true
                        onClicked: window.centerOnScreen()
                    }
                    PillBtn {
                        text: "نسخ النص"
                        icon: "content_copy"
                        compact: true
                        onClicked: window.copyCurrentText()
                    }
                    Item { Layout.fillWidth: true }
                    PillBtn {
                        text: "إخفاء"
                        icon: "visibility_off"
                        compact: true
                        onClicked: window.setHidden(true)
                    }
                }

                PillBtn {
                    Layout.fillWidth: true
                    text: "استعادة الإعدادات الافتراضية"
                    icon: "restart_alt"
                    danger: true
                    onClicked: {
                        rootRect.resetDefaults();
                        window.showToast("تمت استعادة الإعدادات الافتراضية", 1800);
                    }
                }

                Item { Layout.preferredHeight: 4 }
            }
        }
    }

    // =====================================================
    //  نافذة محرر نصوص التدوير
    // =====================================================
    Item {
        id: slideshowEditorPanel
        z: 115
        property bool opened: false
        visible: opened || opacity > 0
        opacity: opened ? 1 : 0
        scale: opened ? 1 : 0.97
        width: Math.min(440, Math.max(280, window.width - 16))
        height: Math.min(400, Math.max(260, window.height - 24))
        x: Math.max(8, (window.width - width) / 2)
        y: Math.max(8, (window.height - height) / 2)
        focus: opened
        Keys.onEscapePressed: window.closeSlideshowEditor()
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        readonly property var previewLines: slideTextEdit.text.split("\n")
            .map(l => l.trim())
            .filter(l => l !== "")

        RectangularShadow {
            anchors.fill: editorBg
            z: -1
            radius: editorBg.radius
            blur: 32
            offset: Qt.vector2d(0, 12)
            color: Qt.rgba(0, 0, 0, 0.52)
            cached: true
        }

        Rectangle {
            id: editorBg
            anchors.fill: parent
            radius: 22
            color: Theme.alpha(Theme.surfaceContainer, 0.98)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: editorHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 50

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                IconBtn {
                    icon: "close"
                    size: 30
                    onClicked: window.closeSlideshowEditor()
                }
                Text {
                    text: "نصوص التدوير"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    text: "slideshow"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 21
                    color: Theme.primary
                }
            }
        }

        Text {
            id: editorCaption
            anchors.top: editorHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            text: "كل سطر يظهر كملاحظة مستقلة، والأسطر الفارغة يتم تجاهلها."
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 12
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignRight
        }

        Rectangle {
            id: editorBox
            anchors.top: editorCaption.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: editorFooter.top
            anchors.bottomMargin: 8
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            radius: 12
            color: Theme.alpha(Theme.fg, 0.06)
            border.width: 1
            border.color: slideTextEdit.activeFocus ? Theme.alpha(Theme.primary, 0.65) : Theme.alpha(Theme.fg, 0.09)

            Flickable {
                id: slideFlick
                anchors.fill: parent
                anchors.margins: 10
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: slideTextEdit.height
                onHeightChanged: window.ensureSlideCursorVisible()

                WheelHandler {
                    onWheel: (event) => {
                        const maxY = Math.max(0, slideTextEdit.height - slideFlick.height);
                        slideFlick.contentY = Math.max(0, Math.min(maxY,
                            slideFlick.contentY - event.angleDelta.y * 0.5));
                        event.accepted = true;
                    }
                }

                TextEdit {
                    id: slideTextEdit
                    width: slideFlick.width
                    height: Math.max(contentHeight, 1)
                    color: Theme.fg
                    selectionColor: Theme.alpha(Theme.primary, 0.38)
                    selectedTextColor: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 14
                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                    selectByMouse: true
                    onCursorRectangleChanged: window.ensureSlideCursorVisible()
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Escape) {
                            window.closeSlideshowEditor();
                            event.accepted = true;
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            && (event.modifiers & Qt.ControlModifier)) {
                            window.saveSlideshowEditor();
                            event.accepted = true;
                        }
                    }
                }
            }
        }

        Item {
            id: editorFooter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 52

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 4
                anchors.bottomMargin: 8
                spacing: 8

                PillBtn {
                    text: "حفظ"
                    icon: "check"
                    active: true
                    onClicked: window.saveSlideshowEditor()
                }
                PillBtn {
                    text: "إلغاء"
                    icon: "close"
                    onClicked: window.closeSlideshowEditor()
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: window.countLabel(slideshowEditorPanel.previewLines.length)
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 12
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }
    }

    // =====================================================
    //  لوحة خطوط اللغات الافتراضية
    // =====================================================
    Item {
        id: langFontsPanel
        z: 118
        property bool opened: false
        visible: opened || opacity > 0
        opacity: opened ? 1 : 0
        scale: opened ? 1 : 0.97
        width: Math.min(380, Math.max(260, window.width - 16))
        height: Math.min(560, Math.max(260, window.height - 24))
        x: Math.max(8, (window.width - width) / 2)
        y: Math.max(8, (window.height - height) / 2)
        focus: opened
        Keys.onEscapePressed: window.closeLanguageFonts()
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RectangularShadow {
            anchors.fill: langFontsBg
            z: -1
            radius: langFontsBg.radius
            blur: 32
            offset: Qt.vector2d(0, 12)
            color: Qt.rgba(0, 0, 0, 0.52)
            cached: true
        }

        Rectangle {
            id: langFontsBg
            anchors.fill: parent
            radius: 22
            color: Theme.alpha(Theme.surfaceContainer, 0.98)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: langFontsHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 50

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                IconBtn {
                    icon: "close"
                    size: 30
                    onClicked: window.closeLanguageFonts()
                }
                Text {
                    text: "خطوط اللغات الافتراضية"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
                Text {
                    text: "language"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 21
                    color: Theme.primary
                }
            }
        }

        Text {
            id: langFontsInfo
            anchors.top: langFontsHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            text: "تُستخدم عندما يكون خط الملاحظة تلقائياً. اترك اللغة تلقائية أو اختر خطاً مخصصاً لها."
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 11
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignRight
        }

        Flickable {
            id: langFontsFlick
            anchors.top: langFontsInfo.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            contentWidth: width
            contentHeight: langFontsCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: SlimScrollBar {}

            ColumnLayout {
                id: langFontsCol
                width: langFontsFlick.width
                spacing: 4

                Repeater {
                    model: window.languageOptions

                    delegate: Rectangle {
                        id: langRow
                        property var option: modelData
                        readonly property string mapped: {
                            const m = StickyNotes.defaultFonts ? StickyNotes.defaultFonts[langRow.option.key] : "";
                            return typeof m === "string" ? m : "";
                        }
                        readonly property string effective: window.fontForScript(langRow.option.key)

                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: 12
                        color: langMouse.containsMouse ? Theme.alpha(Theme.fg, 0.08) : Theme.alpha(Theme.fg, 0.03)
                        border.width: 1
                        border.color: langRow.mapped !== ""
                            ? Theme.alpha(Theme.primary, 0.35)
                            : Theme.alpha(Theme.fg, 0.07)
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                text: "chevron_left"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 18
                                color: Theme.fgDim
                                Layout.alignment: Qt.AlignVCenter
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    text: langRow.option.label
                                    color: Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                }
                                Text {
                                    text: langRow.mapped !== ""
                                        ? ("مخصص • " + langRow.effective)
                                        : ("تلقائي • " + langRow.effective)
                                    color: langRow.mapped !== "" ? Theme.primary : Theme.fgDim
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: langMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: window.openLanguageFontPicker(langRow.option.key)
                        }
                    }
                }
            }
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            text: "اضغط على لغة لاختيار خطها الافتراضي"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 11
            horizontalAlignment: Text.AlignCenter
        }
    }

    // =====================================================
    //  نافذة منتقي الخطوط
    // =====================================================
    Item {
        id: fontPickerPanel
        z: 120
        property bool opened: false
        property int highlight: 0
        property string previewFamily: ""
        property string originalFamily: ""
        property string targetLanguage: ""
        property bool hasNavigated: false
        property var filteredFonts: {
            const all = window.allFonts || [];
            const q = fontSearch.text.trim().toLowerCase();
            if (q === "") return all;
            return all.filter(f => String(f).toLowerCase().indexOf(q) !== -1);
        }

        function autoIsPreviewed() {
            if (targetLanguage !== "") return previewFamily === "";
            return window.isAutoFont(previewFamily);
        }

        function autoIsSelected() {
            if (targetLanguage !== "") {
                return ((StickyNotes.defaultFonts && StickyNotes.defaultFonts[targetLanguage]) || "") === "";
            }
            return rootRect.isAutoFont;
        }

        function isSelected(family) {
            if (targetLanguage !== "") {
                const mapped = (StickyNotes.defaultFonts && StickyNotes.defaultFonts[targetLanguage]) || "";
                return mapped !== "" && mapped === family;
            }
            if (window.isAutoFont(rootRect.customFontFamily)) return false;
            return rootRect.customFontFamily === family;
        }

        function previewSelection() {
            if (targetLanguage !== "") return previewFamily;
            return window.isAutoFont(previewFamily) ? window.autoFontSentinel : previewFamily;
        }

        function applyHighlight(i, preview) {
            const list = filteredFonts || [];
            if (i < 0) {
                highlight = -1;
                if (preview) window.applyFontPreview(targetLanguage !== "" ? "" : window.autoFontSentinel);
                return;
            }
            if (list.length === 0) return;
            i = Math.max(0, Math.min(list.length - 1, i));
            highlight = i;
            if (preview) window.applyFontPreview(list[i]);
        }

        function syncToCurrent() {
            const list = filteredFonts || [];
            const fam = targetLanguage !== ""
                ? ((StickyNotes.defaultFonts && StickyNotes.defaultFonts[targetLanguage]) || "")
                : (window.isAutoFont(rootRect.customFontFamily) ? window.autoFontSentinel : rootRect.customFontFamily);
            const isAuto = targetLanguage !== "" ? fam === "" : window.isAutoFont(fam);
            if (isAuto) {
                highlight = -1;
                window.applyFontPreview(fam);
                fontList.positionViewAtBeginning();
                return;
            }
            const idx = list.indexOf(fam);
            highlight = idx;
            window.applyFontPreview(fam);
            if (idx >= 0) fontList.positionViewAtIndex(idx, ListView.Center);
            else fontList.positionViewAtBeginning();
        }

        visible: opened || opacity > 0
        opacity: opened ? 1 : 0
        scale: opened ? 1 : 0.97
        width: Math.min(392, Math.max(260, window.width - 16))
        height: Math.min(540, Math.max(240, window.height - 24))
        x: Math.max(8, (window.width - width) / 2)
        y: Math.max(8, (window.height - height) / 2)
        focus: opened
        Keys.onEscapePressed: window.closeFontPicker()
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RectangularShadow {
            anchors.fill: pickerBg
            z: -1
            radius: pickerBg.radius
            blur: 32
            offset: Qt.vector2d(0, 12)
            color: Qt.rgba(0, 0, 0, 0.52)
            cached: true
        }

        Rectangle {
            id: pickerBg
            anchors.fill: parent
            radius: 22
            color: Theme.alpha(Theme.surfaceContainer, 0.98)
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.10)
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: fpHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 50

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                IconBtn {
                    icon: "close"
                    size: 30
                    onClicked: window.closeFontPicker()
                }
                Text {
                    text: fontPickerPanel.targetLanguage !== ""
                        ? ("خط " + window.languageLabel(fontPickerPanel.targetLanguage))
                        : "مكتبة الخطوط"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
                Text {
                    text: fontPickerPanel.targetLanguage !== "" ? "language" : "font_download"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 21
                    color: Theme.primary
                }
            }
        }

        Rectangle {
            id: searchBox
            anchors.top: fpHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 40
            radius: 12
            color: Theme.alpha(Theme.fg, 0.07)
            border.width: 1
            border.color: fontSearch.activeFocus ? Theme.alpha(Theme.primary, 0.65) : Theme.alpha(Theme.fg, 0.08)

            Item {
                anchors.fill: parent

                TextInput {
                    id: fontSearch
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 38
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.fg
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on(Theme.primary)
                    font.family: Theme.font
                    font.pixelSize: 14
                    clip: true
                    onTextChanged: {
                        if (!fontPickerPanel.opened) return;
                        const list = fontPickerPanel.filteredFonts || [];
                        if (fontSearch.text.trim() === "") {
                            fontPickerPanel.hasNavigated = false;
                            fontPickerPanel.syncToCurrent();
                        } else {
                            fontPickerPanel.hasNavigated = true;
                            fontPickerPanel.highlight = 0;
                            fontList.positionViewAtBeginning();
                            if (list.length > 0) window.applyFontPreview(list[0]);
                            else if (fontPickerPanel.targetLanguage !== "")
                                window.applyFontPreview(fontPickerPanel.originalFamily);
                            else
                                window.applyFontPreview(fontPickerPanel.originalFamily || rootRect.customFontFamily);
                        }
                    }
                    Keys.onDownPressed: (event) => {
                        const list = fontPickerPanel.filteredFonts || [];
                        if (list.length > 0) {
                            fontPickerPanel.hasNavigated = true;
                            const next = fontPickerPanel.highlight < 0 ? 0 : fontPickerPanel.highlight + 1;
                            fontPickerPanel.applyHighlight(next, true);
                            if (fontPickerPanel.highlight >= 0)
                                fontList.positionViewAtIndex(fontPickerPanel.highlight, ListView.Contain);
                        }
                        event.accepted = true;
                    }
                    Keys.onUpPressed: (event) => {
                        const list = fontPickerPanel.filteredFonts || [];
                        if (list.length > 0) {
                            fontPickerPanel.hasNavigated = true;
                            const next = fontPickerPanel.highlight <= 0 ? -1 : fontPickerPanel.highlight - 1;
                            fontPickerPanel.applyHighlight(next, true);
                            if (fontPickerPanel.highlight >= 0)
                                fontList.positionViewAtIndex(fontPickerPanel.highlight, ListView.Contain);
                        }
                        event.accepted = true;
                    }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Escape) {
                            window.closeFontPicker();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            const list = fontPickerPanel.filteredFonts || [];
                            if (fontPickerPanel.highlight === -1) {
                                window.commitFontFamily(fontPickerPanel.targetLanguage !== ""
                                    ? "" : window.autoFontSentinel);
                                window.closeFontPicker();
                            } else if (list.length > 0) {
                                const i = Math.max(0, Math.min(fontPickerPanel.highlight, list.length - 1));
                                window.commitFontFamily(list[i]);
                                window.closeFontPicker();
                            }
                            event.accepted = true;
                        }
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: fontSearch.text === ""
                    text: "ابحث عن خط..."
                    color: Theme.alpha(Theme.fg, 0.42)
                    font.family: Theme.font
                    font.pixelSize: 14
                }

                IconBtn {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "close"
                    size: 26
                    visible: fontSearch.text !== ""
                    onClicked: {
                        fontSearch.text = "";
                        fontSearch.forceActiveFocus();
                    }
                }
            }
        }

        Rectangle {
            id: autoFontRow
            anchors.top: searchBox.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 44
            radius: 10
            color: fontPickerPanel.autoIsPreviewed()
                ? Theme.alpha(Theme.primary, 0.22)
                : (autoFontMouse.containsMouse ? Theme.alpha(Theme.fg, 0.08) : Theme.alpha(Theme.fg, 0.03))
            border.width: fontPickerPanel.highlight === -1 ? 1 : 0
            border.color: Theme.alpha(Theme.primary, 0.55)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    visible: fontPickerPanel.autoIsSelected()
                    text: "check"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    color: Theme.primary
                    Layout.alignment: Qt.AlignVCenter
                }
                Text {
                    text: "auto_awesome"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 17
                    color: Theme.primary
                    Layout.alignment: Qt.AlignVCenter
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: "تلقائي حسب اللغة"
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                    }
                    Text {
                        text: fontPickerPanel.targetLanguage !== ""
                            ? ("اترك خط " + window.languageLabel(fontPickerPanel.targetLanguage) + " تلقائياً")
                            : "يتغير الخط تلقائياً حسب لغة النص"
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 10
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                }
                Text {
                    text: window.fontForScript(fontPickerPanel.targetLanguage !== ""
                        ? fontPickerPanel.targetLanguage : window.detectedScript)
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: 90
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: autoFontMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    fontPickerPanel.hasNavigated = true;
                    fontPickerPanel.highlight = -1;
                    window.applyFontPreview(fontPickerPanel.targetLanguage !== ""
                        ? "" : window.autoFontSentinel);
                }
                onClicked: {
                    fontPickerPanel.hasNavigated = true;
                    fontPickerPanel.highlight = -1;
                    const value = fontPickerPanel.targetLanguage !== "" ? "" : window.autoFontSentinel;
                    window.applyFontPreview(value);
                    window.commitFontFamily(value);
                    fontSearch.forceActiveFocus();
                }
                onDoubleClicked: {
                    fontPickerPanel.hasNavigated = true;
                    fontPickerPanel.highlight = -1;
                    const value = fontPickerPanel.targetLanguage !== "" ? "" : window.autoFontSentinel;
                    window.applyFontPreview(value);
                    window.commitFontFamily(value);
                    window.closeFontPicker();
                }
            }
        }

        ListView {
            id: fontList
            anchors.top: autoFontRow.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: pickerFooter.top
            anchors.bottomMargin: 4
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            clip: true
            model: fontPickerPanel.filteredFonts
            boundsBehavior: Flickable.StopAtBounds
            spacing: 2
            ScrollBar.vertical: SlimScrollBar {}

            delegate: Rectangle {
                id: fontDelegate
                width: ListView.view.width
                height: 46
                radius: 10
                color: fontPickerPanel.previewSelection() === modelData
                    ? Theme.alpha(Theme.primary, 0.22)
                    : (fontMouse.containsMouse ? Theme.alpha(Theme.fg, 0.08) : "transparent")
                border.width: fontPickerPanel.highlight === index ? 1 : 0
                border.color: Theme.alpha(Theme.primary, 0.55)
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        visible: fontPickerPanel.isSelected(modelData)
                        text: "check"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 16
                        color: Theme.primary
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: "أبجد Aa"
                        color: Theme.fgDim
                        font.family: (loadedFontLoader.status === FontLoader.Ready
                            && window.loadedFontSourceFamily === modelData)
                            ? loadedFontLoader.name : modelData
                        font.pixelSize: 16
                        Layout.alignment: Qt.AlignVCenter
                        Layout.maximumWidth: 120
                        elide: Text.ElideRight
                    }
                    Text {
                        text: modelData
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                MouseArea {
                    id: fontMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        fontPickerPanel.hasNavigated = true;
                        fontPickerPanel.highlight = index;
                        window.applyFontPreview(modelData);
                    }
                    onClicked: {
                        fontPickerPanel.hasNavigated = true;
                        fontPickerPanel.highlight = index;
                        window.commitFontFamily(modelData);
                        fontSearch.forceActiveFocus();
                    }
                    onDoubleClicked: {
                        fontPickerPanel.hasNavigated = true;
                        fontPickerPanel.highlight = index;
                        window.commitFontFamily(modelData);
                        window.closeFontPicker();
                    }
                }
            }
        }

        Text {
            visible: (fontPickerPanel.filteredFonts || []).length === 0
            anchors.centerIn: fontList
            text: "لا توجد نتائج مطابقة"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 13
        }

        Item {
            id: pickerFooter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 52

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 4
                anchors.bottomMargin: 8
                spacing: 8

                PillBtn {
                    text: "تم"
                    icon: "check"
                    active: true
                    onClicked: window.confirmFontPicker()
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "Enter للاختيار • Esc للإغلاق"
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }
    }

    // =====================================================
    //  Toast
    // =====================================================
    Rectangle {
        id: toast
        property string message: ""
        z: 300
        visible: window.toastOpacity > 0
        opacity: window.toastOpacity
        width: toastLabel.implicitWidth + 36
        height: 40
        radius: 20
        color: Theme.alpha(Theme.surfaceHigh, 0.97)
        border.width: 1
        border.color: Theme.alpha(Theme.fg, 0.12)
        x: Math.max(8, (window.width - width) / 2)
        y: Math.max(8, window.height - height - 28)
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        Text {
            id: toastLabel
            anchors.centerIn: parent
            text: toast.message
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }

    // =====================================================
    //  المؤقتات العامة
    // =====================================================
    Timer {
        id: toastTimer
        interval: 2000
        repeat: false
        onTriggered: window.toastOpacity = 0
    }

    Timer {
        id: toolbarHideTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!rootHover.hovered && !toolbarHover.hovered && !rootRect.isEditing)
                window.toolbarActive = false;
        }
    }

    Timer {
        id: clampTimer
        interval: 30
        repeat: false
        onTriggered: rootRect.clampToWindow()
    }

    Process {
        id: fontsProc
        command: ["fc-list", "--format", "%{file}\\t%{family}\\n"]
        stdout: StdioCollector {
            onStreamFinished: window.applyFontList(text)
        }
    }

    FontLoader {
        id: loadedFontLoader
        source: ""
        onStatusChanged: {
            if (status === FontLoader.Error)
                console.log("sticky-note: failed to load font file:", source);
        }
    }

    Component.onCompleted: {
        rootRect.rebuildTextList();
        window.ensureFonts();
        window.syncFromStore();
        Qt.callLater(function() { window.ensureFontLoaded(window.activeFontFamily); });
    }

    // =====================================================
    //  الاتصال بالمخزن المشترك و IPC (في StickyNotes)
    //  IPC: qs -c end4-pC ipc call sticky <show|hide|toggle|edit|settings|reset|copy|center>
    // =====================================================
    Connections {
        target: StickyNotes
        function onReloaded(external) {
            if (external) saveTimer.stop();
            window.syncFromStore();
        }
        function onActiveNoteIdChanged() {
            if (window.noteId === StickyNotes.activeNoteId) return;
            if (rootRect.isEditing) rootRect.commitEdit();
            if (window.anyOverlayOpen) window.closeAllOverlays();
        }
        function onRequestShow() {
            window.setHidden(false, window.noteId !== StickyNotes.noteIds[0]);
        }
        function onRequestHide() {
            window.setHidden(true, window.noteId !== StickyNotes.noteIds[0]);
        }
        function onRequestToggle() {
            const silent = window.noteId !== StickyNotes.noteIds[0];
            if (window.widgetHidden) window.setHidden(false, silent);
            else window.setHidden(true, silent);
        }
        function onRequestAction(action) {
            if (window.noteId !== StickyNotes.activeTargetId()) return;
            if (action === "edit") {
                window.ensureVisible();
                window.closeAllOverlays();
                rootRect.beginEdit(false);
            } else if (action === "settings") {
                window.ensureVisible();
                window.openSettings();
            } else if (action === "reset") {
                window.ensureVisible();
                rootRect.resetDefaults();
                window.showToast("تمت استعادة الإعدادات الافتراضية", 1800);
            } else if (action === "copy") {
                window.copyCurrentText();
            } else if (action === "center") {
                window.ensureVisible();
                window.centerOnScreen();
            }
        }
    }

    // =====================================================
    //  مكوّنات واجهة قابلة لإعادة الاستخدام
    // =====================================================
    component PillBtn: Rectangle {
        id: pb
        property string text: ""
        property string icon: ""
        property bool active: false
        property bool danger: false
        property bool compact: false
        signal clicked()

        implicitHeight: 32
        implicitWidth: btnRow.implicitWidth + (compact ? 20 : 26)
        radius: 11
        color: {
            if (!pb.enabled) return "transparent";
            if (pb.active) return Theme.primary;
            if (ma.containsMouse) return Theme.alpha(Theme.fg, 0.12);
            return Theme.alpha(Theme.fg, 0.055);
        }
        border.width: pb.active ? 0 : 1
        border.color: Theme.alpha(Theme.fg, pb.active ? 0 : 0.09)
        opacity: pb.enabled ? 1 : 0.45
        scale: ma.pressed ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatialFast } }

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                visible: pb.icon !== ""
                text: pb.icon
                font.family: "Material Symbols Rounded"
                font.pixelSize: 17
                color: pb.active ? Theme.on(Theme.primary) : (pb.danger ? Theme.error : Theme.fg)
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                visible: pb.text !== ""
                text: pb.text
                color: pb.active ? Theme.on(Theme.primary) : (pb.danger ? Theme.error : Theme.fg)
                font.family: Theme.font
                font.pixelSize: 13
                font.weight: Font.Medium
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            enabled: pb.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pb.clicked()
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string icon: "close"
        property bool active: false
        property bool danger: false
        property real size: 30
        property real iconSize: Math.round(size * 0.58)
        signal clicked()

        implicitWidth: size
        implicitHeight: size
        radius: size / 2
        color: ib.active ? Theme.primary : (ima.containsMouse ? Theme.alpha(Theme.fg, 0.12) : "transparent")
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        Text {
            anchors.centerIn: parent
            text: ib.icon
            font.family: "Material Symbols Rounded"
            font.pixelSize: ib.iconSize
            color: ib.active ? Theme.on(Theme.primary) : (ib.danger ? Theme.error : Theme.fg)
        }

        MouseArea {
            id: ima
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
    }

    component ToggleSwitch: Rectangle {
        id: sw
        property bool checked: false
        signal toggled(bool value)

        implicitWidth: 46
        implicitHeight: 26
        radius: height / 2
        color: sw.checked ? Theme.primary : Theme.surfaceHighest
        border.width: sw.checked ? 0 : 1.5
        border.color: Theme.outline
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            id: thumb
            width: sw.checked ? 20 : 16
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? sw.width - width - 3 : 5
            color: sw.checked ? Theme.on(Theme.primary) : Theme.outline
            Behavior on x { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spatial } }
            Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled(!sw.checked)
        }
    }

    component MenuRow: Rectangle {
        id: mr
        property string icon: ""
        property string text: ""
        property bool active: false
        property bool danger: false
        signal clicked()

        width: parent ? parent.width : 240
        implicitHeight: 36
        height: 36
        radius: 10
        opacity: mr.enabled ? 1 : 0.38
        color: (mr.enabled && mra.containsMouse) ? Theme.alpha(Theme.fg, 0.10) : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10
            Text {
                text: mr.icon
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                color: mr.active ? Theme.primary : (mr.danger ? Theme.error : Theme.fgDim)
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: mr.text
                color: mr.active ? Theme.primary : (mr.danger ? Theme.error : Theme.fg)
                font.family: Theme.font
                font.pixelSize: 13
                font.weight: mr.active ? Font.Medium : Font.Normal
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: mra
            anchors.fill: parent
            enabled: mr.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mr.clicked()
        }
    }

    component SectionLabel: Text {
        color: Theme.primary
        font.family: Theme.font
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignRight
        Layout.fillWidth: true
    }

    component ColorRow: RowLayout {
        id: cr
        property string label: ""
        property color swatch: "#000000"
        property string valueText: ""
        property bool dimmed: false
        signal pick()

        spacing: 8
        opacity: cr.dimmed ? 0.45 : 1

        PillBtn {
            text: "اختيار"
            icon: "palette"
            compact: true
            enabled: !cr.dimmed
            onClicked: cr.pick()
        }
        Rectangle {
            implicitWidth: 20
            implicitHeight: 20
            radius: 6
            color: cr.swatch
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.25)
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            text: cr.valueText
            color: Theme.fgDim
            font.family: Theme.mono
            font.pixelSize: 11
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            text: cr.label
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 13
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            Layout.alignment: Qt.AlignVCenter
        }
    }

    component SlimSlider: Slider {
        id: sl
        property real step: 0
        property real controlledValue: 0
        signal valueEdited(real v)

        from: 0
        to: 100
        implicitHeight: 28
        focusPolicy: Qt.NoFocus
        padding: 0

        Binding {
            target: sl
            property: "value"
            value: sl.controlledValue
            when: !sl.pressed
            restoreMode: Binding.RestoreBindingOrValue
        }

        background: Rectangle {
            x: 0
            y: (sl.height - height) / 2
            width: sl.width
            height: 6
            radius: 3
            color: Theme.alpha(Theme.fg, 0.14)
            Rectangle {
                width: sl.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: Theme.primary
            }
        }
        handle: Rectangle {
            x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
            y: sl.topPadding + (sl.availableHeight - height) / 2
            implicitWidth: 20
            implicitHeight: 20
            radius: 10
            color: Theme.primary
            border.width: 2
            border.color: Theme.surface
            scale: sl.pressed ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }

        onMoved: {
            let v = value;
            if (step > 0) v = Math.round(v / step) * step;
            if (step >= 1) v = Math.round(v);
            else v = Math.round(v * 1000) / 1000;
            sl.valueEdited(v);
        }
    }

    component SlimScrollBar: ScrollBar {
        id: sb
        policy: ScrollBar.AsNeeded
        width: 8
        contentItem: Rectangle {
            implicitWidth: 4
            implicitHeight: 24
            radius: 2
            color: Theme.alpha(Theme.fg, sb.pressed ? 0.45 : 0.22)
        }
        background: Item {}
    }
}
