extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C3 on the calendar: a domestic season's matches get dates (league Saturdays, cup
## Wednesdays) and are revealed as the calendar advances; a human club's matches stop it.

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
	var days := {}
	var day := calendar.today
	while calendar.pending_count() > 0 and day < calendar.today + 400:
		for event in calendar.events_on(day):
			var data: Dictionary = event["data"]
			if str(data["competition"]) == league_id:
				check(day >= last_day, "in the order they were played")
				last_day = day
				days[GameDate.weekday(day)] = true
			elif str(data["competition"]).ends_with("-CUP"):
				check_eq(GameDate.weekday(day), SeasonSchedule.CUP_WEEKDAY, "cup matches on Wednesdays")
		day += 1
	check_eq(days.keys(), [SeasonSchedule.LEAGUE_WEEKDAY], "league matches on Saturdays")
	check_eq(GameDate.to_ymd(SeasonSchedule.first_weekday_on_or_after(GameDate.from_ymd(2026, 10, 1), 5)), {"year": 2026, "month": 10, "day": 3},
		"the first Saturday of October 2026 is the 3rd")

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
