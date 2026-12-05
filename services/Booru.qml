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

    // kpopping: the wallpaper picker's bridge finds the idol/group and lists its posts' photos
    Process {
        id: kpopRequest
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
            root.responseFinished();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!line.includes('"status"')) return; // progress lines
                kpopRequest.running = false; // got the result: skip the thumbnails it would fetch next
                let r;
                try { r = JSON.parse(line); } catch (e) { return kpopRequest.finish([], root.failMessage); }
                if (r.status !== "ok") return kpopRequest.finish([], r.message ?? root.failMessage);
                const images = r.photos.slice((kpopRequest.page - 1) * kpopRequest.limit, kpopRequest.page * kpopRequest.limit).map(p => ({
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
                kpopRequest.finish(images, images.length > 0 ? ""
                    : Translation.tr("No more photos of %1").arg(r.entity.name));
            }
        }
        onExited: finish([], root.failMessage) // ended without a result line
    }
    function makeKpoppingRequest(tags, limit, page) {
        if (kpopRequest.response) { // one search at a time: the newer one wins
            kpopRequest.running = false;
            kpopRequest.finish([], "");
        }
        kpopRequest.response = root.booruResponseDataComponent.createObject(null, {
            "provider": "kpopping", "tags": tags, "page": page, "images": [], "message": ""
        });
        kpopRequest.page = page;
        kpopRequest.limit = limit;
        // a kpopping page is 30 posts with at least a photo each: load enough pages to reach this one
        const pages = Math.max(1, Math.ceil(page * limit / 30));
        kpopRequest.command = ["python3", Kpopping.bridge, "search", tags.join(" "), "--pages", String(pages)];
        root.runningRequests++;
        kpopRequest.running = true;
    }

    function makeRequest(tags, nsfw=false, limit=20, page=1) {
        makeKpoppingRequest(tags, limit, page);
    }
}
