class_name SeasonSchedule
extends RefCounted

## Puts a domestic season on the calendar (C3 with C1). The season's matches are played
## ahead with SeasonRunner (each has its own seed, so the result is the same whenever it is
## worked out) and *revealed* on their day, as ROADMAP 8.1 plans for background
## simulation: league rounds on Saturdays from the first Saturday of October, cup rounds on
## Wednesdays every three weeks from mid-October. Advancing the calendar reveals each day's
## results; `table()` gives a league's table so far. A match of a human manager's club is
## a stop event, so "continue" (G2) halts on its day.
##
## The dates are placeholders until the user settles a season's shape. Not yet: playing a
## human club's match on its day rather than ahead (needs the match-day flow, G5), and
## clash checks with the international and club calendars.

const LEAGUE_START := Vector2i(10, 1)       # month, day: from the first Saturday on or after
const LEAGUE_WEEKDAY := 5                   # Saturday (GameDate.weekday)
const LEAGUE_DAYS_BETWEEN := 7
const CUP_START := Vector2i(10, 15)
const CUP_WEEKDAY := 2                      # Wednesday
const CUP_DAYS_BETWEEN := 21
const EVENT_KIND := "match_result"

## competition id -> results revealed so far, in date order.
var revealed: Dictionary = {}
## competition id -> {"teams": [...], "format": CompetitionFormat} for tables.
var competitions: Dictionary = {}
var _listening: Calendar = null

## Schedules `outcomes` (SeasonRunner.run's) for the season starting in `year` on
## `calendar`, and listens for the results. `human_clubs` (ids) make stop events. Returns
## how many matches were scheduled.
func schedule(calendar: Calendar, world: SimulationWorldState, outcomes: Dictionary, year: int,
		human_clubs: Array = []) -> int:
	if _listening != calendar:
		calendar.on(EVENT_KIND, _on_result)
		_listening = calendar
	var league_day := first_weekday_on_or_after(GameDate.from_ymd(year, LEAGUE_START.x, LEAGUE_START.y), LEAGUE_WEEKDAY)
	var cup_day := first_weekday_on_or_after(GameDate.from_ymd(year, CUP_START.x, CUP_START.y), CUP_WEEKDAY)
	var count := 0
	var nation_ids: Array = outcomes.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		var outcome: Dictionary = outcomes[nation_id]
		var leagues: Array = world.leagues_by_nation.get(nation_id, [])
		for league_outcome in outcome.get("leagues", []):
			var id := str(league_outcome["league"])
			var format: CompetitionFormat = null
			var teams: Array = league_outcome.get("ranking", [])
			for league in leagues:
				if league.id == id:
					format = league.format
			competitions[id] = {"teams": teams, "format": format}
			count += _schedule_results(calendar, id, league_outcome["results"], league_day, LEAGUE_DAYS_BETWEEN, human_clubs)
		if outcome.has("cup"):
			var cup_id := "%s-CUP" % nation_id
			count += _schedule_results(calendar, cup_id, outcome["cup"]["results"], cup_day, CUP_DAYS_BETWEEN, human_clubs)
	return count

## A league's table from the results revealed so far (regular season only).
func table(competition_id: String) -> Array:
	var entry: Dictionary = competitions.get(competition_id, {})
	if entry.is_empty() or entry["format"] == null:
		return []
	var format: CompetitionFormat = entry["format"]
	var regular: Array = (revealed.get(competition_id, []) as Array).filter(func(r: Dictionary) -> bool: return int(r.get("stage", 0)) == 0)
	return Standings.compute(entry["teams"], regular, format.points_rule, format.tiebreakers)

## Gives each result a match day: one per round slot, in the order the runner played them
## (a stage's rounds, a series' games, the bronze match with the final).
static func date_results(results: Array, first_day: int, days_between: int) -> Array:
	var slots := {}
	var dated: Array = []
	for result in results:
		var key := slot_key(result)
		if not slots.has(key):
			slots[key] = slots.size()
		var copy: Dictionary = (result as Dictionary).duplicate(true)
		copy["day"] = first_day + int(slots[key]) * days_between
		dated.append(copy)
	return dated

## Which round slot a result belongs to: its stage and round, and for a series its game.
## Pools share their round numbers; the third-place match goes with the final.
static func slot_key(result: Dictionary) -> String:
	var label := str(result.get("round", ""))
	var stage := int(result.get("stage", 0))
	if label == "third place":
		return "%d|final" % stage
	var parts := label.split(" ")
	var round_index := parts.find("round")
	var game_index := parts.find("game")
	var round_number := parts[round_index + 1] if round_index >= 0 and round_index + 1 < parts.size() else label
	var game := parts[game_index + 1] if game_index >= 0 and game_index + 1 < parts.size() else "1"
	return "%d|%s|%s" % [stage, round_number, game]

static func first_weekday_on_or_after(day: int, weekday: int) -> int:
	return day + posmod(weekday - GameDate.weekday(day), 7)

func _schedule_results(calendar: Calendar, competition_id: String, results: Array, first_day: int,
		days_between: int, human_clubs: Array) -> int:
	revealed[competition_id] = []
	var dated := date_results(results, first_day, days_between)
	# The final is played as the last slot; a third-place match shares it.
	for result in dated:
		var stop := human_clubs.has(result["home"]) or human_clubs.has(result["away"])
		var data: Dictionary = result.duplicate(true)
		data["competition"] = competition_id
		calendar.schedule(int(result["day"]), EVENT_KIND, data, [Calendar.FLAG_MATCHES], stop)
	return dated.size()

func _on_result(event: Dictionary, _calendar: Calendar) -> void:
	var data: Dictionary = event["data"]
	var id := str(data["competition"])
	if not revealed.has(id):
		revealed[id] = []
	revealed[id].append(data)
