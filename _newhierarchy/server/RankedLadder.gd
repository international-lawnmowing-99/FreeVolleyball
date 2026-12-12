class_name RankedLadder
extends RefCounted

## A server's ranked ladder (N8): Glicko-2 ratings per account, rated once per period from
## the period's results, a matchmaking queue that pairs players of close rating (the window
## widens the longer someone waits, and blocked pairs are never matched, N3), the ranked
## rules every ranked match uses, and a leaderboard of established players.
##
## Plain data throughout, saved with `to_dict()`. Times are passed in (seconds, on whatever
## clock the caller keeps: the server's tick() clock), never read from the system.

## Ranked matches: points-budget squads (N7) on the full FIVB format, at full speed.
const RANKED_RULES := {"budget": 1800.0, "squad_min": 12, "squad_max": 12, "format": "fivb", "speed": "full",
	"clear_injuries": true, "clear_form": true}
## Matchmaking: the rating gap accepted at once, how much it widens per second of waiting,
## and the most it ever reaches.
const START_WINDOW := 100.0
const WINDOW_PER_SECOND := 5.0
const MAX_WINDOW := 600.0
## The leaderboard shows players with at least this many rated games and a deviation
## under this.
const MIN_GAMES := 5
const MAX_LISTED_DEVIATION := 150.0

## account -> {"rating", "deviation", "volatility", "games", "wins"}
var players: Dictionary = {}
## Results waiting for the end of the period: [{"winner", "loser"}].
var period_results: Array = []
## Queue: account -> seconds when they joined.
var queue: Dictionary = {}
## How long a rating period is, in seconds (N8.1, a server setting: `--rating-period-days=` or
## `--rating-period-hours=`). 0, the default, means periods close only when `close_period()`
## is called, as before N8.1; otherwise `advance()` closes each period when its time is up.
var period_length: float = 0.0
## When the current period started, on the caller's clock; -1 until periods are timed.
var period_start: float = -1.0
## Longest and shortest period a server may set: an hour, so a period can hold a few games,
## and a year.
const MIN_PERIOD := 3600.0
const MAX_PERIOD := 365.0 * 24.0 * 3600.0

func player(account: String) -> Dictionary:
	if not players.has(account):
		var fresh := Glicko2.new_player()
		fresh["games"] = 0
		fresh["wins"] = 0
		players[account] = fresh
	return players[account]

## Records a ranked result for the current period. With `now`, any periods that have
## ended first close, so the result counts in the period it was played in.
func record(winner: String, loser: String, now: float = -1.0) -> void:
	if now >= 0.0:
		advance(now)
	player(winner)
	player(loser)
	period_results.append({"winner": winner, "loser": loser})

## Rates everyone from the period's results (against their opponents' ratings at the start
## of the period, as Glicko-2 asks); players who didn't play grow more uncertain.
func close_period() -> void:
	var games := {}
	for account in players:
		games[account] = []
	for result in period_results:
		var winner: Dictionary = players[result["winner"]]
		var loser: Dictionary = players[result["loser"]]
		games[result["winner"]].append({"rating": loser["rating"], "deviation": loser["deviation"], "score": 1.0})
		games[result["loser"]].append({"rating": winner["rating"], "deviation": winner["deviation"], "score": 0.0})
	var updated := {}
	for account in players:
		updated[account] = Glicko2.update(players[account], games[account])
	for account in players:
		var entry: Dictionary = players[account]
		var wins := 0
		for game in games[account]:
			wins += int(float(game["score"]) > 0.5)
		entry.merge(updated[account], true)
		entry["games"] = int(entry["games"]) + (games[account] as Array).size()
		entry["wins"] = int(entry["wins"]) + wins
	period_results.clear()

## Times periods of `seconds` from now on (or, if periods are already timed, from the current
## period's start, so a shorter length can end it at once). 0 goes back to closing them by hand.
## Returns "" or why the length was refused (the ladder is unchanged then).
func set_period_length(seconds: float, now: float) -> String:
	var error := period_length_error(seconds)
	if error != "":
		return error
	period_length = seconds
	if seconds == 0.0:
		period_start = -1.0
	elif period_start < 0.0:
		period_start = now
	return ""

