class_name SeasonSchedule
extends RefCounted

## Puts a domestic season on the calendar (C3 with C1). The season's matches are played
## ahead with SeasonRunner (each has its own seed, so the result is the same whenever it is
## worked out) and *revealed* on their day, as docs/technical-notes.md §1 plans for background
## simulation. A match of a human manager's club is a stop event, so "continue" (G2) halts
## on its day. LiveSeason plays the season day by day on the same dates.
##
## The dates follow the Italian SuperLega (2025/26; user, 2026-12-03: real-world data):
## - **League:** rounds on Sundays from the third Sunday of October, with a midweek round on a
##   Wednesday whenever the rounds left wouldn't otherwise fit before the end of February.
##   The play-offs start the second Sunday after the last round, with a game every three or
##   four days (Sundays and Wednesdays), as SuperLega's best-of-five series do (March to May).
## - **Cup:** early rounds on Wednesdays every three weeks from November; the last four
##   meet at a Final Four weekend, the first weekend of February (semi-finals on Saturday,
##   the final on Sunday), like the Coppa Italia.
## The league keeps off the cup's days: its early-round Wednesdays, the Wednesday before the
## Final Four (where a late early round can land) and the Final Four weekend itself (C3.1).
## CalendarClashes checks these dates against the club and international calendars.

const LEAGUE_START := Vector2i(10, 15)      # month, day: the first Sunday on or after
const LEAGUE_WEEKDAY := 6                   # Sunday (GameDate.weekday)
const MIDWEEK_WEEKDAY := 2                  # Wednesday
const REGULAR_SEASON_END := Vector2i(3, 1)  # the regular season is over before this day
const PLAYOFF_BREAK := 10                   # days at least from the last round to the play-offs
const PLAYOFF_GAP := 3                      # days at least between play-off games
const CUP_START := Vector2i(11, 1)
const CUP_WEEKDAY := 2                      # Wednesday
const CUP_DAYS_BETWEEN := 21
const CUP_FINALS := Vector2i(2, 1)          # the Final Four: the first Saturday on or after
const CUP_FINALS_WEEKDAY := 5               # Saturday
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
			count += _schedule_results(calendar, id, date_results(league_outcome["results"], "league", year), human_clubs)
		if outcome.has("cup"):
			var cup_id := "%s-CUP" % nation_id
			count += _schedule_results(calendar, cup_id, date_results(outcome["cup"]["results"], "cup", year), human_clubs)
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
## (a stage's rounds, a series' games, the bronze match with the final), on the dates of a
## `kind` ("league" or "cup") of the season starting in `year`.
static func date_results(results: Array, kind: String, year: int, paused: Array = []) -> Array:
	# `paused`: days the competition plays no round (league: skip_pauses; cup: skip_cup_pauses).
	var slots: Array = []
	var slot_of := {}
	for result in results:
		var key := slot_key(result)
		if not slot_of.has(key):
			slot_of[key] = slots.size()
			slots.append(result)
	var regular_total := slots.filter(func(r: Dictionary) -> bool: return int(r.get("stage", 0)) == 0).size()
	var total_rounds := 0
	for result in slots:
		total_rounds = maxi(total_rounds, round_number(result))
	var days: Array[int] = []
	var last_day := -1
	var last_stage := -1
	var regular_played := 0
	for result in slots:
		var stage := int(result.get("stage", 0))
		var day: int
		if kind == "cup":
			day = skip_cup_pauses(cup_slot_day(year, round_number(result), total_rounds), paused)
		else:
			day = league_slot_day(year, stage, last_day, last_stage, regular_total - regular_played)
			day = skip_pauses(day, paused, year, stage, regular_total - regular_played)
		if stage == 0:
			regular_played += 1
		days.append(day)
		last_day = day
		last_stage = stage
	var dated: Array = []
	for result in results:
		var copy: Dictionary = (result as Dictionary).duplicate(true)
		copy["day"] = days[int(slot_of[slot_key(result)])]
		dated.append(copy)
	return dated

