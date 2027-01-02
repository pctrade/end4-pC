#!/usr/bin/env python3
"""Fetch all cricket categories, retaining dated snapshots when offline."""
import concurrent.futures
import datetime as dt
import json
import os
from pathlib import Path
import sys
import tempfile
import time
from urllib.request import Request, urlopen

from scoreboard import groups_from_html, normalize

CACHE = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache"))) / "quickshell/cricket"
BASE = "https://www.cricbuzz.com/cricket-match/live-scores"
PAGES = {"recent": ("/recent-matches", 900), "upcoming": ("/upcoming-matches", 900), "live": ("", 60)}


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as handle:
        temp = Path(handle.name)
        json.dump(data, handle, ensure_ascii=False)
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def load_page(name, force=False):
    suffix, ttl = PAGES[name]
    path = CACHE / f"{name}.json"
    cached = None
    try:
        cached = json.loads(path.read_text())
        if cached.get("version") != 1 or not isinstance(cached.get("matches"), list) or not isinstance(cached.get("fetched"), (int, float)):
            cached = None
    except (OSError, ValueError, AttributeError):
        pass
    if cached and not force and 0 <= time.time() - cached["fetched"] < ttl:
        return cached, False
    try:
        request = Request(BASE + suffix, headers={"User-Agent": "Mozilla/5.0", "Accept": "text/html"})
        with urlopen(request, timeout=15) as response:
            groups = groups_from_html(response.read(4_000_000).decode("utf-8"))
        data = {"version": 1, "fetched": time.time(), "matches": normalize(groups)}
        save(path, data)
        return data, False
    except Exception as error:
        print(f"Cricket {name}: {error}", file=sys.stderr)
        if cached and 0 <= time.time() - cached["fetched"] < 86400:
            return cached, True
        return None, True


def collect(force=False):
    names = list(PAGES)
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        pages = dict(zip(names, pool.map(lambda name: load_page(name, force), names)))
    if not any(data is not None for data, _ in pages.values()):
        raise RuntimeError("Could not load cricket scores")
    matches = {}
    for data, _ in pages.values():
        for match in (data or {}).get("matches", []):
            matches[match["id"]] = match
    from insights import load_histories, match_insights
    horizon = dt.datetime.now(dt.timezone.utc) + dt.timedelta(days=2)
    active = [match for match in matches.values() if match["state"] in ("pre", "in")
              and dt.datetime.fromisoformat(match["date"]) <= horizon]
    histories = load_histories([match[side]["id"] for match in active for side in ("home", "away")])
    for match in active:
        match["insights"] = match_insights(match, histories)
    live = pages["live"][0]
    fetched = live["fetched"] if live else min(data["fetched"] for data, _ in pages.values() if data)
    result = {
        "generated": dt.datetime.fromtimestamp(fetched, dt.timezone.utc).isoformat(),
        "partial": any(failed for _, failed in pages.values()),
        "source": "Cricbuzz", "matches": list(matches.values()),
    }
    save(CACHE / "matches.json", result)
    return result


if __name__ == "__main__":
    try:
        json.dump(collect("--force" in sys.argv), sys.stdout, ensure_ascii=False)
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
