extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M11: the quick match model, and the play policy that keeps full detail for human
## managers' leagues only.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_the_policy_details_only_the_human_league"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_scores_follow_the_rules() -> void:
	var a := _team(1, 25.0)
	var b := _team(2, 25.0)
	for seed_value in range(20):
		var sets := QuickMatchModel.play(a, b, RulesProfile.new(), seed_value)
		var won := [0, 0]
		for i in range(sets.size()):
			var score: Vector2i = sets[i]
			var target := 15 if i == 4 else 25
			check(maxi(score.x, score.y) >= target and absi(score.x - score.y) >= 2, "set %d is won properly: %s" % [i + 1, score])
			won[0 if score.x > score.y else 1] += 1
		check(maxi(won[0], won[1]) == 3 and mini(won[0], won[1]) < 3, "best of five")
	var short := RulesProfile.new()
	short.sets_to_win = 2
	check(QuickMatchModel.play(a, b, short, 3).size() <= 3, "best of three")

func test_deterministic_and_stronger_wins_more() -> void:
	var strong := _team(3, 34.0)
	var weak := _team(4, 18.0)
	check_eq(QuickMatchModel.play(strong, weak, RulesProfile.new(), 9), QuickMatchModel.play(strong, weak, RulesProfile.new(), 9), "same seed, same match")
	var wins := 0
	for seed_value in range(40):
		var sets := QuickMatchModel.play(strong, weak, RulesProfile.new(), seed_value)
		if sets.filter(func(s: Vector2i) -> bool: return s.x > s.y).size() == 3:
			wins += 1
	check(wins >= 30, "the much stronger team wins most matches (%d of 40)" % wins)
	var started := Time.get_ticks_msec()
	for seed_value in range(20):
		QuickMatchModel.play(strong, weak, RulesProfile.new(), seed_value)
	check(Time.get_ticks_msec() - started < 2000, "fast: 20 matches in under 2 s")

func test_the_policy_details_only_the_human_league() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT", "ANT"])
	world.generation_settings.scale = 0.3
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	SimulationDirector.new().generate_game_world(world, rng)
	var human_club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	human_club.team.is_human = true
	var policy := SeasonRunner.policy_play(world, 4)
	var quick := SeasonRunner.quick_play(world, 4)
	var detailed := SeasonRunner.detailed_play(world, 4)
	var vat: Array = world.leagues_by_nation["VAT"][0].clubs
	var ant: Array = world.leagues_by_nation["ANT"][0].clubs
	check_eq(policy.call(vat[0].id, vat[1].id, "k1"), detailed.call(vat[0].id, vat[1].id, "k1"), "the human's league plays in detail")
	check_eq(policy.call(ant[0].id, ant[1].id, "k2"), quick.call(ant[0].id, ant[1].id, "k2"), "other leagues are quick")
	check_eq(policy.call(human_club.id, ant[0].id, "k3"), detailed.call(human_club.id, ant[0].id, "k3"), "the human's own cup matches in detail")

func _team(seed_value: int, mean_skill: float) -> TeamData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team := TeamData.new()
	team.team_name = "T%d" % seed_value
	team.match_players.assign(AthleteGenerator.generate_for_nation(rng, "", 12, mean_skill, 4.0, NAMES, NAMES))
	team.select_starting_lineup()
	return team
