extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamStrategy routes each phase's positioning to the module that owns it.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

var team_data: TeamData
var tmd: TeamMatchData
var strategy: TeamStrategy

func before_each() -> void:
	team_data = F.team()
	tmd = F.match_data(team_data)
	strategy = team_data.team_strategy

func test_each_module_is_wired_to_its_team_strategy() -> void:
	for module in [strategy.lineup_strategy, strategy.serve_strategy, strategy.receive_strategy,
			strategy.setting_strategy, strategy.attack_strategy, strategy.block_strategy]:
		check(module != null and module.team_strategy == strategy, "module not wired: %s" % module)

func test_players_come_from_the_match_data_when_given() -> void:
	tmd.rotate_on_sideout()
	check_eq(strategy.players_for(tmd), tmd.court_players)
	check_eq(strategy.players_for(null), team_data.court_players)

func test_phase_targets_come_from_the_owning_module() -> void:
	var server := F.at(tmd, 1)
	var setter := server
	var middle := F.at(tmd, 3)
	var outside := F.at(tmd, 2)
	check_eq(strategy.phase_local_target(server, tmd, "serve", server), strategy.serve_strategy.server_local(server))
	check_eq(strategy.phase_local_target(middle, tmd, "serve", server), strategy.serve_strategy.serve_defence_setup_local(middle))
	check_eq(strategy.phase_local_target(outside, tmd, "receive"), strategy.receive_strategy.receive_layout_local(tmd, outside))
	check_eq(strategy.phase_local_target(setter, tmd, "set"), strategy.setting_strategy.setter_window_local(tmd, setter))
	check_eq(strategy.phase_local_target(middle, tmd, "set"), strategy.attack_strategy.attack_transition_local(middle))
	check_eq(strategy.phase_local_target(outside, tmd, "attack", outside), strategy.attack_strategy.attack_contact_local(outside))
	check_eq(strategy.phase_local_target(middle, tmd, "attack", outside), strategy.attack_strategy.attack_cover_base_local(middle))
	check_eq(strategy.phase_local_target(middle, tmd, "block"), strategy.block_strategy.block_phase_local(middle))
	check_eq(strategy.phase_local_target(middle, tmd, "unknown"), CourtCoordinateSystem.ROTATION_ANCHORS[3])
	check_eq(strategy.phase_local_target(null, tmd, "serve"), Vector3.ZERO)

func test_shortcuts_match_the_modules() -> void:
	check_eq(strategy.choose_setter(tmd), strategy.setting_strategy.choose_setter(tmd))
	check_eq(strategy.choose_attacker(tmd), strategy.attack_strategy.choose_attacker(tmd))
	check_eq(strategy.choose_blocker(tmd), strategy.block_strategy.choose_blocker(tmd))
	check_eq(strategy.reception_target_for_side(1.0), strategy.receive_strategy.reception_target_for_side(1.0))
