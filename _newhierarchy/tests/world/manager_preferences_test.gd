extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E5 (decision 59): managers' preferences show in their squads. Youth-minded managers start
## more young players and, over year ends, keep and sign younger squads with more growth
## room than star-minded ones (tools/world/manager_preferences.gd, on a smaller world).

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_youth_minded_clubs_end_up_younger"]

const Tool := preload("res://_newhierarchy/tools/world/manager_preferences.gd")

func test_youth_minded_clubs_end_up_younger() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.scale = 0.3
	world.generation_settings.nation_ids.assign(["ITA", "BRA", "POL", "TUR", "JPN", "USA", "FRA", "ARG", "IRI", "CHN"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	SimulationDirector.new().generate_game_world(world, rng)
	var groups := Tool.split_by_preference(world)
	var at_start_youth := Tool.measure(groups["youth"], 2026)
	var at_start_stars := Tool.measure(groups["stars"], 2026)
	check(float(at_start_youth["young_starters"]) > float(at_start_stars["young_starters"]),
		"youth-minded managers start more young players at once (%.2f vs %.2f)" % [at_start_youth["young_starters"], at_start_stars["young_starters"]])
	for year in range(2026, 2029):
		Tool.play_year_end(world, year, rng)
	var youth := Tool.measure(groups["youth"], 2029)
	var stars := Tool.measure(groups["stars"], 2029)
	check(float(youth["age"]) < float(stars["age"]), "younger squads after three year ends (%.1f vs %.1f)" % [youth["age"], stars["age"]])
	check(float(youth["growth"]) > float(stars["growth"]), "with more growth room (%.1f vs %.1f)" % [youth["growth"], stars["growth"]])
	check(float(youth["young_starters"]) > float(stars["young_starters"]), "and more young starters (%.2f vs %.2f)" % [youth["young_starters"], stars["young_starters"]])
