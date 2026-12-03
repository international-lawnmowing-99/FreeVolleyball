extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C3 on the calendar: a domestic season's matches get dates (SuperLega's shape: league
## Sundays with the odd Wednesday, cup Wednesdays and a Final Four weekend) and are revealed
## as the calendar advances; a human club's matches stop it.

var _world: SimulationWorldState
var _outcomes: Dictionary

func before_each() -> void:
	if _world != null:
		return
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	SimulationDirector.new().generate_game_world(_world, rng)
	_outcomes = SeasonRunner.new().run(_world, SeasonRunner.quick_play(_world, 52)).duplicate(true)

func test_matches_get_dates_in_order() -> void:
	var calendar := Calendar.new(GameDate.from_ymd(2026, 7, 1))
	var schedule := SeasonSchedule.new()
	var count := schedule.schedule(calendar, _world, _outcomes, 2026)
	var expected := 0
	for nation_id in _outcomes:
		for league in _outcomes[nation_id]["leagues"]:
			expected += (league["results"] as Array).size()
		expected += (_outcomes[nation_id]["cup"]["results"] as Array).size()
	check_eq(count, expected, "every match of the season is on the calendar")
	var league_id: String = _outcomes["ITA"]["leagues"][0]["league"]
	var last_day := 0
	var regular_last := 0
	var playoff_first := 0
	var cup_days := {}
	var day := calendar.today
	while calendar.pending_count() > 0 and day < calendar.today + 400:
		for event in calendar.events_on(day):
			var data: Dictionary = event["data"]
			if str(data["competition"]) == league_id:
				check(day >= last_day, "in the order they were played")
				last_day = day
				check(GameDate.weekday(day) in [SeasonSchedule.LEAGUE_WEEKDAY, SeasonSchedule.MIDWEEK_WEEKDAY],
					"league matches on Sundays and Wednesdays")
				if int(data.get("stage", 0)) == 0:
					regular_last = day
				elif playoff_first == 0:
					playoff_first = day
			elif str(data["competition"]).ends_with("-CUP"):
				cup_days[GameDate.weekday(day)] = true
		day += 1
	var start := GameDate.to_ymd(SeasonSchedule.league_slot_day(2026, 0, -1, -1))
	check_eq(start, {"year": 2026, "month": 10, "day": 18}, "the season opens on the third Sunday of October")
	check(regular_last < GameDate.from_ymd(2027, 3, 1), "the regular season is over by March (%s)" % str(GameDate.to_ymd(regular_last)))
	if playoff_first > 0:
		check(playoff_first >= regular_last + SeasonSchedule.PLAYOFF_BREAK, "then a break before the play-offs")
	# The play-offs on their own: a break after the last round, then Sundays and Wednesdays.
	var last_round := GameDate.from_ymd(2027, 2, 21)
	var first_game := SeasonSchedule.league_slot_day(2026, 1, last_round, 0)
	check(first_game >= last_round + SeasonSchedule.PLAYOFF_BREAK and GameDate.weekday(first_game) == SeasonSchedule.LEAGUE_WEEKDAY,
		"the play-offs start on a Sunday after a break")
	var second_game := SeasonSchedule.league_slot_day(2026, 1, first_game, 1)
	check_eq(second_game - first_game, 3, "and the next game is the Wednesday after")
	check(last_day < GameDate.from_ymd(2027, 6, 1), "which finish in May at the latest (%s)" % str(GameDate.to_ymd(last_day)))
	for weekday in cup_days:
		check(weekday in [SeasonSchedule.CUP_WEEKDAY, SeasonSchedule.CUP_FINALS_WEEKDAY, SeasonSchedule.LEAGUE_WEEKDAY],
			"cup rounds on Wednesdays and the Final Four weekend")
	var finals := SeasonSchedule.cup_slot_day(2026, 4, 4)
	check_eq(GameDate.to_ymd(finals), {"year": 2027, "month": 2, "day": 7}, "the cup final on the first Sunday of February")
	check_eq(SeasonSchedule.cup_slot_day(2026, 3, 4), finals - 1, "the semi-finals the day before")

func test_results_are_revealed_day_by_day() -> void:
	var calendar := Calendar.new(GameDate.from_ymd(2026, 7, 1))
	var schedule := SeasonSchedule.new()
	var human: String = _outcomes["ITA"]["leagues"][0]["ranking"][0]
	schedule.schedule(calendar, _world, _outcomes, 2026, [human])
	var league_id: String = _outcomes["ITA"]["leagues"][0]["league"]
	check(schedule.table(league_id).all(func(row: Dictionary) -> bool: return int(row.get("played", 0)) == 0), "nothing played before the season")
	var days := calendar.advance_until_stop(400)
	var stopped: Dictionary = days.back()
	check(bool(stopped["stop"]), "the calendar stops on a human club's match day")
	check(stopped["events"].any(func(e: Dictionary) -> bool: return e["data"]["home"] == human or e["data"]["away"] == human),
		"with their match")
	var partway := (schedule.revealed[league_id] as Array).size()
	check(partway > 0 and partway < (_outcomes["ITA"]["leagues"][0]["results"] as Array).size(), "part of the league is revealed (%d)" % partway)
	while calendar.pending_count() > 0:
		calendar.advance_until_stop(400)
	check_eq((schedule.revealed[league_id] as Array).size(), (_outcomes["ITA"]["leagues"][0]["results"] as Array).size(), "all of it by the end")
	var final_table := schedule.table(league_id)
	check_eq(str(final_table[0]["team"]), str(_outcomes["ITA"]["leagues"][0]["table"][0]["team"]), "the same table as the season's")
