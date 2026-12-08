extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C6: the Elo-style national ranking.

func test_expected_results() -> void:
	var even := WorldRanking.result_probabilities(0.0)
	var total := 0.0
	for p in even:
		total += p
	check(absf(total - 1.0) < 1e-6, "probabilities sum to one")
	check(absf(WorldRanking.expected_result(0.0)) < 1e-6, "level teams expect nothing")
	check(absf(even[0] - even[5]) < 1e-6, "3-0 as likely as 0-3 when level")
	check(WorldRanking.expected_result(200.0) > 0.5, "a team 200 points better expects to win")
	check(absf(WorldRanking.expected_result(-150.0) + WorldRanking.expected_result(150.0)) < 1e-6, "symmetric")
	check(WorldRanking.expected_result(1000.0) < 2.0, "never more than a 3-0")

func test_updates_are_zero_sum_and_reward_upsets() -> void:
	var ranking := WorldRanking.new()
	ranking.points = {"strong": 400.0, "weak": 100.0}
	var expected_win := ranking.apply(_result("strong", "weak", 3, 0), "nations_league")
	check(expected_win > 0.0 and expected_win < 5.0, "the favourite gains a little (%.2f)" % expected_win)
	check(absf(ranking.points_of("strong") + ranking.points_of("weak") - 500.0) < 1e-6, "zero-sum")
	var upset := ranking.apply(_result("weak", "strong", 3, 0), "nations_league")
	check(upset > 3.0 * expected_win, "an upset moves more (%.2f)" % upset)
	var heavy := WorldRanking.new()
	heavy.points = {"strong": 400.0, "weak": 100.0}
	var light := WorldRanking.new()
	light.points = {"strong": 400.0, "weak": 100.0}
	check(absf(heavy.apply(_result("weak", "strong", 3, 1), "olympics")) > absf(light.apply(_result("weak", "strong", 3, 1), "friendly")),
		"the Olympics weigh more than a friendly (which counts nothing)")
	check_eq(ranking.apply({"home": "a", "away": "b", "sets": [Vector2i(25, 20)]}), 0.0, "an unfinished result changes nothing")

func test_a_winner_never_loses_points() -> void:
	# C6.1: a heavy favourite expects more than a 3-2, so the formula alone would take points
	# off it for winning 3-2; the FIVB gives it the minimum instead.
	var ranking := WorldRanking.new()
	ranking.points = {"strong": 1000.0, "weak": 0.0}
	check(WorldRanking.expected_result(1000.0) > 1.0, "the favourite expects better than a 3-2")
	check_eq(ranking.apply(_result("strong", "weak", 3, 2), "olympics"), WorldRanking.MIN_CHANGE, "it still gains 0.01")
	check(is_equal_approx(ranking.points_of("weak"), -WorldRanking.MIN_CHANGE), "and the loser loses 0.01")
	var away_win := ranking.apply(_result("weak", "strong", 2, 3), "olympics")
	check_eq(away_win, -WorldRanking.MIN_CHANGE, "the same when the favourite is the away team")

func test_weights_follow_the_2026_table() -> void:
	check_eq(WorldRanking.MATCH_WEIGHTS["world_championship"], 50.0, "World Championship 50")
	check_eq(WorldRanking.MATCH_WEIGHTS["continental_championship"], 40.0, "continental championships 40")
	check_eq(WorldRanking.MATCH_WEIGHTS["nations_league"], 40.0, "VNL 40")
	check_eq(WorldRanking.MATCH_WEIGHTS["olympics"], 50.0, "Olympics 50")
	# C6.2, decision 55: multi-sport games and friendlies don't count.
	var ranking := WorldRanking.new()
	ranking.points = {"a": 300.0, "b": 100.0}
	check_eq(ranking.apply(_result("b", "a", 3, 0), "multi_sport"), 0.0, "a multi-sport upset moves nothing")
	check_eq(ranking.apply(_result("b", "a", 3, 0), "friendly"), 0.0, "nor does a friendly")
	check_eq(ranking.points_of("a"), 300.0, "the points stay")

func test_ranking_settles_on_strength() -> void:
	var ranking := WorldRanking.new()
	var teams := ["T1", "T2", "T3", "T4"]
	for team in teams:
		ranking.points[team] = 0.0
	for _season in range(10):
		for round_pairs in Fixtures.round_robin(teams, true):
			for pair in round_pairs:
				var home_better: bool = teams.find(pair[0]) < teams.find(pair[1])
				ranking.apply(_result(pair[0], pair[1], 3 if home_better else 1, 1 if home_better else 3), "nations_league")
	check_eq(ranking.ranked(), teams, "the stronger teams rank higher")
	var copy := WorldRanking.from_dict(ranking.to_dict())
	check_eq(copy.ranked(), ranking.ranked(), "round trip")

func _result(home: String, away: String, home_sets: int, away_sets: int) -> Dictionary:
	var sets: Array = []
	for _i in range(home_sets):
		sets.append(Vector2i(25, 20))
	for _i in range(away_sets):
		sets.append(Vector2i(20, 25))
	return {"home": home, "away": away, "sets": sets}
