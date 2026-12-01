extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5b: the built-in templates and default 5-1 describe what today's label-driven code
## does. For every player in every rotation of a 5-1 court, the system's instructions
## are compared with the decision the strategy code makes now. M5d–M5g rely on this
## when they switch each decision point over to roles.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")

## Today's attack buckets as lanes (team's own point of view).
const BUCKET_LANES := {
	"outside_left": Role.Lane.LEFT, "outside_right": Role.Lane.RIGHT,
	"opposite_front": Role.Lane.RIGHT, "middle": Role.Lane.MIDDLE,
	"back_left": Role.Lane.LEFT, "back_right": Role.Lane.RIGHT, "back_middle": Role.Lane.MIDDLE,
}

var system: TeamSystem
var team_data: TeamData
var tmd: TeamMatchData
var strategy: TeamStrategy
## The match's own athletes in starting order. The match plays with copies of the
## club's athletes (sim rule 6), so slots come from these, not `team_data.courtPlayers`.
var starting_order: Array[AthleteStats]

func before_each() -> void:
	system = RoleTemplates.five_one_system()
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)
	strategy = team_data.teamStrategy
	starting_order = tmd.court_players.duplicate()

## The court starts in the 5-1's slot order, so a player's slot is their index in the
## starting lineup, and their own court position picks the system rotation.
func _slot(athlete: AthleteStats) -> int:
	var slot := starting_order.find(athlete)
	check(slot >= 0, "%s is not a match athlete" % athlete.firstName)
	return slot

func _instructions(athlete: AthleteStats, phase: int = RoleException.Phase.RECEIVE) -> Dictionary:
	var slot := _slot(athlete)
	return system.instructions_for(slot, TeamSystem.rotation_for(slot, athlete.rotationPosition), phase)

func _each_rotation(check_player: Callable) -> void:
	for _rotation in range(6):
		for athlete in tmd.court_players:
			check_player.call(athlete)
		tmd.rotate_on_sideout()

func _where(athlete: AthleteStats) -> String:
	return "%s (%s) in %d" % [athlete.firstName, SimEnums.Role.keys()[athlete.role], athlete.rotationPosition]

func test_rotation_for_inverts_physical_position() -> void:
	for slot in range(6):
		for position in range(1, 7):
			check_eq(TeamSystem.physical_position(slot, TeamSystem.rotation_for(slot, position)), position)

func test_receivers_match_today() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		var receives := int(_instructions(athlete).receive_priority) == Role.ReceivePriority.PRIMARY
		check_eq(receives, tmd.get_serve_receive_candidates().has(athlete), "receives: %s" % _where(athlete)))

func test_setter_receives_only_when_nobody_else_can() -> void:
	check_eq(RoleTemplates.setter().receive_priority, Role.ReceivePriority.SECONDARY)
	var no_receivers := F.match_data(F.team([F.S, F.MB, F.MB, F.MB, F.MB, F.MB]))
	check_eq(no_receivers.get_serve_receive_candidates(), [no_receivers.court_players[0]] as Array[AthleteStats],
		"today the setter is the fallback receiver")
	check_eq(RoleTemplates.middle().receive_priority, Role.ReceivePriority.NONE)

func test_movement_after_the_pass_matches_today() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		var spot := strategy.receive_transition_local(tmd, athlete, 1.0)
		var preparation := int(_instructions(athlete).receive_preparation)
		if preparation == Role.Preparation.SET_SECOND_BALL:
			check_eq(spot, strategy.setting_strategy.setter_window_local(tmd, athlete), "to the window: %s" % _where(athlete))
		elif preparation == Role.Preparation.ATTACK:
			check_eq(spot, strategy.attack_strategy.attack_transition_local(athlete), "to attack: %s" % _where(athlete))
		else:
			fail("no preparation: %s" % _where(athlete)))

func test_second_ball_matches_today() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		var primary := int(_instructions(athlete).set_priority) == Role.SetPriority.PRIMARY
		check_eq(primary, strategy.choose_setter(tmd) == athlete, "sets: %s" % _where(athlete))
		if not primary:
			# Today anyone may stand in when the setter played the first ball.
			check_eq(int(_instructions(athlete).set_priority), Role.SetPriority.EMERGENCY, _where(athlete)))

func test_attack_lanes_match_today_except_back_row_middles() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		var instructions := _instructions(athlete)
		var front := CourtCoordinateSystem.is_front_court(athlete.rotationPosition)
		var lane := int(instructions.front_attack_lane if front else instructions.back_attack_lane)
		var bucket := strategy.attack_strategy.attack_role_bucket(athlete)
		if athlete.role == F.MB and not front:
			# RoleTemplates.KNOWN_DIFFERENCES["back_row_middle_attack"]
			check_eq(bucket, "middle", "today a back-row middle is an attack option")
			check(strategy.attack_strategy.attack_contact_local(athlete).x < CourtGeometry.ATTACK_LINE,
				"today it attacks in front of the 3 m line")
			check_eq(lane, Role.Lane.MIDDLE, "the template keeps it as a back-row middle attack")
			return
		check_eq(lane, BUCKET_LANES[bucket], "attack lane: %s (today %s)" % [_where(athlete), bucket])
		# Also for transition attacks, where today's code is the same.
		var transition := system.instructions_for(_slot(athlete),
			TeamSystem.rotation_for(_slot(athlete), athlete.rotationPosition), RoleException.Phase.TRANSITION)
		check_eq(int(transition.front_attack_lane if front else transition.back_attack_lane), lane, "transition: %s" % _where(athlete)))