## "" if a period of `seconds` is allowed (0, or MIN_PERIOD to MAX_PERIOD), else why not.
static func period_length_error(seconds: float) -> String:
	if is_nan(seconds) or (seconds != 0.0 and (seconds < MIN_PERIOD or seconds > MAX_PERIOD)):
		return "a rating period must be between 1 hour and 365 days"
	return ""

## Closes every period that has ended by `now`, one at a time (so a quiet stretch of several
## periods makes idle players that much less sure). Returns how many closed. Does nothing while
## periods are closed by hand. A clock that went backwards (a restarted server whose clock
## starts again) restarts the current period at `now` rather than closing anything.
func advance(now: float) -> int:
	if period_length <= 0.0:
		return 0
	if period_start < 0.0 or now < period_start:
		period_start = now
		return 0
	var closed := 0
	while now >= period_start + period_length:
		close_period()
		period_start += period_length
		closed += 1
	return closed

func join_queue(account: String, now: float) -> void:
	player(account)
	if not queue.has(account):
		queue[account] = now

func leave_queue(account: String) -> void:
	queue.erase(account)

## Pairs from the queue, longest waiting first, each with the closest-rated opponent inside
## both players' windows; `blocked` is a Callable(a, b) -> bool (AccountStore.blocked_between).
## Paired players leave the queue. Returns [[a, b], …].
func match_players(now: float, blocked: Callable = Callable()) -> Array:
	var waiting: Array = queue.keys()
	waiting.sort_custom(func(a: String, b: String) -> bool:
		return float(queue[a]) < float(queue[b]) or (float(queue[a]) == float(queue[b]) and a < b))
	var pairs: Array = []
	var taken := {}
	for account in waiting:
		if taken.has(account):
			continue
		var best := ""
		var best_gap := INF
		for other in waiting:
			if other == account or taken.has(other):
				continue
			if blocked.is_valid() and bool(blocked.call(account, other)):
				continue
			var gap := absf(float(players[account]["rating"]) - float(players[other]["rating"]))
			if gap <= minf(window(account, now), window(other, now)) and gap < best_gap:
				best = other
				best_gap = gap
		if best != "":
			taken[account] = true
			taken[best] = true
			pairs.append([account, best])
	for pair in pairs:
		queue.erase(pair[0])
		queue.erase(pair[1])
	return pairs

func window(account: String, now: float) -> float:
	return minf(START_WINDOW + WINDOW_PER_SECOND * maxf(now - float(queue.get(account, now)), 0.0), MAX_WINDOW)

## Established players by rating: [{"account", "rating", "deviation", "games", "wins"}].
func leaderboard(limit: int = 100) -> Array:
	var rows: Array = []
	for account in players:
		var entry: Dictionary = players[account]
		if int(entry["games"]) >= MIN_GAMES and float(entry["deviation"]) <= MAX_LISTED_DEVIATION:
			rows.append({"account": account, "rating": entry["rating"], "deviation": entry["deviation"],
				"games": entry["games"], "wins": entry["wins"]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["rating"]) > float(b["rating"]) or (float(a["rating"]) == float(b["rating"]) and str(a["account"]) < str(b["account"])))
	return rows.slice(0, limit)

func to_dict() -> Dictionary:
	return {"players": players.duplicate(true), "period_results": period_results.duplicate(true), "queue": queue.duplicate(),
		"period_length": period_length, "period_start": period_start}

static func from_dict(data: Dictionary) -> RankedLadder:
	var ladder := RankedLadder.new()
	ladder.players = (data.get("players", {}) as Dictionary).duplicate(true)
	# JSON (ServerStore, N8.2) reads every number back as a float; counts stay whole.
	for account in ladder.players:
		for count in ["games", "wins"]:
			ladder.players[account][count] = int(ladder.players[account].get(count, 0))
	ladder.period_results = (data.get("period_results", []) as Array).duplicate(true)
	ladder.queue = (data.get("queue", {}) as Dictionary).duplicate()
	ladder.period_length = float(data.get("period_length", 0.0))
	ladder.period_start = float(data.get("period_start", -1.0))
	return ladder