## The day of a league's next round slot: `stage` 0 is the regular season, with
## `regular_left` rounds still to play (this one included); later stages are the play-offs.
## `last_day` and `last_stage` are the previous slot's (-1 for none).
static func league_slot_day(year: int, stage: int, last_day: int, last_stage: int, regular_left: int = 0) -> int:
	if stage == 0:
		if last_day < 0:
			return first_weekday_on_or_after(GameDate.from_ymd(year, LEAGUE_START.x, LEAGUE_START.y), LEAGUE_WEEKDAY)
		var sunday := first_weekday_on_or_after(last_day + 1, LEAGUE_WEEKDAY)
		while is_cup_finals_weekend(year, sunday):
			sunday += 7
		var deadline := GameDate.from_ymd(year + 1, REGULAR_SEASON_END.x, REGULAR_SEASON_END.y) - 1
		var sundays_left := 0 if sunday > deadline else (deadline - sunday) / 7 + 1
		var finals_sunday := cup_finals_day(year) + 1
		if finals_sunday >= sunday and finals_sunday <= deadline:
			sundays_left -= 1
		if regular_left > sundays_left:
			var wednesday := first_weekday_on_or_after(last_day + PLAYOFF_GAP, MIDWEEK_WEEKDAY)
			while is_cup_midweek(year, wednesday) or wednesday == cup_finals_day(year) - 3:
				wednesday += 7
			if wednesday < sunday:
				return wednesday
		return sunday
	if last_day < 0:
		return first_weekday_on_or_after(GameDate.from_ymd(year + 1, REGULAR_SEASON_END.x, REGULAR_SEASON_END.y), LEAGUE_WEEKDAY)
	if last_stage == 0:
		var start := first_weekday_on_or_after(last_day + PLAYOFF_BREAK, LEAGUE_WEEKDAY)
		while is_cup_day(year, start):
			start += 7
		return start
	var day := last_day + PLAYOFF_GAP
	while true:
		day = mini(first_weekday_on_or_after(day, LEAGUE_WEEKDAY), first_weekday_on_or_after(day, MIDWEEK_WEEKDAY))
		if not is_cup_day(year, day):
			return day
		day += 1
	return day

## A league slot day moved past any of `paused` (first and last days, Vector2i) it falls in:
## the next slot after the pause (C3.2, decision 53: a nation with a club in the Club World
## Championship plays no league round during it). `stage` and `regular_left` as for
## league_slot_day().
static func skip_pauses(day: int, paused: Array, year: int, stage: int, regular_left: int = 0) -> int:
	var moved := true
	while moved:
		moved = false
		for span in paused:
			var pause := span as Vector2i
			if day >= pause.x and day <= pause.y:
				day = league_slot_day(year, stage, pause.y, stage, regular_left)
				moved = true
	return day

## A cup round's day moved past any of `paused` it falls in, to the first cup weekday after
## (decision 57: the Club World Championship). Later rounds keep their own dates, which are
## three weeks apart, so the round still comes before the next.
static func skip_cup_pauses(day: int, paused: Array) -> int:
	for span in paused:
		var pause := span as Vector2i
		if day >= pause.x and day <= pause.y:
			day = first_weekday_on_or_after(pause.y + 1, CUP_WEEKDAY)
	return day

## Whether the cup may be playing on `day`, so the league keeps off it: an early-round
## Wednesday, the Wednesday before the Final Four, or the Final Four weekend.
static func is_cup_day(year: int, day: int) -> bool:
	return is_cup_midweek(year, day) or day == cup_finals_day(year) - 3 or is_cup_finals_weekend(year, day)

## The day of a cup round (1 first) of `total_rounds`: Wednesdays three weeks apart, then
## the Final Four weekend for the semi-finals (Saturday) and the final (Sunday).
static func cup_slot_day(year: int, round: int, total_rounds: int) -> int:
	var finals := cup_finals_day(year)
	if round >= total_rounds:
		return finals + 1
	if round == total_rounds - 1:
		return finals
	return mini(_cup_first_day(year) + (round - 1) * CUP_DAYS_BETWEEN, finals - 3)

## The Saturday of the cup's Final Four weekend in the season starting in `year`.
static func cup_finals_day(year: int) -> int:
	return first_weekday_on_or_after(GameDate.from_ymd(year + 1, CUP_FINALS.x, CUP_FINALS.y), CUP_FINALS_WEEKDAY)

## Whether `day` is the Saturday or Sunday of the cup's Final Four weekend.
static func is_cup_finals_weekend(year: int, day: int) -> bool:
	var finals := cup_finals_day(year)
	return day == finals or day == finals + 1

## Whether `day` is one of the cup's early-round Wednesdays (the league keeps off them).
## The cadence stops at the Final Four: the cup has no early rounds after it.
static func is_cup_midweek(year: int, day: int) -> bool:
	var first := _cup_first_day(year)
	return day >= first and day < cup_finals_day(year) - 3 and (day - first) % CUP_DAYS_BETWEEN == 0

static func _cup_first_day(year: int) -> int:
	return first_weekday_on_or_after(GameDate.from_ymd(year, CUP_START.x, CUP_START.y), CUP_WEEKDAY)

## A result's round number within its stage (its "round N"), 1 when it has none.
static func round_number(result: Dictionary) -> int:
	var parts := str(result.get("round", "")).split(" ")
	var index := parts.find("round")
	if index >= 0 and index + 1 < parts.size() and parts[index + 1].is_valid_int():
		return int(parts[index + 1])
	return 1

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

func _schedule_results(calendar: Calendar, competition_id: String, dated: Array, human_clubs: Array) -> int:
	revealed[competition_id] = []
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
