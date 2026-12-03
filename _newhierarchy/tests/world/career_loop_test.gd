extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G2 (headless core): "continue" advances the career to the next stop, news arrives in the
## inbox, and a season's end plays the athletes' year and schedules the next season.

func test_continue_stops_on_match_days_and_the_season_end() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["ITA"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [human], 2026, 9)
	check_eq(str(loop.inbox[0]["kind"]), "season_start", "the season is announced")
	var news := loop.continue_to_next_stop()
	check(GameDate.to_ymd(loop.calendar.today - 1)["month"] >= 10, "the first stop is in the season, not before")
	check(news.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "with the human club's result in the news")
	var stops := 1
	while not loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "year_end") and stops < 200:
		loop.continue_to_next_stop()
		stops += 1
	check(stops > 3, "a stop for each of the club's match days (%d)" % stops)
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "champions"), "the champions are announced")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "club_competition"), "the club competitions are played in the winter")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "international"), "and the VNL in May")
	check(not loop.world.international_circuit.history.is_empty(), "into the world's history")
	check_eq(loop.season_year, 2027, "the next season is scheduled")
	check_eq(GameDate.to_ymd(loop.calendar.today - 1), {"year": 2027, "month": 6, "day": 30}, "on 30 June")
	var next := loop.continue_to_next_stop()
	check(next.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "and the next season plays on")
