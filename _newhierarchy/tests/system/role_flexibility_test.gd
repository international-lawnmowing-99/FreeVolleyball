extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5i: the first real flexibility. A 5-1 whose setter blocks in the middle and defends
## left back must put the setter in those spots and make them the middle blocker, in
## every rotation, with no code change: only the roles differ. Everyone else blocks where
## they stand, except that whoever is in position 3 swaps sides with the setter: two
## rotation exceptions (setter in 4: the middle in 3 blocks left; setter in 2: the
## outside in 3 blocks right).

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")

var team_data: TeamData
var tmd: TeamMatchData
var block: TeamBlockStrategy
var setter: AthleteData

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE, {0: {"block": 90.0, "block_height": 3.3}})
	var system := team_data.active_system
	var setter_role := system.role_for_slot(0)
	setter_role.block_lane = Role.Lane.MIDDLE
	setter_role.defensive_slot = Role.DefensiveSlot.LEFT
	# Setter in 4: slot 5 (a middle) is in 3. Setter in 2: slot 1 (an outside) is in 3.
	for swap in [[4, 5, Role.Lane.LEFT], [2, 1, Role.Lane.RIGHT]]:
		var exception := PlayerRoleException.new()
		exception.slot = swap[1]
		exception.rotations = [TeamSystem.rotation_for(0, swap[0])]
		exception.phases = RoleException.Phase.DEFENCE
		exception.changes = {"block_lane": swap[2]}
		system.exceptions.append(exception)
	tmd = F.match_data(team_data)
	block = tmd.strategy.block_strategy
	setter = tmd.court_players[0]

func _plan() -> Dictionary:
	# An attack in the middle; the movement planner supplies start positions, so use the
	# plan's base positions for them.
	var option := {"contact_position": CourtGeometry.to_world(Vector3(1.0, 3.0, 0.0), 1.0), "attack_lane": "middle"}
	var options: Array[Dictionary] = [option]
	var plan := SetPlayAnalysis.build_defensive_positioning_plan(-1.0, tmd, tmd.strategy, options)
	for entry in plan.blockers:
		entry["start_position"] = entry.base_position
	return plan

func test_setter_blocks_middle_whenever_in_the_front_row() -> void:
	var front_rotations := 0
	for _rotation in range(6):
		if CourtCoordinateSystem.is_front_court(setter.rotation_position):
			front_rotations += 1
			check_eq(block.block_phase_local(setter, tmd), block.BLOCK_START_BY_ROLE["middle_front"],
				"setter in %d starts at the middle of the net" % setter.rotation_position)
			check_eq(tmd.strategy.phase_local_target(setter, tmd, "block"), block.BLOCK_START_BY_ROLE["middle_front"])
			var plan := _plan()
			var middle_lane: Array = plan.lane_assignments["middle"]
			check_eq(middle_lane[0].athlete, setter, "the setter is first in line for the middle (setter in %d)" % setter.rotation_position)
			# Whoever stands in 3 blocks on the setter's own side.
			var setter_side: String = {4: "left_front", 3: "middle_front", 2: "right_front"}[setter.rotation_position]
			var in_three := F.at(tmd, 3)
			if in_three != setter:
				check_eq(block.block_phase_local(in_three, tmd), block.BLOCK_START_BY_ROLE[setter_side],
					"the player in 3 swaps with the setter (setter in %d)" % setter.rotation_position)
			# Three different block spots, one per lane.
			var spots := {}
			for player in tmd.court_players:
				if CourtCoordinateSystem.is_front_court(player.rotation_position):
					spots[block.block_phase_local(player, tmd)] = true
			check_eq(spots.size(), 3, "no two blockers share a spot (setter in %d)" % setter.rotation_position)
		tmd.rotate_on_sideout()
	check_eq(front_rotations, 3)

func test_setter_defends_left_back_whenever_in_the_back_row() -> void:
	for _rotation in range(6):
		if not CourtCoordinateSystem.is_front_court(setter.rotation_position):
			check_eq(block.block_phase_local(setter, tmd), block.BACKCOURT_DEFENCE_BY_ROTATION[5],
				"setter in %d digs left back" % setter.rotation_position)
			var plan := _plan()
			check(plan.backcourt.map(func(entry): return entry.athlete).has(setter))
			check_eq(block.defensive_plan_local_target(setter, -1.0, plan, tmd), block.BACKCOURT_DEFENCE_BY_ROTATION[5])
		tmd.rotate_on_sideout()

func test_the_setter_is_the_blocker_chosen_against_a_middle_attack() -> void:
	# Setter in 2, blocking the middle by role.
	while setter.rotation_position != 2:
		tmd.rotate_on_sideout()
	# A quick attack at the middle of the net, from the other side.
	var attack := {"contact_position": Vector3(0.5, 3.0, 0.0), "attack_lane": "middle"}
	check_eq(SetPlayAnalysis.choose_reacting_blocker(_plan(), attack), setter)

func test_default_setter_is_unchanged() -> void:
	var plain := F.match_data(F.team())
	var plain_block := plain.strategy.block_strategy
	var plain_setter := plain.court_players[0]
	while plain_setter.rotation_position != 2:
		plain.rotate_on_sideout()
	check_eq(plain_block.block_phase_local(plain_setter, plain), plain_block.BLOCK_START_BY_ROLE["right_front"])

func test_a_match_plays_with_the_flexible_setter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var names: Array[String] = ["Ana", "Bea"]
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, names, names)
	team_a.active_system.role_for_slot(0).block_lane = Role.Lane.MIDDLE
	team_a.active_system.role_for_slot(0).defensive_slot = Role.DefensiveSlot.LEFT
	team_a.team_strategy.configure_system(team_a.active_system)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, names, names)
	var sim := MatchSimulation.new(team_a, team_b, 6)
	for _i in range(40):
		if sim.match_over:
			break
		check_eq(str(sim.play_point().get("type", "")), "point_complete")
