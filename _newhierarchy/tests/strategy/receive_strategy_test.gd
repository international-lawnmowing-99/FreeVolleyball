extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamReceiveStrategy picks the passer, aims the pass and moves players after it.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

var team_data: TeamData
var tmd: TeamMatchData
var receive: TeamReceiveStrategy

func before_each() -> void:
	team_data = F.team()
	tmd = F.match_data(team_data)
	receive = team_data.team_strategy.receive_strategy

func test_passer_is_the_receiver_nearest_the_landing_spot() -> void:
	for side in [-1.0, 1.0]:
		for receiver in tmd.get_serve_receive_candidates():
			var spot := tmd.get_phase_position_for_player(receiver, "receive", side)
			check_eq(receive.choose_passer_for_ball(tmd, spot, side), receiver,
				"serve onto %s's spot (side %+d)" % [receiver.first_name, int(side)])

func test_setter_and_middles_do_not_receive() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for _i in range(100):
		var landing := CourtGeometry.to_world(Vector3(rng.randf_range(1.0, 9.0), 0.0, rng.randf_range(-4.5, 4.5)), 1.0)
		var passer := receive.choose_passer_for_ball(tmd, landing, 1.0)
		check(not F.kind(tmd, passer) in [F.S, F.MB], "%s received" % passer.first_name)

func test_passer_choice_mirrors_between_sides() -> void:
	var local := Vector3(6.0, 0.0, 2.5)
	check_eq(
		receive.choose_passer_for_ball(tmd, CourtGeometry.to_world(local, -1.0), -1.0),
		receive.choose_passer_for_ball(tmd, CourtGeometry.to_world(local, 1.0), 1.0)
	)

func test_pass_target_mirrors_between_sides() -> void:
	var left := receive.reception_target_for_side(-1.0)
	var right := receive.reception_target_for_side(1.0)
	check_eq(left, -right)
	check_eq(CourtGeometry.to_team_relative(right, 1.0), team_data.team_strategy.reception_target_local)

func test_setter_runs_to_the_setting_window_after_the_pass() -> void:
	var setter := F.at(tmd, 1)
	var spot := receive.receive_transition_local(tmd, setter, 1.0)
	check_eq(spot, team_data.team_strategy.setting_strategy.setter_window_local(tmd, setter))

func test_libero_stays_back_and_shades_towards_the_pass() -> void:
	var libero_tmd := F.match_data(F.team([F.S, F.OH, F.MB, F.OPP, F.L, F.MB]))
	var libero := F.at(libero_tmd, 5)
	var base := team_data.team_strategy.block_strategy.backcourt_defence_local(libero, libero_tmd)
	check_eq(receive.receive_transition_local(libero_tmd, libero, 1.0), base, "no pass: base spot")
	var pass_world := CourtGeometry.to_world(Vector3(2.0, 0.0, -3.0), 1.0)
	var shaded := receive.receive_transition_local(libero_tmd, libero, 1.0, pass_world)
	check(shaded.x < base.x and shaded.z < base.z, "shaded towards the pass: %s from %s" % [shaded, base])

func test_attacker_goes_straight_to_the_runup_when_the_set_comes_quickly() -> void:
	var outside := F.at(tmd, 2)
	var contact_world := CourtGeometry.to_world(Vector3(1.0, 0.0, 4.0), 1.0)
	var transition := team_data.team_strategy.attack_strategy.attack_transition_local(outside)
	var slow := receive.receive_transition_local(tmd, outside, 1.0, Vector3.ZERO, {"contact_position": contact_world, "set_time": 9.0, "attacker": outside})
	check_eq(slow, transition, "slow set: wait at the attack spot")
	var quick := receive.receive_transition_local(tmd, outside, 1.0, Vector3.ZERO, {"contact_position": contact_world, "set_time": 0.1, "attacker": outside})
	check_eq(quick, team_data.team_strategy.attack_strategy.attack_runup_start_local(Vector3(1.0, 0.0, 4.0), outside))
	# M14: a quick set for someone else doesn't send them to its run-up.
	var other := F.at(tmd, 3)
	var for_other := receive.receive_transition_local(tmd, other, 1.0, Vector3.ZERO, {"contact_position": contact_world, "set_time": 0.1, "attacker": outside})
	check_eq(for_other, team_data.team_strategy.attack_strategy.attack_transition_local(other), "someone else's quick set: their own spot")

func test_receive_formation_depends_on_the_setter_rotation() -> void:
	var outside := F.at(tmd, 2)
	var before := receive.receive_layout_local(tmd, outside)
	check_eq(before, team_data.team_strategy.default_receive_rotations[0][1], "setter in 1 uses the first formation")
	tmd.rotate_on_sideout()
	# The setter is now in 6; the same player is now in position 1.
	check_eq(receive.receive_layout_local(tmd, outside), team_data.team_strategy.default_receive_rotations[1][0])
