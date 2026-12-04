import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

// kpopping.com photos and YouTube videos in the wallpaper picker (services/Kpopping.qml does the work).
// Click / Enter: preview (kpopping) or play (YouTube). Shift: save and apply / My playlist. Ctrl: Up next.
Item {
    id: root

    property int columns: 4
    readonly property bool yt: Kpopping.source === "youtube"
    readonly property real cellAspect: yt ? 16 / 9 : 4 / 3
    readonly property var current: grid.currentSelection >= 0 && grid.currentSelection < cards.count
        ? Kpopping.bySrc[cards.get(grid.currentSelection).src] ?? null : null

    function moveSelection(delta) { grid.moveSelection(delta) }
    function activateCurrent(modifiers) {
        if (root.current)
            Kpopping.activate(root.current.src, !!(modifiers & Qt.ShiftModifier), !!(modifiers & Qt.ControlModifier));
    }
    function queueCurrent() {   // Ctrl+P
        if (root.current && root.yt)
            Kpopping.ytQueueToggle(root.current.src);
    }
    function reorderCurrent(delta) {   // Ctrl+↑ / Ctrl+↓ in Up next
        if (!root.current || !root.yt || !Kpopping.ytQueueView)
            return;
        const moved = Kpopping.ytQueueMove(root.current.src, delta);
        grid.currentSelection = Math.max(0, Math.min(cards.count - 1, grid.currentSelection + moved));
    }

    // The grid keeps its own list, so a page added by scrolling doesn't reset the scroll.
    ListModel { id: cards }
    function syncCards() {
        const photos = Kpopping.photos;
        let prefix = Kpopping.appending && cards.count <= photos.length;
        for (let i = 0; prefix && i < cards.count; i++)
            prefix = cards.get(i).src === photos[i].src;
        if (prefix) {
            for (let i = cards.count; i < photos.length; i++)
                cards.append({ src: photos[i].src });
            return;
        }
        const y = grid.contentY;
        cards.clear();
        for (const p of photos)
            cards.append({ src: p.src });
        if (Kpopping.appending)   // same view, reordered: keep the place
            grid.contentY = Math.min(y, Math.max(0, grid.contentHeight - grid.height));
        else
            grid.currentSelection = -1;
    }
    Connections {
        target: Kpopping
        function onPhotosChanged() { root.syncCards() }
    }
    Component.onCompleted: syncCards()

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // Chips: recent searches / matches, order, date, category, shape, size (kpopping);
        // Resume, Search / My playlist / Up next, Loop / Shuffle / Autoplay (YouTube)
        Flickable {
            id: chipFlick
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            implicitHeight: chipRow.implicitHeight
            contentWidth: chipRow.implicitWidth
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            WheelHandler {   // a mouse wheel scrolls the row sideways
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    chipFlick.contentX = Math.max(0, Math.min(chipFlick.contentWidth - chipFlick.width, chipFlick.contentX - d));
                }
            }

            Row {
                id: chipRow
                spacing: 4
                Repeater {
                    model: Kpopping.filterChips
                    delegate: Item {
                        id: chip
                        required property var modelData
                        readonly property string kind: Kpopping.chipKind(modelData.type)
                        implicitWidth: kind === "sep" ? 9 : chipButton.implicitWidth
                        implicitHeight: 30

                        Rectangle {
                            visible: chip.kind === "sep"
                            anchors.centerIn: parent
                            width: 1
                            height: 18
                            color: Appearance.colors.colOutlineVariant
                        }

                        RippleButton {
                            id: chipButton
                            visible: chip.kind !== "sep"
                            implicitHeight: 30
                            implicitWidth: chip.kind === "icon" ? 30 : chipText.implicitWidth + 24
                            buttonRadius: height / 2
                            toggled: Kpopping.chipActive(chip.modelData.type)
                            colBackground: Appearance.colors.colLayer1
                            colBackgroundToggled: Appearance.colors.colSecondaryContainer
                            colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                            colRippleToggled: Appearance.colors.colSecondaryContainerActive
                            onClicked: Kpopping.toggleChip(chip.modelData.type)
                            contentItem: Item {
                                StyledText {
                                    id: chipText
                                    visible: chip.kind !== "icon"
                                    anchors.centerIn: parent
                                    text: chip.modelData.label
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: chipButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                }
                                MaterialSymbol {
                                    visible: chip.kind === "icon"
                                    anchors.centerIn: parent
                                    text: Kpopping.ytChipIcons[chip.modelData.type] ?? ""
                                    iconSize: Appearance.font.pixelSize.normal
                                    color: chipButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                }
                            }
                            StyledToolTip {
                                extraVisibleCondition: chip.kind === "icon"
                                text: chip.modelData.label
                            }
                        }
                    }
                }
            }
        }

        // What the highlighted card is: size, likes, title / channel, length
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            text: root.current ? Kpopping.label(root.current) : (Kpopping.searching && cards.count > 0 ? Kpopping.statusText : " ")
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                visible: cards.count === 0
                width: parent.width * 0.8
                spacing: 12
                MaterialLoadingIndicator {
                    visible: Kpopping.searching
                    Layout.alignment: Qt.AlignHCenter
                    colBg: Appearance.colors.colPrimary
                }
                MaterialSymbol {
                    visible: !Kpopping.searching
                    Layout.alignment: Qt.AlignHCenter
                    text: Kpopping.error ? "error" : root.yt ? "smart_display" : "travel_explore"
                    iconSize: 48
                    color: Kpopping.error ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Kpopping.statusText
                    color: Appearance.colors.colOnLayer0
                    font.pixelSize: Appearance.font.pixelSize.small
                }
            }

            StyledGridView {
                id: grid
                anchors.fill: parent
                visible: cards.count > 0
                focus: true
                clip: true
                model: cards
                property int currentSelection: -1
                cellWidth: width / root.columns
                cellHeight: cellWidth / root.cellAspect
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: StyledScrollBar {}

                // the next 30 posts as you near the bottom
                onContentYChanged: if (contentY + height > contentHeight - cellHeight * 2) Kpopping.loadMore()

                function moveSelection(delta) {
                    if (count === 0)
                        return;
                    currentSelection = Math.max(0, Math.min(count - 1, currentSelection < 0 ? 0 : currentSelection + delta));
                    positionViewAtIndex(currentSelection, GridView.Contain);
                    if (currentSelection >= count - root.columns)
                        Kpopping.loadMore();
                }

                delegate: Item {
                    id: card
                    required property string src
                    required property int index
                    readonly property var p: Kpopping.bySrc[src] ?? null
                    readonly property bool selected: grid.currentSelection === index
                    readonly property bool saved: !root.yt && Kpopping.isSaved(src)
                    width: grid.cellWidth
                    height: grid.cellHeight

                    HoverHandler {
                        id: hover
                        onHoveredChanged: if (hovered) grid.currentSelection = card.index
                    }

                    Image {
                        id: thumb
                        anchors.fill: parent
                        anchors.margins: Appearance.sizes.wallpaperSelectorItemMargins
                        source: Kpopping.thumbs[card.src] ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        sourceSize.width: grid.cellWidth
                        opacity: Kpopping.isDimmed(card.src) ? 0.55 : 1
                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: thumb.width
                                height: thumb.height
                                radius: Appearance.rounding.normal
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Appearance.colors.colLayer2
                            visible: thumb.status !== Image.Ready
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: thumb.status === Image.Error ? "broken_image" : "image"
                                iconSize: 32
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }

                    Rectangle {   // selection ring
                        anchors.fill: thumb
                        radius: Appearance.rounding.normal
                        color: "transparent"
                        border.width: card.selected ? 2 : 0
                        border.color: Appearance.colors.colPrimary
                    }

                    Rectangle {   // downloading the full-size photo
                        anchors.fill: thumb
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colScrim
                        visible: Kpopping.downloading === card.src
                        MaterialLoadingIndicator {
                            anchors.centerIn: parent
                            colBg: Appearance.colors.colOnPrimary
                        }
                    }

                    Row {   // badges
                        anchors {
                            left: thumb.left
                            bottom: thumb.bottom
                            margins: 6
                        }
                        spacing: 4
                        Repeater {
                            model: {
                                const p = card.p;
                                if (!p)
                                    return [];
                                if (root.yt)
                                    return [p.duration ? Kpopping._clock(p.duration) : "", Kpopping.ytInPlaylist(p.id) ? "My playlist" : "",
                                            !p.coming && Kpopping.ytQueued(p.id) ? "Up next" : "", p.coming ? "Autoplay" : ""].filter(t => t);
                                return [card.saved ? "Saved" : "", p.fit === "fill" ? "Fills" : p.fit ? "Whole" : "", p.width + "×" + p.height].filter(t => t);
                            }
                            delegate: Rectangle {
                                required property string modelData
                                color: modelData === "Saved" ? Appearance.colors.colPrimary : Appearance.colors.colScrim
                                radius: Appearance.rounding.small
                                implicitWidth: badgeText.implicitWidth + 8
                                implicitHeight: badgeText.implicitHeight + 4
                                StyledText {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    font.pixelSize: Appearance.font.pixelSize.smaller * 0.85
                                    color: parent.modelData === "Saved" ? Appearance.colors.colOnPrimary : "white"
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            grid.currentSelection = card.index;
                            Kpopping.activate(card.src, !!(event.modifiers & Qt.ShiftModifier), !!(event.modifiers & Qt.ControlModifier));
                        }
                    }

                    Row {   // actions on the highlighted card
                        anchors {
                            top: thumb.top
                            right: thumb.right
                            margins: 6
                        }
                        spacing: 4
                        visible: card.selected && hover.hovered
                        Repeater {
                            model: {
                                const p = card.p;
                                if (!p)
                                    return [];
                                if (root.yt)
                                    return (Kpopping.ytQueueView ? [{ icon: "arrow_upward", tip: "Earlier (Ctrl+↑)", act: "up" }, { icon: "arrow_downward", tip: "Later (Ctrl+↓)", act: "down" }, { icon: "close", tip: "Remove from Up next", act: "remove" }]
                                        : [{ icon: "queue_play_next", tip: Kpopping.ytQueued(p.id) ? "Remove from Up next" : "Play next (Ctrl+click)", act: "queue" }])
                                        .concat([{ icon: Kpopping.ytInPlaylist(p.id) ? "playlist_remove" : "playlist_add", tip: Kpopping.ytInPlaylist(p.id) ? "Remove from My playlist" : "Add to My playlist (Shift+click)", act: "playlist" }]);
                                return (card.saved ? [{ icon: "image", tip: "Open your saved copy", act: "open" }, { icon: "folder_open", tip: "Show in file manager", act: "folder" }] : [])
                                    .concat(Kpopping.canOpenPost(card.src) ? [{ icon: "view_module", tip: "Show only this post", act: "post" }] : [],
                                            Kpopping.postUrl(card.src) ? [{ icon: "public", tip: "Open the post on kpopping.com", act: "web" }] : [],
                                            [{ icon: "download", tip: card.saved ? "Set as wallpaper (Shift+click)" : "Save and set as wallpaper (Shift+click)", act: "save" }]);
                            }
                            delegate: RippleButton {
                                id: actionButton
                                required property var modelData
                                implicitWidth: 28
                                implicitHeight: 28
                                buttonRadius: 14
                                colBackground: Appearance.colors.colScrim
                                onClicked: {
                                    const s = card.src;
                                    switch (modelData.act) {
                                    case "up": root.reorderCurrent(-1); break;
                                    case "down": root.reorderCurrent(1); break;
                                    case "remove": Kpopping.ytQueueRemove(s); break;
                                    case "queue": Kpopping.ytQueueToggle(s); break;
                                    case "playlist": Kpopping.ytTogglePlaylist(s); break;
                                    case "open": Kpopping.openSaved(s); break;
                                    case "folder": Kpopping.showSavedInFolder(s); break;
                                    case "post": Kpopping.openPost(s); break;
                                    case "web": Kpopping.openPostInBrowser(s); break;
                                    case "save": Kpopping.apply(s); break;
                                    }
                                }
                                contentItem: MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: actionButton.modelData.icon
                                    iconSize: 16
                                    color: "white"
                                }
                                StyledToolTip {
                                    text: actionButton.modelData.tip
                                }
                            }
                        }
                    }
                }

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: grid.width
                        height: grid.height
                        radius: Appearance.rounding.normal
                    }
                }
            }
        }
    }
}
