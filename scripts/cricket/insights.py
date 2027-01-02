"""derive an explicitly labelled pre-match estimate from recent form."""
from concurrent.futures import ThreadPoolExecutor

from form import fetch_results, summarize


def prediction(home, away, match_format):
    home_count = home["wins"] + home["losses"] + home["draws"]
    away_count = away["wins"] + away["losses"] + away["draws"]
    if min(home_count, away_count) < 2:
        return None
    # add-one smoothing and shrinkage keep tiny samples near an even contest.
    h = (home["wins"] + 1) / (home["wins"] + home["losses"] + 2)
    a = (away["wins"] + 1) / (away["wins"] + away["losses"] + 2)
    relative = h * (1 - a) / (h * (1 - a) + a * (1 - h))
    evidence = min(home_count, away_count)
    home_win = 0.5 + (relative - 0.5) * evidence / (evidence + 10)
    draw = 0
    if match_format in ("TEST", "FC"):
        games = {game["id"]: game for game in home["games"] + away["games"] if game["result"] in ("W", "L", "D")}
        draw = (sum(game["result"] == "D" for game in games.values()) + 1) / (len(games) + 5)
    return {"home": home_win * (1 - draw), "away": (1 - home_win) * (1 - draw), "draw": draw,
            "homeSample": home_count, "awaySample": away_count, "limited": evidence < 5,
            "method": "recent-form-v1"}


def load_histories(team_ids):
    def load(team_id):
        try:
            return team_id, fetch_results(team_id)
        except Exception:
            return team_id, None
    with ThreadPoolExecutor(max_workers=4) as pool:
        return dict(pool.map(load, set(team_ids)))


def match_insights(match, histories):
    summaries = []
    for side in ("home", "away"):
        history = histories.get(match[side]["id"])
        summary = summarize((history or {}).get("matches", []), match[side]["id"], match["format"], match["date"])
        summary["unavailable"] = history is None
        summaries.append(summary)
    home, away = summaries
    stale = any(history and history.get("stale") for history in (histories.get(match["home"]["id"]), histories.get(match["away"]["id"])))
    h2h = [game for game in home["games"] if game["opponent"] == match["away"]["name"]]
    return {"home": home, "away": away, "headToHead": h2h, "stale": bool(stale),
            "prediction": prediction(home, away, match["format"]) if not stale else None}
