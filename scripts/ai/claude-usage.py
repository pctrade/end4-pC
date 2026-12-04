#!/usr/bin/env python3
"""Claude Code usage for the bar: running sessions, plus the real plan limits (5-hour session and weekly,
as Claude Code's /usage shows them) from Anthropic's OAuth usage endpoint, with the login Claude Code
keeps in ~/.claude/.credentials.json. Percentages are used, 0-1. On failure prints {"error": ...} with
the sessions and no limits, so the shell keeps showing the last good numbers."""
import glob
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

home = os.path.expanduser("~/.claude")


def sessions():
    out = []
    for path in glob.glob(os.path.join(home, "sessions", "*.json")):
        try:
            with open(path) as f:
                session = json.load(f)
        except Exception:
            continue
        if os.path.exists(f"/proc/{session.get('pid')}"):
            out.append({"name": session.get("name", ""), "status": session.get("status", ""), "cwd": session.get("cwd", "")})
    return out


def epoch(iso):
    if not iso:
        return 0
    return int(datetime.fromisoformat(iso.replace("Z", "+00:00")).timestamp())


def window(data, key):
    w = data.get(key) or {}
    return (w.get("utilization") or 0) / 100, epoch(w.get("resets_at"))


def limits():
    with open(os.path.join(home, ".credentials.json")) as f:
        oauth = json.load(f)["claudeAiOauth"]
    if oauth.get("expiresAt", 0) / 1000 < time.time():
        raise RuntimeError("Claude login expired: open Claude Code to refresh it")
    req = urllib.request.Request(
        "https://api.anthropic.com/api/oauth/usage",
        headers={"Authorization": f"Bearer {oauth['accessToken']}", "anthropic-beta": "oauth-2025-04-20",
                 "Content-Type": "application/json", "User-Agent": "end4-pc-bar"},
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        data = json.load(resp)
    session, session_reset = window(data, "five_hour")
    week, week_reset = window(data, "seven_day")
    return {"percentage": session, "resetsAt": session_reset, "weeklyPercentage": week, "weeklyResetsAt": week_reset}


# The endpoint rate-limits hard (it 429s at one call a minute alongside Claude Code's own calls): ask at most
# every MIN_AGE seconds, wait out a 429, and show the cached numbers meanwhile instead of an error.
CACHE = os.path.expanduser("~/.cache/quickshell/claude-usage.json")
MIN_AGE, BACKOFF = 300, 600


def cached_limits(now):
    try:
        with open(CACHE) as f:
            cache = json.load(f)
    except Exception:
        cache = {}
    if cache.get("limits") and now - cache.get("at", 0) < MIN_AGE or now < cache.get("retryAt", 0):
        return cache, True
    try:
        cache = {"at": now, "limits": limits()}
    except urllib.error.HTTPError as e:
        wait = int(e.headers.get("Retry-After") or 0) if e.code == 429 else 0
        cache["retryAt"] = now + max(wait, BACKOFF if e.code == 429 else 60)
        cache["error"] = f"Usage request failed: HTTP {e.code}"
    except Exception as e:
        cache["retryAt"] = now + 60
        cache["error"] = str(e) or type(e).__name__
    else:
        cache.pop("error", None)
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE + ".tmp", "w") as f:
        json.dump(cache, f)
    os.replace(CACHE + ".tmp", CACHE)
    return cache, False


out: dict = {"sessions": sessions()}
cache, _ = cached_limits(int(time.time()))
if cache.get("limits"):
    out.update(cache["limits"])   # last good numbers, even while a retry waits
elif cache.get("error"):
    out["error"] = cache["error"]
print(json.dumps(out))
sys.exit(0)
