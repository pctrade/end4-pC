# cricket sidebar

the sports page includes cricket and football. cricket covers all categories
returned by cricbuzz's public live, upcoming and recent scoreboards, including
international, league, domestic and women's matches worldwide. coverage and
the fixture window depend on the source. no api key or extra python package
is required.

## inside the panel

- real team logos, local match times, runs, wickets, overs and results
- filters for dates, series, match status, categories and formats
- match details with scorecard, stats and prediction tabs
- every available innings, batting and bowling figures, toss and venue
- recent same-format team results, innings averages and head-to-head results
- independent cricket and football settings and a remembered sport selection

scores refresh every minute while the sidebar is open. team results and
fixture pages are cached for 15 minutes. opening a live match refreshes its
scorecard every minute. manual refresh reloads the scorecard. failed requests
retain dated saved data for up to 24 hours and show a stale-data message.

## prediction model

`recent-form-v1` is an uncalibrated pre-match form estimate, including when
displayed on a live match. it is not a live win-probability model or a fetched
bookmaker forecast. it does not incorporate the toss, playing eleven, pitch,
weather or the current chase.

the model uses up to 10 available results per team in the same format, before
the selected match's start. it requires at least 2 recognised results per
team. abandoned and unrecognised outcomes are excluded. fewer than 5 results
per team is labelled limited data. stale histories produce no prediction.

win rates use add-one smoothing. a log5 comparison is shrunk toward an even
contest by `n / (n + 10)`, where `n` is the smaller sample size. tests and
first-class matches add a smoothed draw rate from deduplicated historical
games. probabilities sum to one; missing data is not replaced with invented
statistics. run rates convert cricket overs to balls before calculation.

## checks

```sh
python3 -B -m unittest discover -s tests/cricket -v
python3 -B scripts/cricket/cricket.py --force
python3 -B scripts/cricket/scorecard.py <match-id>
```

the parser reads embedded json without executing page scripts. fixture and
scorecard schema failures are treated as errors rather than empty results.
