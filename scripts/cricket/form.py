"""fetch recent team results and calculate format-specific form summaries."""
import json
import time
from urllib.request import Request, urlopen

from cricket import CACHE, save
from scoreboard import normalize, records_from_html


def parse_results(html):
    for node in records_from_html(html):
        if not isinstance(node.get("teamMatchesData"), list):
            continue
        entries = [match for series in node["teamMatchesData"]
                   for match in series.get("matchDetailsMap", {}).get("match", [])]
        return normalize([{"matchType": "", "seriesMatches": [{"seriesAdWrapper": {"matches": entries}}]}])
    raise ValueError("team results are not available")


def fetch_results(team_id):
    if not team_id.isdigit():
        raise ValueError("invalid team id")
    path = CACHE / f"form_{team_id}.json"
    cached = None
    try:
        cached = json.loads(path.read_text())
        if not isinstance(cached.get("matches"), list) or not isinstance(cached.get("fetched"), (int, float)):
            cached = None
        if cached and 0 <= time.time() - cached["fetched"] < 900:
            return {**cached, "stale": False}
    except (OSError, ValueError, AttributeError):
        cached = None
    try:
        request = Request(f"https://www.cricbuzz.com/cricket-team/team/{team_id}/results", headers={"User-Agent": "Mozilla/5.0"})
        with urlopen(request, timeout=15) as response:
            matches = parse_results(response.read(4_000_000).decode("utf-8"))
        result = {"fetched": time.time(), "matches": matches, "stale": False}
        save(path, result)
        return result
    except Exception:
        if cached and 0 <= time.time() - cached["fetched"] < 86400:
            return {**cached, "stale": True}
        raise


def outcome(match, team_id):
    text = match["status"].lower()
    if "drawn" in text or "match draw" in text:
        return "D"
    if "tied" in text and "won" not in text:
        return "T"
    for side in ("home", "away"):
        team = match[side]
        if any(text.startswith(name.lower() + " won") for name in (team["name"], team["abbr"]) if name):
            return "W" if team["id"] == team_id else "L"
    return "N"


def summarize(matches, team_id, match_format, before):
    games = []
    runs, wickets, bowling_wickets, balls, rate_runs = [], [], [], 0, 0
    for match in sorted(matches, key=lambda item: item["date"], reverse=True):
        if match["format"] != match_format or match["state"] != "post" or match["date"] >= before:
            continue
        sides = {team["id"]: team for team in (match["home"], match["away"])}
        if team_id not in sides:
            continue
        mine = sides[team_id]
        other = match["away"] if match["home"]["id"] == team_id else match["home"]
        result = outcome(match, team_id)
        games.append({"id": match["id"], "date": match["date"], "opponent": other["name"], "opponentId": other["id"],
                      "result": result, "score": mine["score"], "status": match["status"]})
        if result != "N":
            for inning in mine["innings"]:
                score = inning["score"].rstrip("d").split("/")
                runs.append(int(score[0]))
                if len(score) > 1:
                    wickets.append(int(score[1]))
                if inning["overs"]:
                    whole, _, remainder = inning["overs"].partition(".")
                    balls += int(whole) * 6 + int(remainder or 0)
                    rate_runs += int(score[0])
            for inning in other["innings"]:
                score = inning["score"].rstrip("d").split("/")
                if len(score) > 1:
                    bowling_wickets.append(int(score[1]))
        if len(games) >= 10:
            break
    mean = lambda values: round(sum(values) / len(values), 1) if values else None
    return {"games": games, "wins": sum(game["result"] == "W" for game in games),
            "losses": sum(game["result"] == "L" for game in games),
            "draws": sum(game["result"] == "D" for game in games),
            "avgRuns": mean(runs), "avgWickets": mean(wickets), "avgTaken": mean(bowling_wickets),
            "runRate": round(rate_runs * 6 / balls, 2) if balls else None}
