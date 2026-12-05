import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool detach: false
    property bool pin: false
    property Component contentComponent: SidebarLeftContent {}
    property Item sidebarContent
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical
    readonly property real barCenterOnlyOffset: (Config.options.bar.centerOnlyReserveFrame && root.centerOnly)
        ? Config.options.bar.frameThickness
        : Appearance.sizes.barHeight

    function toggleDetach() {
        root.detach = !root.detach;
    }

    Process { // Dodge cursor away, pin, move cursor back
        id: pinWithFunnyHyprlandWorkaroundProc
        property var hook: null
        property int cursorX;
        property int cursorY;
        function doIt() {
            command = ["hyprctl", "cursorpos"]
            hook = (output) => {
                cursorX = parseInt(output.split(",")[0]);
                cursorY = parseInt(output.split(",")[1]);
                doIt2();
            }
            running = true;
        }
        function doIt2(output) {
            command = ["bash", "-c", "hyprctl dispatch 'hl.dsp.cursor.move({x=9999,y=9999})'"];
            hook = () => {
                doIt3();
            }
            running = true;
        }
        function doIt3(output) {
            root.pin = !root.pin;
            command = ["bash", "-c", `sleep 0.01; hyprctl dispatch 'hl.dsp.cursor.move({x=${cursorX},y=${cursorY}})'`];
            hook = null
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                pinWithFunnyHyprlandWorkaroundProc.hook(text);
            }
        }
    }

    function togglePin() {
        if (!root.pin) pinWithFunnyHyprlandWorkaroundProc.doIt()
        else root.pin = !root.pin;
    }

    property bool loaded: false

    function ensureContent() {
        if (!root.sidebarContent) {
            root.sidebarContent = contentComponent.createObject(null, {
                "scopeRoot": root,
            });
        }
        return root.sidebarContent;
    }

    function load() {
        unloadTimer.stop();
        root.loaded = true;
        if (root.detach) detachedSidebarLoader.active = true;
        else sidebarLoader.active = true;
    }

    function unload() {
        root.loaded = false;
        if (sidebarLoader.item) GlobalFocusGrab.removeDismissable(sidebarLoader.item);
        if (root.sidebarContent) {
            root.sidebarContent.parent = null;
            root.sidebarContent.destroy();
            root.sidebarContent = null;
        }
        sidebarLoader.active = false;
        detachedSidebarLoader.active = false;
    }

    Timer {
        id: unloadTimer
        interval: 3000
        onTriggered: root.unload()
    }

    Connections {
        target: GlobalStates
        function onSidebarLeftOpenChanged() {
            if (GlobalStates.sidebarLeftOpen) root.load();
            else unloadTimer.restart();
        }
    }

    Component.onCompleted: {
        if (GlobalStates.sidebarLeftOpen) root.load();
    }

    onDetachChanged: {
        if (!root.loaded) return;
        if (root.detach) {
            GlobalFocusGrab.removeDismissable(sidebarLoader.item) // Remove sidebar from the focus grab system
            sidebarContent.parent = null; // Detach content from sidebar
            sidebarLoader.active = false; // Unload sidebar
            detachedSidebarLoader.active = true; // Load detached window
            detachedSidebarLoader.item.contentParent.children = [sidebarContent];
        } else {
            sidebarContent.parent = null; // Detach content from window
            detachedSidebarLoader.active = false; // Unload detached window
            sidebarLoader.active = true; // Load sidebar
            sidebarLoader.item.contentParent.children = [sidebarContent];
        }
    }

    Loader {
        id: sidebarLoader
        active: false
        onLoaded: item.contentParent.children = [root.ensureContent()]
        sourceComponent: PanelWindow { // Window
            id: panelWindow

            readonly property bool animatedEntrance: WM.compositor !== "hyprland"

            property bool reallyVisible: false
            visible: reallyVisible

            Component.onCompleted: reallyVisible = GlobalStates.sidebarLeftOpen

            Connections {
                target: GlobalStates
                function onSidebarLeftOpenChanged() {
                    if (GlobalStates.sidebarLeftOpen) {
                        closeAnimTimer.stop();
                        panelWindow.reallyVisible = true;
                    } else if (panelWindow.animatedEntrance) {
                        closeAnimTimer.restart();
                    } else {
                        panelWindow.reallyVisible = false;
                    }
                }
            }

            Timer {
                id: closeAnimTimer
                interval: Appearance.animation.elementMoveExit.duration
                onTriggered: panelWindow.reallyVisible = false
            }

            property bool extend: false
            property real sidebarWidth: panelWindow.extend ? Appearance.sizes.sidebarWidthExtended : Appearance.sizes.sidebarWidth
            property var contentParent: sidebarLeftBackground

            function hide() {
                GlobalStates.sidebarLeftOpen = false
            }

            exclusionMode: ExclusionMode.Normal
            exclusiveZone: root.pin ? sidebarWidth : 0
            implicitWidth: Appearance.sizes.sidebarWidthExtended + Appearance.sizes.elevationMargin
            WlrLayershell.namespace: "quickshell:sidebarLeft"
            // Hyprland 0.49: OnDemand is Exclusive, Exclusive just breaks click-outside-to-close
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            anchors {
                top: true
                left: true
                bottom: true
            }

            margins {
                top: {
                    if (Config.options.bar.bottom) return 0;
                    if (Config?.options.bar.autoHide.enable) return 0;
                    if (!centerOnly) return 0;
                    switch (Config.options.bar.cornerStyle) {
                    case 0:
                    case 4:
                    case 6: return -root.barCenterOnlyOffset;
                    case 1: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 2: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 3: return -root.barCenterOnlyOffset - Appearance.sizes.hyprlandGapsOut;
                    default: return 0;
                    }
                }
                bottom: {
                    if (!Config.options.bar.bottom) return 0;
                    if (Config?.options.bar.autoHide.enable) return 0;
                    if (!centerOnly) return 0;
                    switch (Config.options.bar.cornerStyle) {
                    case 0:
                    case 4:
                    case 6: return -root.barCenterOnlyOffset;
                    case 1: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 2: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 3: return -root.barCenterOnlyOffset - Appearance.sizes.hyprlandGapsOut;
                    default: return 0;
                    }
                }
            }

            mask: Region {
                item: panelWindow.animatedEntrance ? fullMaskArea : sidebarLeftBackground
            }

            onVisibleChanged: {
                if (visible) {
                    GlobalFocusGrab.addDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                }
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    panelWindow.hide();
                }
            }

            // Content
            Item {
                id: fullMaskArea
                anchors.fill: parent
            }

            MouseArea {
                id: outsideClickArea
                anchors.fill: parent
                enabled: panelWindow.animatedEntrance
                visible: panelWindow.animatedEntrance
                onClicked: panelWindow.hide()
            }

            StyledRectangularShadow {
                target: sidebarLeftBackground
                radius: sidebarLeftBackground.radius
            }
            WindowGlass {
                anchors.fill: sidebarLeftBackground
                cardRadius: sidebarLeftBackground.radius
                tint: Appearance.colors.colUiBackground
            }

            Rectangle {
                id: sidebarLeftBackground
                anchors.top: parent.top
                anchors.topMargin: Appearance.sizes.hyprlandGapsOut
                width: panelWindow.sidebarWidth - Appearance.sizes.hyprlandGapsOut - Appearance.sizes.elevationMargin
                height: parent.height - Appearance.sizes.hyprlandGapsOut * 2
                color: Config.options.background.widgets.glass.enable ? "transparent" : Appearance.colors.colUiBackground
                border.width: 1
                border.color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8) 
                radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

                readonly property bool animatedEntrance: panelWindow.animatedEntrance
                readonly property bool sidebarOpen: GlobalStates.sidebarLeftOpen
                x: Appearance.sizes.hyprlandGapsOut - (animatedEntrance && !sidebarOpen ? width : 0)

                Behavior on x {
                    enabled: sidebarLeftBackground.animatedEntrance
                    NumberAnimation {
                        duration: sidebarLeftBackground.sidebarOpen
                            ? Appearance.animation.elementMoveEnter.duration
                            : Appearance.animation.elementMoveExit.duration
                        easing.type: sidebarLeftBackground.sidebarOpen
                            ? Appearance.animation.elementMoveEnter.type
                            : Appearance.animation.elementMoveExit.type
                        easing.bezierCurve: sidebarLeftBackground.sidebarOpen
                            ? Appearance.animation.elementMoveEnter.bezierCurve
                            : Appearance.animation.elementMoveExit.bezierCurve
                    }
                }

                Behavior on width {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        panelWindow.hide();
                    }
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_O) {
                            panelWindow.extend = !panelWindow.extend;
                        } else if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        } else if (event.key === Qt.Key_P) {
                            root.togglePin();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    Loader {
        id: detachedSidebarLoader
        active: false
        onLoaded: item.contentParent.children = [root.ensureContent()]

        sourceComponent: FloatingWindow {
            id: detachedSidebarRoot
            title: "illogical-impulse Sidebar"
            property var contentParent: detachedSidebarBackground
            color: "transparent"

            visible: GlobalStates.sidebarLeftOpen
            onVisibleChanged: {
                if (!visible) GlobalStates.sidebarLeftOpen = false;
            }
            
            WindowGlass {
                anchors.fill: detachedSidebarBackground
                cardRadius: detachedSidebarBackground.radius
                tint: Appearance.colors.colUiBackground
            }

            Rectangle {
                id: detachedSidebarBackground
                anchors.fill: parent
                color: Config.options.background.widgets.glass.enable ? "transparent" : Appearance.colors.colUiBackground

                Keys.onPressed: (event) => {
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    // `qs -c end4-pC ipc call ai ask "question"`: ask the sidebar AI from a script or key bind (answer in the chat)
    IpcHandler {
        target: "ai"
        function ask(question: string): void { Ai.sendUserMessage(question); }
        function clear(): void { Ai.clearMessages(); } // also: ask, status
        function status(): string { return `model ${Ai.currentModelId}, effort ${Persistent.states.ai.agyEffort}, models: ${Ai.modelList.join(" ")}`; }
    }

    IpcHandler {
        target: "sidebarLeft"

        function toggle(): void {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        }

        function close(): void {
            GlobalStates.sidebarLeftOpen = false
        }

        function open(): void {
            GlobalStates.sidebarLeftOpen = true
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggle"
        description: "Toggles left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftOpen"
        description: "Opens left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftClose"
        description: "Closes left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = false;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggleDetach"
        description: "Detach left sidebar into a window/Attach it back"

        onPressed: {
            root.detach = !root.detach;
        }
    }

}