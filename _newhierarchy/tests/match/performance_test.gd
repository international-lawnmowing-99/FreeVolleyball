extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P2: background matches (no replay detail) play exactly like watched ones, and games
## played in parallel give the same results as played one after another.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_background_matches_play_the_same"]

## Each test builds its own world or matches, so the runner may run them in parallel.
const PARALLEL_TESTS := true

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_background_matches_play_the_same() -> void:
	var watched := _sim(111, true)
	var background := _sim(111, false)
	for sim in [watched, background]:
		for _i in range(70):
			sim.play_point()
	check_eq(var_to_str(background.score.serialise()), var_to_str(watched.score.serialise()), "same score")
	check_eq(var_to_str(background.build_match_result().team("a").players.map(func(p: PlayerMatchStats) -> int: return p.kills)),
		var_to_str(watched.build_match_result().team("a").players.map(func(p: PlayerMatchStats) -> int: return p.kills)), "same stats")
	check(background.rally_replays.is_empty(), "no replay payloads kept")
	check(not watched.rally_replays.is_empty(), "a watched match keeps them")
	check_eq(background.timeline.of_type("point").size(), watched.timeline.of_type("point").size(), "both keep a timeline")

func test_parallel_games_match_sequential_ones() -> void:
	var teams := {}
	for i in range(3):
		var team := TeamData.new()
		team.team_name = "Club %d" % i
		var rng := RandomNumberGenerator.new()
		rng.seed = 300 + i
		team.populate_squad(rng, NAMES, NAMES)
		teams["c%d" % i] = team
	var rules := RulesProfile.new()
	rules.sets_to_win = 1
	var format := CompetitionFormat.league(false, 0)
	format.rules_profile = rules
	var play := CompetitionRunner.simulated_play(teams, rules, 5)
	CompetitionRunner.parallel_round_robins = false
	var sequential := CompetitionRunner.run(format, teams.keys(), play)
	CompetitionRunner.parallel_round_robins = true
	var parallel := CompetitionRunner.run(format, teams.keys(), play)
	CompetitionRunner.parallel_round_robins = false
	check_eq(var_to_str(parallel["results"]), var_to_str(sequential["results"]), "same results in the same order")

func _sim(seed_value: int, detail: bool) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(a, b, seed_value)
	sim.record_detail = detail
	return sim
