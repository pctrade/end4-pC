import json
from pathlib import Path
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts/cricket"))
import cricket
from form import outcome, summarize
from insights import prediction
from scorecard import parse_scorecard
from scoreboard import groups_from_html, normalize, overs_text


def html(*records):
    stream = "".join(f"{i}:" + json.dumps(record) + "\n" for i, record in enumerate(records))
    # The framework can split a record over multiple script chunks.
    middle = len(stream) // 2
    return "".join("<script>self.__next_f.push(" + json.dumps([1, chunk]) + ")</script>"
                   for chunk in (stream[:middle], stream[middle:]))


def group(category="International", state="In Progress"):
    return {"matchType": category, "seriesMatches": [{"ad": True}, {"seriesAdWrapper": {"matches": [{
        "matchInfo": {"matchId": 1, "startDate": "1798839000000", "state": state,
                      "team1": {"teamId": 7, "teamName": "New Zealand", "teamSName": "NZ", "imageId": 776333},
                      "team2": {"teamId": 8, "teamName": "South Africa", "teamSName": "SA"},
                      "currBatTeamId": 7, "matchFormat": "TEST", "seriesId": 10,
                      "seriesName": "Test series", "status": "Day 3: stumps"},
        "matchScore": {"team1Score": {"inngs1": {"runs": 300, "wickets": 10, "overs": 89.6},
                                      "inngs2": {"runs": 123, "wickets": 2, "overs": 34.2, "isDeclared": True}}}
    }]}}]}


class ScoreboardTests(unittest.TestCase):
    def test_page_list_takes_precedence_over_header(self):
        header = {"currentMatchesList": {"typeMatches": [group()]}}
        page = ["component", {"pageType": "upcoming", "matches": [group("Women", "Preview")]}]
        matches = normalize(groups_from_html(html(header, page)))
        self.assertEqual(matches[0]["category"], "Women")
        self.assertEqual(matches[0]["state"], "pre")

    def test_empty_feed_is_distinct_from_changed_html(self):
        self.assertEqual(groups_from_html(html({"currentMatchesList": {"typeMatches": []}})), [])
        with self.assertRaises(ValueError):
            groups_from_html("<html>Service unavailable</html>")

    def test_test_innings_and_batting_team(self):
        match = normalize([group()])[0]
        self.assertEqual(match["home"]["score"], "300/10 & 123/2d")
        self.assertEqual(match["home"]["innings"][0]["overs"], "90")
        self.assertEqual(match["home"]["overs"], "34.2")
        self.assertTrue(match["home"]["batting"])
        self.assertIn("/c776333/", match["home"]["logo"])
        self.assertEqual(match["away"]["logo"], "")
        self.assertEqual(match["away"]["score"], "")
        self.assertTrue(match["date"].endswith("+00:00"))

    def test_all_categories_and_non_live_states(self):
        for category in ("International", "League", "Domestic", "Women"):
            for state, expected in (("Complete", "post"), ("Abandon", "post"),
                                    ("Postponed", "pre"), ("Stumps", "in"), ("New state", "unknown")):
                match = normalize([group(category, state)])[0]
                self.assertEqual((match["category"], match["state"]), (category, expected))

    def test_overs_are_balls_not_decimal_fractions(self):
        self.assertEqual([overs_text(v) for v in (None, 0, 12.0, 19.6, 3.4)], ["", "0", "12", "20", "3.4"])


