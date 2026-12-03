extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C3 day by day: a live season played on the calendar gives the same tables, champions
## and promotions as SeasonRunner played ahead, and matches use the teams as they are on
## their day.

func test_day_by_day_matches_the_season_played_ahead() -> void:
	var ahead_world := _world()
	var live_world := _world()
	var ahead := SeasonRunner.new().run(ahead_world, SeasonRunner.quick_play(ahead_world, 11)).duplicate(true)
	var calendar := Calendar.new(GameDate.from_ymd(2026, 7, 1))
	var season := LiveSeason.new()
	season.start(calendar, live_world, 2026, SeasonRunner.quick_play(live_world, 11))
	check(calendar.pending_count() < 40, "only the first round slots are scheduled (%d)" % calendar.pending_count())
	var guard := 0
	while calendar.pending_count() > 0 and guard < 400:
		calendar.advance_until_stop(400)
		guard += 1
	check(season.is_finished(), "everything is played by the calendar")
	var live := season.finish()
	for nation_id in ahead:
		check_eq(live[nation_id]["leagues"][0]["champion"], ahead[nation_id]["leagues"][0]["champion"], "%s: the same champion" % nation_id)
		check_eq(live[nation_id]["leagues"][0]["table"], ahead[nation_id]["leagues"][0]["table"], "%s: the same table" % nation_id)
		# The cup is drawn before the season (by last season's finish), not after the league
		# as SeasonRunner does, so its results may differ; it has a winner either way.
		check(str(live[nation_id]["cup"]["champion"]) != "", "%s: a cup winner" % nation_id)
		check_eq(live[nation_id]["promoted"], ahead[nation_id]["promoted"], "%s: the same promotions" % nation_id)
	var tiers_ahead := ahead_world.clubs.map(func(c: ClubData) -> int: return c.tier)
	var tiers_live := live_world.clubs.map(func(c: ClubData) -> int: return c.tier)
	check_eq(tiers_live, tiers_ahead, "and the clubs end up in the same tiers")

func test_a_match_uses_the_teams_on_its_day() -> void:
	var world := _world()
	var calendar := Calendar.new(GameDate.from_ymd(2026, 7, 1))
	var seen := []
	var play := func(home: String, away: String, _key: String) -> Array:
		seen.append(calendar.today)
		return [Vector2i(25, 20), Vector2i(25, 20), Vector2i(25, 20)]
	var season := LiveSeason.new()
	season.start(calendar, world, 2026, play)
	check(seen.is_empty(), "nothing is played at the start")
	calendar.advance_until_stop(120)
	check(not seen.is_empty() and seen.all(func(day: int) -> bool: return day >= GameDate.from_ymd(2026, 10, 1)),
		"matches are played on their days in the season")

func _world() -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT", "BRA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	SimulationDirector.new().generate_game_world(world, rng)
	return world
