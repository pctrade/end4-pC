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
            property int page: 1
            property int limit: 20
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
                    const images = r.photos.slice((req.page - 1) * req.limit, req.page * req.limit).map(p => ({
                        "id": Qt.md5(p.src),
                        "width": p.width,
                        "height": p.height,
                        "aspect_ratio": p.width / p.height,
                        "tags": `${r.entity.name}${r.entity.group ? " · " + r.entity.group : ""}\n${p.title}`,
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
                        : Translation.tr("No more photos of %1").arg(r.entity.name));
                }
            }
            onExited: {
                finish([], root.failMessage); // no-op if the result already came
                req.destroy();
            }
        }
    }
    function makeKpoppingRequest(tags, limit, page) {
        if (root.kpopRequest) root.kpopRequest.cancel(); // one search at a time: the newer one wins
        // a kpopping page is 30 posts with at least a photo each: load enough pages to reach this one
        const pages = Math.max(1, Math.ceil(page * limit / 30));
        root.kpopRequest = kpopRequestComponent.createObject(root, {
            response: root.booruResponseDataComponent.createObject(null, {
                "provider": "kpopping", "tags": tags, "page": page, "images": [], "message": ""
            }),
            page: page,
            limit: limit,
            command: ["python3", Kpopping.bridge, "search", tags.join(" "), "--pages", String(pages)],
        });
        root.runningRequests++;
        root.kpopRequest.running = true;
    }

    function makeRequest(tags, nsfw=false, limit=20, page=1) {
        makeKpoppingRequest(tags, limit, page);
    }
}