func test_outside_in_position_two_holds_position() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		if athlete.role == F.OH:
			check_eq(bool(_instructions(athlete).holds_position), athlete.rotationPosition == 2, _where(athlete)))

func test_block_and_defence_match_today() -> void:
	_each_rotation(func(athlete: AthleteStats) -> void:
		var defence := _instructions(athlete, RoleException.Phase.DEFENCE)
		var own_lane := Role.lane_for_position(athlete.rotationPosition)
		if CourtCoordinateSystem.is_front_court(athlete.rotationPosition):
			# Every front-row player blocks from their own spot; the middle pulls harder.
			check_eq(int(defence.block_lane), own_lane, "block lane: %s" % _where(athlete))
			check_eq(not (defence.block_can_shift_to as Array).is_empty(), athlete.role == F.MB, "shifts: %s" % _where(athlete))
			var start := strategy.block_strategy.block_start_local(athlete)
			check_eq(signf(start.z), {Role.Lane.LEFT: 1.0, Role.Lane.MIDDLE: 0.0, Role.Lane.RIGHT: -1.0}[own_lane], "block spot side: %s" % _where(athlete))
		else:
			check_eq(int(defence.defensive_slot), own_lane, "dig slot: %s" % _where(athlete))
		check_eq(int(defence.cover_slot), own_lane, "cover: %s" % _where(athlete)))

func test_fallback_blocker_is_a_shifting_blocker() -> void:
	for _rotation in range(6):
		var blocker := strategy.choose_blocker(tmd)
		check(not (_instructions(blocker, RoleException.Phase.DEFENCE).block_can_shift_to as Array).is_empty(),
			"today's fallback blocker is the front-row middle: %s" % _where(blocker))
		tmd.rotate_on_sideout()

func test_set_preference_kind_follows_the_front_attack_lane() -> void:
	# Today prefer_middle_sets applies to middles and prefer_outside_sets to outsides and
	# opposites; the role's own (unresolved) front lane says the same.
	strategy.prefer_front_court_sets = 1.0
	strategy.prefer_back_court_sets = 1.0
	strategy.prefer_middle_sets = 2.0
	strategy.prefer_outside_sets = 3.0
	for label in [F.S, F.OH, F.OPP, F.MB]:
		var lane := RoleTemplates.for_label(label).front_attack_lane
		var expected := 2.0 if lane == Role.Lane.MIDDLE else (3.0 if lane in [Role.Lane.LEFT, Role.Lane.RIGHT] else 1.0)
		check_eq(strategy.setting_strategy.setting_preference_weight_for_attacker(F.athlete("X", label, 4)), expected,
			SimEnums.Role.keys()[label])

func test_libero_template_matches_today() -> void:
	var libero_team := F.team([F.S, F.OH, F.MB, F.OPP, F.L, F.MB])
	var libero_tmd := F.match_data(libero_team)
	var libero := libero_tmd.court_players[4]
	var role := RoleTemplates.libero()
	check(libero_tmd.get_serve_receive_candidates().has(libero), "receives")
	check_eq(role.receive_priority, Role.ReceivePriority.PRIMARY)
	check_eq(role.receive_preparation, Role.Preparation.NONE, "stays back after the pass")
	check_eq(libero_team.teamStrategy.receive_transition_local(libero_tmd, libero, 1.0),
		libero_team.teamStrategy.block_strategy.backcourt_defence_local(libero))
	check_eq(role.front_attack_lane, Role.Lane.NONE)
	check_eq(role.back_attack_lane, Role.Lane.NONE)
	check_eq(role.block_lane, Role.Lane.NONE)
	check_eq(role.defensive_slot, Role.DefensiveSlot.CURRENT)
	check_eq(role.set_priority, Role.SetPriority.EMERGENCY)

func test_default_five_one_validates() -> void:
	check_eq(SystemValidator.validate(system), [] as Array[Dictionary], "no advice")
	for finding in RoleLineupValidator.validate(system):
		check(finding.level != "Error", "lineup error: %s" % finding.message)

func test_templates_are_fresh_copies_with_stable_ids() -> void:
	var first := RoleTemplates.setter()
	first.set_priority = Role.SetPriority.NONE
	check_eq(RoleTemplates.setter().set_priority, Role.SetPriority.PRIMARY)
	check_eq(RoleTemplates.setter().id, RoleTemplates.SETTER_ID)
	var ids := RoleTemplates.all().map(func(role): return role.id)
	check_eq(ids, [RoleTemplates.SETTER_ID, RoleTemplates.OUTSIDE_ID, RoleTemplates.OPPOSITE_ID, RoleTemplates.MIDDLE_ID, RoleTemplates.LIBERO_ID])
	check(RoleTemplates.five_one_system().role_for_slot(0) != system.role_for_slot(0), "systems don't share roles")

func test_new_teams_use_the_default_five_one() -> void:
	var team := TeamData.new()
	check_eq(team.active_system.id, RoleTemplates.FIVE_ONE_ID)
	check_eq(team.active_system.role_for_slot(3).id, RoleTemplates.OPPOSITE_ID)
	check(TeamData.new().active_system != team.active_system, "teams don't share a system")
