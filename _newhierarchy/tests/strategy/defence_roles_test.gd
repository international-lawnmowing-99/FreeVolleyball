extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5g: block, defence and cover read roles. Who blocks and in which lane, who helps
## block elsewhere, where each player digs, where the serving team sets up and where
## players cover come from resolved behaviours, so changing a role changes them.
## Court in rotation 1: setter 1, outsides 2 and 5, middles 3 and 6, opposite 4.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

var team_data: TeamData
var tmd: TeamMatchData
var strategy: TeamStrategy
var block: TeamBlockStrategy

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)
	strategy = tmd.strategy
	block = strategy.block_strategy

func _change(rotation_position: int, changes: Dictionary) -> AthleteStats:
	var athlete := F.at(tmd, rotation_position)
	var exception := PlayerRoleException.new()
	exception.slot = RoleResolver.slot_for(tmd, athlete)
	exception.changes = changes
	tmd.role_exceptions.append(exception)
	return athlete

func _plan() -> Dictionary:
	var option := {"contact_position": CourtGeometry.to_world(Vector3(1.0, 3.0, 0.0), 1.0)}
	var options: Array[Dictionary] = [option]
	return SetPlayAnalysis.build_defensive_positioning_plan(-1.0, tmd, strategy, options)

func _blocker_names(plan: Dictionary) -> Array:
	return plan.blockers.map(func(entry): return entry.athlete)

func test_front_row_players_with_a_block_lane_block() -> void:
	check_eq(_blocker_names(_plan()), [F.at(tmd, 2), F.at(tmd, 3), F.at(tmd, 4)])
	for position in [1, 5, 6]:
		check(not TeamBlockStrategy.blocks(F.at(tmd, position), tmd), "back row in %d" % position)

func test_a_front_row_player_without_a_block_lane_does_not_block() -> void:
	var opposite := _change(4, {"block_lane": Role.Lane.NONE})
	var plan := _plan()
	check(not _blocker_names(plan).has(opposite), "not in the block")
	check(plan.backcourt.map(func(entry): return entry.athlete).has(opposite), "defends instead")
	check_eq(block.block_phase_local(opposite, tmd), block.BLOCK_START_BY_ROLE["left_front"], "stays at the net")
	_change(4, {"drop_off_net": true})
	var dropped := block.block_phase_local(opposite, tmd)
	check(is_equal_approx(dropped.x, TeamBlockStrategy.DROP_OFF_DEPTH) and dropped.z > 0.0, "drops off on their own side: %s" % dropped)

func test_block_lane_switch_moves_the_block_start() -> void:
	# The opposite in 4 switches to block on the right.
	var opposite := _change(4, {"block_lane": Role.Lane.RIGHT})
	check_eq(block.block_start_local(opposite, tmd), block.BLOCK_START_BY_ROLE["right_front"])
	check_eq(strategy.phase_local_target(opposite, tmd, "block"), block.BLOCK_START_BY_ROLE["right_front"])

func test_the_shifting_blocker_is_the_fallback_and_pulls_harder() -> void:
	check_eq(strategy.choose_blocker(tmd), F.at(tmd, 3), "the middle")
	_change(3, {"block_can_shift_to": []})
	var opposite := _change(4, {"block_can_shift_to": [Role.Lane.MIDDLE, Role.Lane.RIGHT]})
	check_eq(strategy.choose_blocker(tmd), opposite)
	for entry in _plan().blockers:
		check_eq(entry.block_role_pull, 1.0 if entry.athlete == opposite else 0.72, entry.athlete_name)
	# With nobody shifting: centre first.
	_change(4, {"block_can_shift_to": []})
	check_eq(strategy.choose_blocker(tmd), F.at(tmd, 3))

func test_back_row_digs_from_its_defensive_slot() -> void:
	var outside := F.at(tmd, 5)
	check_eq(block.backcourt_defence_local(outside, tmd), block.BACKCOURT_DEFENCE_BY_ROTATION[5])
	_change(5, {"defensive_slot": Role.DefensiveSlot.MIDDLE})
	check_eq(block.backcourt_defence_local(outside, tmd), block.BACKCOURT_DEFENCE_BY_ROTATION[6], "plays middle back")
	_change(5, {"defensive_slot": Role.DefensiveSlot.NONE})
	check_eq(block.backcourt_defence_local(outside, tmd), block.defensive_home_local(outside), "no slot: own home")

func test_serving_team_sets_up_by_lane() -> void:
	var setter := F.at(tmd, 1)
	var serve := strategy.serve_strategy
	check_eq(serve.serve_defence_setup_local(setter, tmd), serve.SERVE_DEFENCE_SETUP_BY_ROTATION[1])
	_change(1, {"defensive_slot": Role.DefensiveSlot.LEFT})
	check_eq(serve.serve_defence_setup_local(setter, tmd), serve.SERVE_DEFENCE_SETUP_BY_ROTATION[5])
	var opposite := _change(4, {"block_lane": Role.Lane.RIGHT})
	check_eq(serve.serve_defence_setup_local(opposite, tmd), serve.SERVE_DEFENCE_SETUP_BY_ROTATION[2])

func test_cover_follows_the_cover_slot() -> void:
	var contact_local := Vector3(1.1, 0.0, 4.0)
	var option := {"contact_position": CourtGeometry.to_world(contact_local, 1.0)}
	var attack := strategy.attack_strategy
	var outside := F.at(tmd, 2)
	var default_cover := attack.attack_cover_local(outside, 1.0, option, tmd)
	check(default_cover.z < contact_local.z, "covers from the right, their own lane")
	_change(2, {"cover_slot": Role.DefensiveSlot.LEFT})
	var offset: Vector3 = attack.ATTACK_COVER_OFFSETS["front_left"]
	check(attack.attack_cover_local(outside, 1.0, option, tmd).is_equal_approx(
		Vector3(contact_local.x + offset.x, 0.0, clamp(contact_local.z + offset.z, -4.15, 4.15))), "front-left cover spot")
	_change(2, {"cover_slot": Role.DefensiveSlot.NONE})
	check_eq(attack.attack_cover_local(outside, 1.0, option, tmd), attack.attack_cover_base_local(outside, tmd), "no cover job")

func test_designated_libero_is_the_libero_on_court() -> void:
	check_eq(tmd.get_libero_on_court(), null)
	var outside := F.at(tmd, 5)
	tmd.liberos.append(outside)
	check_eq(tmd.get_libero_on_court(), outside)
	check(not TeamBlockStrategy.blocks(outside, tmd))