class CacheTests(unittest.TestCase):
    def test_offline_cache_preserves_timestamp_and_expires(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(cricket, "CACHE", Path(directory)), \
                patch.object(cricket, "urlopen", side_effect=OSError("offline")):
            saved = {"version": 1, "fetched": time.time() - 600, "matches": normalize([group()])}
            cricket.save(Path(directory) / "live.json", saved)
            cached, failed = cricket.load_page("live")
            self.assertTrue(failed)
            self.assertEqual(cached["fetched"], saved["fetched"])
            saved["fetched"] -= 86400
            cricket.save(Path(directory) / "live.json", saved)
            self.assertEqual(cricket.load_page("live"), (None, True))

    def test_partial_feed_merges_and_live_wins(self):
        old = {"fetched": 100, "matches": normalize([group(state="Preview")])}
        new = {"fetched": 200, "matches": normalize([group()])}
        pages = {"recent": (None, True), "upcoming": (old, False), "live": (new, False)}
        with patch.object(cricket, "load_page", side_effect=lambda name, force: pages[name]), \
                patch("insights.load_histories", return_value={}), \
                patch.object(cricket, "save"):
            result = cricket.collect()
        self.assertTrue(result["partial"])
        self.assertEqual(len(result["matches"]), 1)
        self.assertEqual(result["matches"][0]["state"], "in")
        self.assertEqual(result["generated"], "1970-01-01T00:03:20+00:00")

    def test_total_failure_does_not_overwrite_cache(self):
        with patch.object(cricket, "load_page", return_value=(None, True)), patch.object(cricket, "save") as save:
            with self.assertRaises(RuntimeError):
                cricket.collect()
            save.assert_not_called()


class InsightTests(unittest.TestCase):
    def test_estimates_are_symmetric_and_sum_to_one(self):
        strong = {"wins": 7, "losses": 3, "draws": 0, "games": []}
        weak = {"wins": 3, "losses": 7, "draws": 0, "games": []}
        first, reverse = prediction(strong, weak, "T20"), prediction(weak, strong, "T20")
        self.assertGreater(first["home"], first["away"])
        self.assertAlmostEqual(first["home"], reverse["away"])
        self.assertAlmostEqual(first["home"] + first["away"] + first["draw"], 1)

    def test_small_samples_are_labelled_and_missing_data_has_no_prediction(self):
        small = {"wins": 1, "losses": 1, "draws": 0, "games": []}
        self.assertTrue(prediction(small, small, "T20")["limited"])
        self.assertIsNone(prediction({**small, "losses": 0}, small, "T20"))

    def test_test_predictions_include_draws(self):
        data = {"wins": 1, "losses": 1, "draws": 1,
                "games": [{"id": "1", "result": "D"}, {"id": "2", "result": "W"}, {"id": "3", "result": "L"}]}
        estimate = prediction(data, data, "TEST")
        self.assertGreater(estimate["draw"], 0)
        self.assertAlmostEqual(sum(estimate[k] for k in ("home", "away", "draw")), 1)

    def test_form_excludes_the_match_itself_and_other_formats(self):
        match = normalize([group(state="Complete")])[0]
        match["status"] = "New Zealand won by 10 runs"
        self.assertEqual(outcome(match, "7"), "W")
        self.assertEqual(outcome(match, "8"), "L")
        self.assertEqual(summarize([match], "7", "TEST", match["date"])["games"], [])
        self.assertEqual(summarize([match], "7", "T20", "2028-01-01")["games"], [])
        summary = summarize([match], "7", "TEST", "2028-01-01")
        self.assertEqual(summary["wins"], 1)
        self.assertEqual(summary["avgRuns"], 211.5)
        self.assertEqual(summary["runRate"], round(423 * 6 / (90 * 6 + 34 * 6 + 2), 2))


class ScorecardTests(unittest.TestCase):
    def test_empty_upcoming_scorecard_retains_match_metadata(self):
        data = {"scoreCard": [], "matchHeader": {"matchId": 1, "matchStartTimestamp": 1798839000000,
                "matchFormat": "T20", "team1": {"id": 7, "name": "New Zealand"},
                "team2": {"id": 8, "name": "South Africa"}}}
        parsed = parse_scorecard(html(data), "1")
        self.assertEqual(parsed["innings"], [])
        self.assertEqual(parsed["home"]["id"], "7")
        self.assertEqual(parsed["format"], "T20")
        with self.assertRaises(ValueError):
            parse_scorecard(html(data), "2")

    def test_full_scorecard_preserves_batting_bowling_and_declarations(self):
        data = {"matchHeader": {"matchId": 1, "matchStartTimestamp": 1798839000000}, "scoreCard": [{
            "inningsId": 3, "scoreDetails": {"runs": 200, "wickets": 4, "overs": 39.6, "isDeclared": True},
            "batTeamDetails": {"batTeamName": "New Zealand", "batsmenData": {"bat_1": {"batName": "A batter", "runs": 70, "balls": 40, "outDesc": "not out"}}},
            "bowlTeamDetails": {"bowlersData": {"bowl_1": {"bowlName": "A bowler", "overs": 9.6, "wickets": 3, "runs": 40}}}
        }]}
        inning = parse_scorecard(html(data), "1")["innings"][0]
        self.assertEqual(inning["overs"], "40")
        self.assertTrue(inning["declared"])
        self.assertEqual(inning["batters"][0]["dismissal"], "not out")
        self.assertEqual(inning["bowlers"][0]["overs"], "10")
        self.assertEqual(inning["bowlers"][0]["wickets"], 3)


if __name__ == "__main__":
    unittest.main()
