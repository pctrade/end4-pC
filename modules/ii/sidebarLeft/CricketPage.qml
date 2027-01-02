import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root
    property string stateFilter: ""
    property string categoryFilter: ""
    property string formatFilter: ""
    property string seriesFilter: ""
    property string dayFilter: ""
    property bool moreFilters: false
    property var detailMatch: null
    readonly property string todayKey: Qt.formatDateTime(DateTime.clock.date, "yyyy-MM-dd")
    readonly property var filteredMatches: Cricket.matches.filter(match =>
        (!root.stateFilter || match.state === root.stateFilter)
        && (!root.categoryFilter || match.category === root.categoryFilter)
        && (!root.formatFilter || match.format === root.formatFilter)
        && (!root.dayFilter || root.matchOnDay(match, root.dayFilter)))
    readonly property var visibleMatches: root.filteredMatches
        .filter(match => !root.seriesFilter || match.series.id === root.seriesFilter)
        .sort((a, b) => {
            const rank = { "in": 0, "pre": 1, "unknown": 2, "post": 3 };
            return rank[a.state] - rank[b.state] || (a.state === "post" ? -1 : 1) * (new Date(a.date) - new Date(b.date));
        })
    readonly property var groupedMatches: {
        const groups = new Map();
        root.visibleMatches.forEach(match => {
            if (!groups.has(match.series.id)) groups.set(match.series.id, []);
            groups.get(match.series.id).push(match);
        });
        return Array.from(groups.values()).reduce((matches, group) => matches.concat(group), []);
    }
    readonly property var featuredMatch: root.visibleMatches.find(match => match.state === "pre" && match.insights?.prediction) ?? null
    readonly property var dayOptions: {
        const keys = Array.from(new Set(Cricket.matches.map(match => Qt.formatDateTime(new Date(match.date), "yyyy-MM-dd"))));
        if (Cricket.matches.some(match => match.state === "in") && !keys.includes(root.todayKey)) keys.push(root.todayKey);
        keys.sort((a, b) => (a < root.todayKey) !== (b < root.todayKey) ? (a < root.todayKey ? 1 : -1) : (a < root.todayKey ? b.localeCompare(a) : a.localeCompare(b)));
        const tomorrow = new Date(DateTime.clock.date);
        tomorrow.setDate(tomorrow.getDate() + 1);
        return [{ id: "", label: Translation.tr("All days") }, ...keys.map(key => ({
            id: key,
            label: key === root.todayKey ? Translation.tr("Today") : key === Qt.formatDateTime(tomorrow, "yyyy-MM-dd") ? Translation.tr("Tomorrow") : Qt.formatDateTime(new Date(key + "T12:00:00"), "ddd d MMM"),
            badge: String(Cricket.matches.filter(match => root.matchOnDay(match, key)).length)
        }))];
    }
    readonly property int minutesAgo: Math.max(0, Math.floor((DateTime.clock.date.getTime() - Cricket.generatedAt) / 60000))
    readonly property string updatedText: Cricket.loading ? Translation.tr("Updating…")
        : Cricket.generatedAt <= 0 ? Translation.tr("Worldwide cricket")
        : root.minutesAgo < 1 ? Translation.tr("Updated just now") : Translation.tr("Updated %1 min ago").arg(root.minutesAgo)
    readonly property var seriesOptions: {
        const series = {};
        root.filteredMatches.forEach(match => { series[match.series.id] = match.series.name; });
        return [{ id: "", label: Translation.tr("All series") }, ...Object.keys(series).map(id => ({ id: id, label: series[id] }))];
    }

    function optionsFor(key, label) {
        return [{ id: "", label: label }, ...Array.from(new Set(Cricket.matches.map(match => match[key]).filter(Boolean)))
            .sort().map(value => ({ id: value, label: Translation.tr(value) }))];
    }
    function matchOnDay(match, key) {
        return Qt.formatDateTime(new Date(match.date), "yyyy-MM-dd") === key || (match.state === "in" && key === root.todayKey);
    }

    onStateFilterChanged: { root.seriesFilter = ""; list.positionViewAtBeginning(); }
    onCategoryFilterChanged: { root.seriesFilter = ""; list.positionViewAtBeginning(); }
    onFormatFilterChanged: { root.seriesFilter = ""; list.positionViewAtBeginning(); }
    onSeriesFilterChanged: list.positionViewAtBeginning()
    onDayFilterChanged: { root.seriesFilter = ""; list.positionViewAtBeginning(); }
    onSeriesOptionsChanged: if (!root.seriesOptions.some(option => option.id === root.seriesFilter)) root.seriesFilter = ""

    component FilterRow: Flickable {
        id: row
        required property var options
        required property string selected
        signal chosen(string key)
        Layout.fillWidth: true
        implicitHeight: 36
        contentWidth: chips.implicitWidth
        contentHeight: 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Row {
            id: chips
            spacing: 8
            Repeater {
                model: row.options
                delegate: SportsFilterChip {
                    required property var modelData
                    label: modelData.label
                    badge: modelData.badge ?? ""
                    toggled: row.selected === modelData.id
                    onClicked: row.chosen(modelData.id)
                    onActiveFocusChanged: if (activeFocus) row.contentX = Math.max(0, Math.min(x, row.contentWidth - row.width))
                }
            }
        }
    }

    Component.onCompleted: Cricket.ensureFresh()
    onVisibleChanged: if (visible) Cricket.ensureFresh()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            MaterialShapeWrappedMaterialSymbol {
                shape: MaterialShape.Shape.Cookie9Sided
                text: "sports_cricket"
                iconSize: 24
                fill: 1
                padding: 10
                color: Appearance.colors.colPrimaryContainer
                colSymbol: Appearance.colors.colOnPrimaryContainer
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    text: Translation.tr("Cricket")
                    font.pixelSize: Appearance.font.pixelSize.title
                    font.family: Appearance.font.family.title
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.updatedText
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    elide: Text.ElideRight
                }
            }
            RippleButton {
                implicitWidth: 36
                implicitHeight: 36
                buttonRadius: 18
                toggled: root.moreFilters
                Accessible.name: Translation.tr("Filter cricket competitions and formats")
                onClicked: root.moreFilters = !root.moreFilters
                contentItem: MaterialSymbol { text: "filter_alt"; iconSize: 20; horizontalAlignment: Text.AlignHCenter; color: root.moreFilters ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext }
                StyledToolTip { text: Translation.tr("Filter cricket competitions and formats") }
            }
            RippleButton {
                implicitWidth: 44
                implicitHeight: 44
                buttonRadius: 22
                enabled: !Cricket.loading
                colBackground: Appearance.colors.colSecondaryContainer
                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                Accessible.name: Translation.tr("Refresh cricket scores")
                onClicked: Cricket.refresh(true)
                contentItem: MaterialSymbol {
                    text: "refresh"
                    iconSize: 22
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledToolTip { text: Translation.tr("Refresh cricket scores") }
            }
        }
        FilterRow {
            selected: root.stateFilter
            options: [
                { id: "", label: Translation.tr("All"), badge: String(Cricket.matches.length) },
                { id: "in", label: Translation.tr("Live"), badge: String(Cricket.liveMatches.length) },
                { id: "pre", label: Translation.tr("Upcoming") },
                { id: "post", label: Translation.tr("Results") }
            ]
            onChosen: key => root.stateFilter = key
        }
        FilterRow {
            selected: root.dayFilter
            options: root.dayOptions
            onChosen: key => root.dayFilter = key
        }
        FilterRow {
            visible: root.moreFilters || root.categoryFilter !== ""
            selected: root.categoryFilter
            options: root.optionsFor("category", Translation.tr("All cricket"))
            onChosen: key => root.categoryFilter = key
        }
        FilterRow {
            visible: root.moreFilters || root.formatFilter !== ""
            selected: root.formatFilter
            options: root.optionsFor("format", Translation.tr("All formats"))
            onChosen: key => root.formatFilter = key
        }
        FilterRow {
            visible: root.seriesOptions.length > 2
            selected: root.seriesFilter
            options: root.seriesOptions
            onChosen: key => root.seriesFilter = key
        }
        Rectangle {
            Layout.fillWidth: true
            visible: Cricket.matches.length > 0 && (Cricket.failed || Cricket.partial || Cricket.stale)
            implicitHeight: notice.implicitHeight + 20
            radius: Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer
            StyledText {
                id: notice
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                text: Translation.tr("Some scores may be out of date. Refresh to try again.")
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnSecondaryContainer
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds
            model: root.groupedMatches
            header: Loader {
                width: list.width
                active: root.featuredMatch !== null
                height: active ? (item?.implicitHeight ?? 0) + 14 : 0
                onLoaded: Qt.callLater(() => list.positionViewAtBeginning())
                sourceComponent: CricketInsights {
                    match: root.featuredMatch
                    insights: root.featuredMatch?.insights ?? null
                    predictionOnly: true
                }
            }
            delegate: ColumnLayout {
                id: matchGroup
                required property var modelData
                required property int index
                width: list.width
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    visible: matchGroup.index === 0 || root.groupedMatches[matchGroup.index - 1]?.series.id !== matchGroup.modelData.series.id
                    spacing: 8
                    Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 4; color: Appearance.colors.colPrimary }
                    StyledText { Layout.fillWidth: true; text: matchGroup.modelData.series.name; font.pixelSize: Appearance.font.pixelSize.normal; font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer1; wrapMode: Text.Wrap }
                    StyledText { text: String(root.groupedMatches.filter(match => match.series.id === matchGroup.modelData.series.id).length); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                }
                CricketMatchCard {
                    Layout.fillWidth: true
                    match: matchGroup.modelData
                    onOpenRequested: root.detailMatch = matchGroup.modelData
                }
            }
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 24)
                visible: list.count === 0
                spacing: 12
                MaterialLoadingIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: Cricket.loading
                    loading: Cricket.loading
                }
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !Cricket.loading
                    text: Cricket.failed ? "cloud_off" : "sports_cricket"
                    iconSize: 40
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Cricket.loading ? Translation.tr("Loading cricket matches…")
                        : Cricket.failed && Cricket.matches.length === 0 ? Translation.tr("Could not load cricket. Check your connection and try again.")
                        : Cricket.matches.length === 0 ? Translation.tr("No matches in the current feed. Try refreshing later.")
                        : root.stateFilter === "in" && !root.categoryFilter && !root.formatFilter ? Translation.tr("No live matches right now. Check upcoming matches or results.")
                        : Translation.tr("No matches with these filters. Clear filters to see all cricket.")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                }
                SportsFilterChip {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !Cricket.loading
                    label: Cricket.matches.length === 0 ? Translation.tr("Try again") : Translation.tr("Clear filters")
                    onClicked: {
                        if (Cricket.matches.length === 0) Cricket.refresh(true);
                        else { root.stateFilter = ""; root.categoryFilter = ""; root.formatFilter = ""; root.seriesFilter = ""; root.dayFilter = ""; }
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Worldwide coverage via Cricbuzz")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
    Loader {
        anchors.fill: parent
        active: root.detailMatch !== null
        sourceComponent: CricketDetailPage {
            match: Cricket.matches.find(match => match.id === root.detailMatch?.id) ?? root.detailMatch
            onClosed: root.detailMatch = null
        }
        onLoaded: item.forceActiveFocus()
    }
}
