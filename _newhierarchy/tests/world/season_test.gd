extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C3: a domestic season for every nation of a small world: tables, league and cup
## champions, and promotion and relegation.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_season_for_every_nation", "test_promotion_and_relegation_move_clubs", "test_seasons_are_repeatable"]

## Each test builds its own world or matches, so the runner may run them in parallel.
const PARALLEL_TESTS := true

const NATIONS: Array[String] = ["USA", "VAT", "NZL"]

func test_a_season_for_every_nation() -> void:
	var world := _world(5)
	var runner := SeasonRunner.new()
	var outcomes := runner.run(world, SeasonRunner.quick_play(world, 1))
	check_eq(outcomes.size(), NATIONS.size(), "every nation plays")
	for nation_id in NATIONS:
		var outcome: Dictionary = outcomes[nation_id]
		check_eq(outcome["leagues"].size(), world.leagues_by_nation[nation_id].size(), "%s: every tier" % nation_id)
		for league in outcome["leagues"]:
			check(not str(league["champion"]).is_empty(), "%s has a champion" % league["league"])
			var played := 0
			for row in league["table"]:
				played += int(row["played"])
			check(played > 0, "%s's table filled" % league["league"])
		check(not str(outcome["cup"]["champion"]).is_empty(), "%s has a cup winner" % nation_id)

func test_promotion_and_relegation_move_clubs() -> void:
	var world := _world(6)
	var usa: Array = world.leagues_by_nation["USA"]
	check(usa.size() >= 2, "the USA has a pyramid")
	var sizes_before: Array = usa.map(func(league: LeagueData) -> int: return league.clubs.size())
	var outcomes := SeasonRunner.new().run(world, SeasonRunner.quick_play(world, 2))
	var outcome: Dictionary = outcomes["USA"]
	check(outcome["promoted"].size() > 0 and outcome["relegated"].size() == outcome["promoted"].size(), "clubs swap tiers")
	check_eq(usa.map(func(league: LeagueData) -> int: return league.clubs.size()), sizes_before, "tier sizes kept")
	for tier in range(usa.size()):
		for club in usa[tier].clubs:
			check_eq(club.tier, tier, "%s is in its new tier" % club.name)
	var top_table: Array = outcome["leagues"][0]["table"]
	check(outcome["relegated"].has(top_table.back()["team"]), "the last-placed top-tier club is relegated")

func test_seasons_are_repeatable() -> void:
	var world := _world(7)
	var outcome: Dictionary = SeasonRunner.new().run(world, SeasonRunner.quick_play(world, 3), ["USA"])["USA"]
	var champion: String = outcome["leagues"][0]["champion"]
	check(not champion.is_empty(), "a champion")
	check_eq(SeasonRunner.new().run(_world(7), SeasonRunner.quick_play(_world(7), 3), ["USA"])["USA"]["leagues"][0]["champion"], champion,
		"the same seeds give the same season")

func _world(seed_value: int) -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids = NATIONS
	world.generation_settings.scale = 0.4
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	SimulationDirector.new().generate_game_world(world, rng)
	return world
