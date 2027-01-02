"""Read public Cricbuzz scoreboard data without executing page JavaScript."""
import datetime as dt
import json
import re


def walk(value):
    if isinstance(value, dict):
        yield value
        for child in value.values():
            yield from walk(child)
    elif isinstance(value, list):
        for child in value:
            yield from walk(child)


def records_from_html(html):
    chunks = re.findall(r'self\.__next_f\.push\((\[1,.*?\])\)</script>', html, re.S)
    stream = "".join(json.loads(chunk)[1] for chunk in chunks)
    for line in stream.splitlines():
        try:
            record = json.loads(line.split(":", 1)[1])
        except (ValueError, IndexError):
            continue
        yield from walk(record)


def groups_from_html(html):
    groups = None
    for node in records_from_html(html):
            # Dedicated recent/upcoming pages take precedence over the header ticker.
            if "pageType" in node and isinstance(node.get("matches"), list):
                return node["matches"]
            current = node.get("currentMatchesList", {})
            if isinstance(current, dict) and isinstance(current.get("typeMatches"), list):
                groups = current["typeMatches"]
    if groups is None:
        raise ValueError("Scoreboard data is missing from the page")
    return groups


def overs_text(value):
    if value is None:
        return ""
    whole, _, balls = str(value).partition(".")
    # The provider uses 19.6 for a completed twentieth over.
    if balls == "6":
        return str(int(whole) + 1)
    return whole if not balls or balls == "0" else f"{whole}.{balls}"


def team_data(team, scores, batting_id):
    innings = []
    for key in sorted(scores):
        score = scores[key]
        if not isinstance(score, dict) or score.get("runs") is None:
            continue
        runs, wickets = score["runs"], score.get("wickets")
        text = str(runs) if wickets is None else f"{runs}/{wickets}"
        if score.get("isDeclared"):
            text += "d"
        overs = overs_text(score.get("overs"))
        innings.append({"score": text, "overs": overs})
    return {
        "id": str(team.get("teamId", "")),
        "name": team.get("teamName") or team.get("teamSName") or "TBC",
        "abbr": team.get("teamSName") or "TBC",
        "logo": f"https://static.cricbuzz.com/a/img/v1/i1/c{team['imageId']}/i.jpg?d=low&p=det" if str(team.get("imageId", "")).isdigit() else "",
        "batting": team.get("teamId") == batting_id,
        "innings": innings,
        "score": " & ".join(item["score"] for item in innings),
        "overs": innings[-1]["overs"] if innings else "",
    }


def normalize(groups):
    matches = {}
    for group in groups:
        for series in group.get("seriesMatches", []):
            for entry in series.get("seriesAdWrapper", {}).get("matches", []):
                info = entry.get("matchInfo", {})
                match_id = str(info.get("matchId", ""))
                if not match_id.isdigit():
                    continue
                date = dt.datetime.fromtimestamp(int(info["startDate"]) / 1000, dt.timezone.utc)
                status = info.get("state", "").lower()
                state = "in"
                if status in ("complete", "abandon", "abandoned", "no result", "cancelled", "canceled"):
                    state = "post"
                elif status in ("preview", "upcoming", "toss", "scheduled", "postponed"):
                    state = "pre"
                elif status not in ("in progress", "live", "innings break", "stumps", "lunch", "tea", "rain", "delay", "delayed"):
                    state = "unknown"
                score = entry.get("matchScore") or {}
                venue = info.get("venueInfo") or {}
                matches[match_id] = {
                    "id": match_id, "date": date.isoformat(), "state": state,
                    "status": info.get("status") or info.get("stateTitle") or "",
                    "format": info.get("matchFormat") or "", "category": group.get("matchType", ""),
                    "description": info.get("matchDesc") or "",
                    "series": {"id": str(info.get("seriesId", "")), "name": info.get("seriesName") or "Cricket"},
                    "venue": ", ".join(filter(None, [venue.get("ground"), venue.get("city")])),
                    "home": team_data(info.get("team1") or {}, score.get("team1Score") or {}, info.get("currBatTeamId")),
                    "away": team_data(info.get("team2") or {}, score.get("team2Score") or {}, info.get("currBatTeamId")),
                    "url": f"https://www.cricbuzz.com/live-cricket-scores/{match_id}",
                }
    return list(matches.values())
