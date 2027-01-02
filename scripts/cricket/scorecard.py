"""fetch the public match scorecard, including every available innings."""
import json
import datetime as dt
import sys
import time
from urllib.request import Request, urlopen

from cricket import CACHE, save
from scoreboard import overs_text, records_from_html


def parse_scorecard(html, match_id):
    for node in records_from_html(html):
        header = node.get("matchHeader", {})
        if str(header.get("matchId")) != match_id or not isinstance(node.get("scoreCard"), list):
            continue
        innings = []
        for entry in node["scoreCard"]:
            batting = entry.get("batTeamDetails") or {}
            bowling = entry.get("bowlTeamDetails") or {}
            score = entry.get("scoreDetails") or {}
            innings.append({
                "id": str(entry.get("inningsId", "")),
                "team": batting.get("batTeamName", ""), "abbr": batting.get("batTeamShortName", ""),
                "runs": score.get("runs"), "wickets": score.get("wickets"),
                "overs": overs_text(score.get("overs")), "runRate": score.get("runRate"),
                "declared": bool(score.get("isDeclared") or score.get("declared")),
                "extras": (entry.get("extrasData") or {}).get("total"),
                "batters": [{"name": player.get("batName", ""), "dismissal": player.get("outDesc", ""),
                             **{key: player.get(key) for key in ("runs", "balls", "fours", "sixes", "strikeRate")}}
                            for player in (batting.get("batsmenData") or {}).values()],
                "bowlers": [{"name": player.get("bowlName", ""), "overs": overs_text(player.get("overs")),
                             **{key: player.get(key) for key in ("maidens", "runs", "wickets", "economy")}}
                            for player in (bowling.get("bowlersData") or {}).values()],
            })
        toss = header.get("tossResults") or {}
        venue = header.get("venue") or {}
        return {
            "id": match_id, "innings": innings, "status": header.get("status", ""),
            "date": dt.datetime.fromtimestamp(header["matchStartTimestamp"] / 1000, dt.timezone.utc).isoformat(),
            "format": header.get("matchFormat", ""),
            "home": {"id": str(header.get("team1", {}).get("id", "")), "name": header.get("team1", {}).get("name", "")},
            "away": {"id": str(header.get("team2", {}).get("id", "")), "name": header.get("team2", {}).get("name", "")},
            "tossWinner": toss.get("tossWinnerName", ""), "tossDecision": toss.get("decision", ""),
            "venue": ", ".join(filter(None, [venue.get("name"), venue.get("city"), venue.get("country")])),
            "playersOfTheMatch": [player.get("name", "") for player in header.get("playersOfTheMatch", [])],
        }
    raise ValueError("match scorecard is not available")


def fetch_scorecard(match_id, force=False):
    if not match_id.isdigit():
        raise ValueError("invalid match id")
    path = CACHE / f"scorecard_{match_id}.json"
    cached = None
    try:
        cached = json.loads(path.read_text())
        if cached.get("id") != match_id or "home" not in cached or not isinstance(cached.get("fetched"), (int, float)):
            cached = None
        if cached and not force and 0 <= time.time() - cached["fetched"] < 60:
            return {**cached, "stale": False}
    except (OSError, ValueError, AttributeError):
        cached = None
    try:
        request = Request(f"https://www.cricbuzz.com/live-cricket-scorecard/{match_id}", headers={"User-Agent": "Mozilla/5.0"})
        with urlopen(request, timeout=15) as response:
            result = parse_scorecard(response.read(4_000_000).decode("utf-8"), match_id)
        result.update(fetched=time.time(), stale=False)
        save(path, result)
        return result
    except Exception:
        if cached and 0 <= time.time() - cached["fetched"] < 86400:
            return {**cached, "stale": True}
        raise


if __name__ == "__main__":
    try:
        from insights import load_histories, match_insights
        result = fetch_scorecard(sys.argv[1], "--force" in sys.argv)
        histories = load_histories([result[side]["id"] for side in ("home", "away")])
        result["insights"] = match_insights(result, histories)
        json.dump(result, sys.stdout, ensure_ascii=False)
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
