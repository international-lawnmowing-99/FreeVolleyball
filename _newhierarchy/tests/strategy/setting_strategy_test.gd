extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamSettingStrategy decides who sets and how much each attacker is fed.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

func test_five_one_setter_sets_in_every_rotation() -> void:
	var team_data := F.team()
	var tmd := F.match_data(team_data)
	# The match plays with its own athlete copies (sim rule 6).
	var setter := tmd.court_players[0]
	for _rotation in range(6):
		check_eq(team_data.team_strategy.setting_strategy.choose_setter(tmd), setter)
		tmd.rotate_on_sideout()

func test_six_two_uses_the_back_row_setter() -> void:
	# Setters in 1 and 4, opposite each other.
	var team_data := F.team([F.S, F.OH, F.MB, F.S, F.OH, F.MB])
	var tmd := F.match_data(team_data)
	for _rotation in range(6):
		var setter := team_data.team_strategy.setting_strategy.choose_setter(tmd)
		check_eq(F.kind(tmd, setter), F.S)
		check(not CourtCoordinateSystem.is_front_court(setter.rotation_position),
			"setter in position %d" % setter.rotation_position)
		tmd.rotate_on_sideout()

func test_fixed_position_uses_whoever_is_in_the_slot() -> void:
	var team_data := F.team()
	team_data.team_strategy.preferred_setter_system = TeamStrategy.SetterSystem.FIXED_POSITION_SETTER
	team_data.team_strategy.fixed_setter_position = 3
	var tmd := F.match_data(team_data)
	check_eq(team_data.team_strategy.setting_strategy.choose_setter(tmd), F.at(tmd, 3))

func test_without_a_setter_the_best_setter_by_attributes_sets() -> void:
	var team_data := F.team([F.OH, F.OH, F.MB, F.OPP, F.OH, F.MB], {4: {"set": 95.0}})
	var tmd := F.match_data(team_data)
	check_eq(team_data.team_strategy.setting_strategy.choose_setter(tmd), tmd.court_players[4])

func test_setting_window_is_shaded_to_the_side_the_setter_comes_from() -> void:
	var team_data := F.team()
	var tmd := F.match_data(team_data)
	var setting := team_data.team_strategy.setting_strategy
	var setter := tmd.court_players[0]
	check(setting.setter_window_local(tmd, setter).z < 0.0, "setter in 1: right side")
	for _i in range(2):
		tmd.rotate_on_sideout()
	# The setter is now in 5.
	check(setting.setter_window_local(tmd, setter).z > 0.0, "setter in 5: left side")
	check_eq(setting.setter_window_local(tmd, setter).x, team_data.team_strategy.reception_target_local.x)

func test_preference_weights_follow_the_manager_settings() -> void:
	var team_data := F.team()
	var strategy := team_data.team_strategy
	strategy.prefer_front_court_sets = 1.0
	strategy.prefer_back_court_sets = 0.5
	strategy.prefer_middle_sets = 2.0
	strategy.prefer_outside_sets = 1.5
	var setting := strategy.setting_strategy
	for case in [[F.MB, 3, 2.0], [F.OH, 4, 1.5], [F.OH, 6, 0.75]]:
		var placed := F.place(case[0], case[1])
		check_eq(setting.setting_preference_weight_for_attacker(placed.athlete, placed.match_data), case[2], "%s in %d" % [case[0], case[1]])
	check_eq(setting.setting_preference_weight_for_attacker(null), 1.0)

func test_preference_weight_never_drops_to_zero() -> void:
	var team_data := F.team()
	team_data.team_strategy.prefer_back_court_sets = 0.0
	var placed := F.place(F.OH, 6)
	check_eq(team_data.team_strategy.setting_strategy.setting_preference_weight_for_attacker(placed.athlete, placed.match_data), 0.05)
