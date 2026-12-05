pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import Quickshell;
import Quickshell.Io;
import QtQuick;

/**
 * The sidebar's K-pop photo search (kpopping, through scripts/kpopping/kpopping_bridge.py).
 * Named Booru for the anime-booru service it replaced.
 */
Singleton {
    id: root
    property Component booruResponseDataComponent: BooruResponseData {}

    signal responseFinished()

    property string failMessage: Translation.tr("That didn't work. Type one idol or group name, e.g. winter or aespa")
    property var responses: []
    property int runningRequests: 0
    property var providers: {
        "system": { "name": Translation.tr("System") },
        "kpopping": {
            "name": "kpopping",
            "url": "https://kpopping.com",
            "api": "https://kpopping.com/api", // searched through scripts/kpopping/kpopping_bridge.py (makeKpoppingRequest)
            "description": Translation.tr("K-pop photos | Type an idol or group name, e.g. winter or aespa"),
        }
    }
    readonly property string currentProvider: "kpopping" // the only source (anime boorus removed 2026-12-04)

    function clearResponses() {
        responses = []
    }

    function addSystemMessage(message) {
        responses = [...responses, root.booruResponseDataComponent.createObject(null, {
            "provider": "system",
            "tags": [],
            "page": -1,
            "images": [],
            "message": `${message}`
        })]
    }

    // kpopping: the wallpaper picker's bridge finds the idol/group and lists its posts' photos.
    // One process per request: stopping a finished one is asynchronous, and with a shared process its late
    // exit landed on the next request (infinite scroll starts it right away) and failed that page.
    property var kpopRequest: null
    Component {
        id: kpopRequestComponent
        Process {
            id: req
            property var response: null
            property int start: 0      // first photo of the bridge's list this card shows
            property int pages: 1
            property int limit: 20
            property int tries: 0      // pages added on its own because the filters left none new
            function finish(images, message) {
                if (!response) return;
                response.images = images;
                response.message = message;
                root.runningRequests--;
                root.responses = [...root.responses, response];
                response = null;
                if (root.kpopRequest === req) root.kpopRequest = null;
                root.responseFinished();
            }
            function cancel() { // replaced by a newer search: no card, just stop
                if (!response) return;
                response = null;
                root.runningRequests--;
                running = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    if (!line.includes('"status"')) return; // progress lines
                    req.running = false; // got the result: skip the thumbnails it would fetch next
                    let r;
                    try { r = JSON.parse(line); } catch (e) { return req.finish([], root.failMessage); }
                    if (r.status !== "ok") return req.finish([], r.message ?? root.failMessage);
                    const photos = r.photos.slice(req.start, req.start + req.limit);
                    const response = req.response;
                    if (photos.length === 0 && r.more && req.tries < 3 && response) {
                        // orientation / resolution / fills can drop a whole page: load the next one by itself
                        req.cancel();
                        return root._startKpop(response, req.start, req.pages + 1, req.limit, req.tries + 1);
                    }
                    if (!response) return;
                    if (parseInt(response.page) === 1 && response.tags.length) Kpopping._remember(response.tags.join(" "), "kpopping"); // recent searches, shared with the picker
                    const name = r.entity?.name ?? response.tags.join(" ");
                    response.entity = r.entity ?? null;
                    response.candidates = r.candidates ?? [];
                    response.related = r.related ?? [];
                    response.more = !!r.more;
                    response.offset = req.start + photos.length;
                    response.total = r.photos.length;
                    response.bridgePages = req.pages;
                    const images = photos.map(p => ({
                        "id": Qt.md5(p.src),
                        "width": p.width,
                        "height": p.height,
                        "aspect_ratio": p.width / p.height,
                        "tags": `${name}${r.entity?.group ? " · " + r.entity.group : ""}\n${p.title}`,
                        "rating": "s",
                        "is_nsfw": false,
                        "md5": Qt.md5(p.src),
                        "preview_url": p.src,
                        "sample_url": p.src,
                        "file_url": p.src,
                        "file_ext": p.src.split('.').pop(),
                        "source": p.post ? `https://kpopping.com/kpics/${p.post}` : "",
                        "save": p.save, // <Group>/<Idol>/<file> under the wallpaper picker's kpopping folder
                        "photo": p,     // the bridge's photo as is: Kpopping.previewFromSidebar (Set as wallpaper)
                    }));
                    req.finish(images, images.length > 0 ? ""
                        : r.more ? Translation.tr("No photos of %1 match these filters yet. Scroll down for more").arg(name)
                        : Translation.tr("No more photos of %1").arg(name));
                }
            }
            onExited: {
                finish([], root.failMessage); // no-op if the result already came
                req.destroy();
            }
        }
    }
    function _startKpop(response, start, pages, limit, tries) {
        if (root.kpopRequest) root.kpopRequest.cancel(); // one search at a time: the newer one wins
        root.kpopRequest = kpopRequestComponent.createObject(root, {
            response: response,
            start: start,
            pages: pages,
            limit: limit,
            tries: tries,
            command: Kpopping.searchCommand(response.tags.join(" "), pages, Persistent.states.booru.kpopFilters, response.entityKey),
        });
        root.runningRequests++;
        root.kpopRequest.running = true;
    }
    function _newResponse(tags, page, entityKey) {
        return root.booruResponseDataComponent.createObject(null, {
            "provider": "kpopping", "tags": tags, "page": page, "images": [], "message": "", "entityKey": entityKey
        });
    }
    function makeKpoppingRequest(tags, limit, page, entityKey = "") {
        // a kpopping page is 30 posts with at least a photo each: load enough pages to reach this one
        _startKpop(_newResponse(tags, page, entityKey), (page - 1) * limit, Math.max(1, Math.ceil(page * limit / 30)), limit, 0);
    }
    readonly property var lastKpopResponse: [...root.responses].reverse().find(r => r.provider === "kpopping") ?? null
    // Infinite scroll: the photos after the last card's, same match and filters (more pages only once they're used up)
    function nextPage() {
        const last = root.lastKpopResponse;
        if (!last) return;
        const limit = Config.options.sidebar.booru.limit;
        const page = parseInt(last.page) + 1;
        if (last.total < 0) return makeKpoppingRequest(last.tags, limit, page, last.entityKey); // after a failed search
        _startKpop(_newResponse(last.tags, page, last.entityKey), last.offset,
            last.offset < last.total ? last.bridgePages : last.bridgePages + 1, limit, 0);
    }
    // A filter chip: the last search again from the top, with the new filters
    function setKpopFilters(list) {
        Persistent.states.booru.kpopFilters = list;
        if (root.lastKpopResponse) research(root.lastKpopResponse.tags, root.lastKpopResponse.entityKey);
    }
    // A search from the top in place of what the tab shows (filters changed, another match of the name picked)
    function research(tags, entityKey) {
        clearResponses();
        makeKpoppingRequest(tags, Config.options.sidebar.booru.limit, 1, entityKey);
    }

    function makeRequest(tags, nsfw=false, limit=20, page=1, entityKey="") {
        makeKpoppingRequest(tags, limit, page, entityKey);
    }
}
