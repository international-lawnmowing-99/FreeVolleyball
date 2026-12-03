extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamServeStrategy chooses where and how to serve, using only the injected RNG.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

var serving: TeamData
var receiving: TeamMatchData

func before_each() -> void:
	serving = F.team()
	receiving = F.match_data(F.team())

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _only_target(strategy: String) -> void:
	for key in TeamServeStrategy.DEFAULT_SERVE_TARGET_WEIGHTS:
		serving.team_strategy.serving_strategies[key] = 1.0 if key == strategy else 0.0

func test_same_seed_gives_the_same_plan() -> void:
	var server := serving.court_players[0]
	var first := serving.team_strategy.serve_strategy.choose_serve_plan(server, null, receiving, _rng(9))
	var second := serving.team_strategy.serve_strategy.choose_serve_plan(server, null, receiving, _rng(9))
	check_eq(second, first)

func test_targets_stay_inside_the_serve_bounds() -> void:
	var server := serving.court_players[0]
	var rng := _rng(4)
	var bounds := TeamServeStrategy.SERVE_TARGET_BOUNDS
	for _i in range(200):
		var target: Vector3 = serving.team_strategy.serve_strategy.choose_serve_plan(server, null, receiving, rng)["target"]
		check(target.x >= bounds["min_x"] and target.x <= bounds["max_x"], "x out of bounds: %s" % target)
		check(target.z >= bounds["min_z"] and target.z <= bounds["max_z"], "z out of bounds: %s" % target)

func test_configured_strategy_is_followed() -> void:
	_only_target("target_deep_middle")
	var plan := serving.team_strategy.serve_strategy.choose_serve_plan(serving.court_players[0], null, receiving, _rng(2))
	check_eq(plan["strategy"], "target_deep_middle")
	var target: Vector3 = plan["target"]
	check(target.x >= 7.4 and abs(target.z) <= 0.8, "deep middle target, got %s" % target)

func test_targeting_the_weakest_receiver_names_them() -> void:
	_only_target("target_weakest_receiver")
	var weak := F.at(receiving, 5)
	weak.reception = 10.0
	var plan := serving.team_strategy.serve_strategy.choose_serve_plan(serving.court_players[0], null, receiving, _rng(2))
	check_eq(plan["target_player_name"], "%s %s" % [weak.first_name, weak.last_name])
	check_eq(plan["target_player_reception"], 10.0)

func test_strong_servers_jump_serve_more() -> void:
	var strategy := serving.team_strategy.serve_strategy
	var weak := F.athlete("W", 1, {"serve": 30.0})
	var strong := F.athlete("S", 1, {"serve": 90.0})
	check(strategy.serve_type_weights_for_server(strong)["jump"] > strategy.serve_type_weights_for_server(weak)["jump"])
	check(strategy.serve_aggression_weights_for_server(strong, "float")["aggressive"] \
		> strategy.serve_aggression_weights_for_server(weak, "float")["aggressive"])

func test_no_server_gives_a_safe_default() -> void:
	var plan := serving.team_strategy.serve_strategy.choose_serve_plan(null, null, receiving, _rng(1))
	check_eq(plan["serve_type"], "float")
	check_eq(plan["strategy"], "target_deep_middle")

func test_weighted_choice_with_no_weight_takes_the_first_key_without_rolling() -> void:
	var rng := _rng(3)
	var state := rng.state
	check_eq(TeamServeStrategy.weighted_choice({"a": 0.0, "b": 0.0}, rng), "a")
	check_eq(rng.state, state, "no number drawn")
	check_eq(TeamServeStrategy.weighted_choice({"a": 0.0, "b": 2.0}, rng), "b")

func test_server_stands_behind_the_end_line() -> void:
	var server := serving.court_players[0]
	var spot := serving.team_strategy.serve_strategy.server_local(server)
	check(spot.x > CourtGeometry.HALF_LENGTH, "behind the end line, got %s" % spot)
