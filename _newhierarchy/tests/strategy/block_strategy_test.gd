extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamBlockStrategy picks the fallback blocker and maps players onto the
## defensive plan.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

func test_fallback_blocker_is_the_front_row_middle() -> void:
	var team_data := F.team()
	var tmd := F.match_data(team_data)
	check_eq(team_data.team_strategy.block_strategy.choose_blocker(tmd), F.at(tmd, 3))
	tmd.rotate_on_sideout()
	# The other middle (was in 6) is now in 5, back row; the one in 2 is the front-row middle.
	var blocker := team_data.team_strategy.block_strategy.choose_blocker(tmd)
	check_eq(F.kind(tmd, blocker), F.MB)
	check_eq(blocker.rotation_position, 2)

func test_without_a_middle_the_centre_blocks_then_the_right() -> void:
	var team_data := F.team([F.S, F.OH, F.OH, F.OPP, F.OH, F.OPP])
	var tmd := F.match_data(team_data)
	check_eq(team_data.team_strategy.block_strategy.choose_blocker(tmd), F.at(tmd, 3))
	var no_centre := F.team([F.S, F.OH, F.L, F.OPP, F.OH, F.OPP])
	var no_centre_tmd := F.match_data(no_centre)
	check_eq(no_centre.team_strategy.block_strategy.choose_blocker(no_centre_tmd), F.at(no_centre_tmd, 2),
		"a libero in 3 can't block")

func test_back_row_and_liberos_never_block() -> void:
	# Middles only in the back row (1, 5, 6), liberos across the front.
	var team_data := F.team([F.MB, F.L, F.L, F.L, F.MB, F.MB])
	var tmd := F.match_data(team_data)
	check_eq(team_data.team_strategy.block_strategy.choose_blocker(tmd), null)

func test_block_phase_puts_the_front_row_at_the_net_and_the_back_row_deep() -> void:
	var team_data := F.team()
	var tmd := F.match_data(team_data)
	var block := team_data.team_strategy.block_strategy
	for player in tmd.court_players:
		var spot := block.block_phase_local(player, tmd)
		if CourtCoordinateSystem.is_front_court(player.rotation_position):
			check(spot.x < 1.0, "position %d blocks at the net: %s" % [player.rotation_position, spot])
		else:
			check(spot.x > CourtGeometry.ATTACK_LINE, "position %d defends deep: %s" % [player.rotation_position, spot])
	# Position 4 blocks on the team's left (+Z), position 2 on its right.
	check(block.block_start_local(F.at(tmd, 4), tmd).z > 0.0)
	check(block.block_start_local(F.at(tmd, 2), tmd).z < 0.0)

func test_defensive_plan_target_reads_the_plan_and_falls_back() -> void:
	var team_data := F.team()
	var block := team_data.team_strategy.block_strategy
	var blocker := team_data.court_players[2]
	var digger := team_data.court_players[5]
	var unplanned := team_data.court_players[1]
	var side := -1.0
	var plan := {
		"blockers": [{"athlete": blocker, "start_position": CourtGeometry.to_world(Vector3(0.4, 0.0, 1.0), side)}],
		"backcourt": [{"athlete": digger, "target_position": CourtGeometry.to_world(Vector3(7.0, 0.0, -1.0), side)}],
	}
	check(block.defensive_plan_local_target(blocker, side, plan).is_equal_approx(Vector3(0.4, 0.0, 1.0)))
	check(block.defensive_plan_local_target(digger, side, plan).is_equal_approx(Vector3(7.0, 0.0, -1.0)))
	check_eq(block.defensive_plan_local_target(unplanned, side, plan), block.block_phase_local(unplanned))
	var no_spots := {"blockers": [{"athlete": blocker}], "backcourt": [{"athlete": digger}]}
	check_eq(block.defensive_plan_local_target(blocker, side, no_spots), block.block_start_local(blocker))
	check_eq(block.defensive_plan_local_target(digger, side, no_spots), block.backcourt_defence_local(digger))
