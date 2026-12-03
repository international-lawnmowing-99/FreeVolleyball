extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5c: RoleResolver, one test group per layer (docs/role-model.md 2.4): slots, role,
## out of system, system exceptions, match exceptions, CURRENT, rules, rally situation,
## and the second-ball priorities.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")
const Phase = RoleException.Phase

var team_data: TeamData
var tmd: TeamMatchData

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)

func _resolve(rotation_position: int, phase: int = Phase.RECEIVE, situation: Dictionary = {}) -> Dictionary:
	return RoleResolver.behaviours_for(tmd, F.at(tmd, rotation_position), phase, situation)

# Slots

func test_slots_come_from_the_starting_order() -> void:
	for index in range(6):
		check_eq(RoleResolver.slot_for(tmd, tmd.court_players[index]), index, "slot of player %d" % index)

func test_a_court_athlete_without_a_slot_takes_the_free_slot_they_fit_best() -> void:
	# Free the setter's and a middle's slots; the athlete with great hands takes the setter's.
	var hands := F.at(tmd, 3)
	var other := F.at(tmd, 1)
	_set_rating(hands, 95.0)
	hands.game_read = 0.7
	_set_rating(other, 10.0)
	tmd.role_slots.erase(hands)
	tmd.role_slots.erase(other)
	check_eq(RoleResolver.slot_for(tmd, hands), 0)
	check_eq(RoleResolver.slot_for(tmd, other), 2)

func test_slots_survive_rotation_and_substitutes_take_the_free_slot() -> void:
	var before := tmd.court_players.map(func(athlete): return RoleResolver.slot_for(tmd, athlete))
	tmd.rotate_on_sideout()
	for index in range(6):
		var athlete: AthleteData = tmd.court_players[index]
		check_eq(RoleResolver.slot_for(tmd, athlete), before[(index + 1) % 6], athlete.first_name)
	var outgoing := F.at(tmd, 3)
	var outgoing_slot := RoleResolver.slot_for(tmd, outgoing)
	var incoming := F.athlete("Sub", 1)
	tmd.substitute(outgoing, incoming)
	check_eq(RoleResolver.slot_for(tmd, incoming), outgoing_slot, "the sub inherits the slot")
	check(not tmd.role_slots.has(outgoing), "the outgoing player is off the slot map")
	# A substitute can also be given another slot's role (as in a double sub).
	var second := F.athlete("Sub2", 1)
	tmd.substitute(F.at(tmd, 1), second, 0)
	check_eq(RoleResolver.slot_for(tmd, second), 0)

func test_without_match_data_a_player_has_no_role() -> void:
	var instructions := RoleResolver.behaviours_for(null, F.athlete("Alone", 4))
	check_eq(instructions.slot, -1)
	check_eq(instructions.receive_priority, Role.ReceivePriority.NONE)
	check_eq(instructions.set_priority, Role.SetPriority.NONE)
	check_eq(instructions.attack_lane, Role.Lane.NONE)

func test_a_libero_slot_plays_the_libero_template() -> void:
	var with_libero := F.match_data(F.team([F.S, F.OH, F.MB, F.OPP, F.L, F.MB]))
	var libero := with_libero.court_players[4]
	var instructions := RoleResolver.behaviours_for(with_libero, libero)
	check_eq(instructions.role_name, RoleTemplates.libero().display_name)
	check_eq(instructions.receive_priority, Role.ReceivePriority.PRIMARY)
	check(instructions.is_libero, "designated by the fixture")

# Layers 1–5: role, out of system, exceptions, CURRENT

func test_role_layer() -> void:
	var middle := _resolve(3)
	check_eq(middle.role_name, RoleTemplates.middle().display_name)
	check_eq(middle.attack_lane, Role.Lane.MIDDLE)
	check_eq(middle.slot, 2)
	check_eq(middle.rotation, 1)
	for field in Role.POSITIONAL_FIELDS:
		check(int(middle[field]) != Role.Lane.CURRENT, "%s resolved" % field)

func test_out_of_system_layer() -> void:
	var patch := RoleBehaviourPatch.new()
	patch.hold_position = true
	RoleResolver.system_for(tmd).role_for_slot(3).out_of_system = patch
	# The opposite is in position 4: right in system, where they stand (left) out of it.
	check_eq(_resolve(4).attack_lane, Role.Lane.RIGHT)
	var scramble := _resolve(4, Phase.TRANSITION, {"in_system": false})
	check_eq(scramble.attack_lane, Role.Lane.LEFT)
	check(scramble.holds_position)
	check_eq(scramble.in_system, false)

func test_system_exception_layer() -> void:
	# The 5-1's outside in position 2 stays on the right.
	check_eq(_resolve(2).attack_lane, Role.Lane.RIGHT)
	check(_resolve(2).holds_position)
	check_eq(_resolve(5).back_attack_lane, Role.Lane.LEFT, "the other outside, in 5, attacks from where they are")

func test_match_exception_layer_stays_in_the_match() -> void:
	# A between-rally tactic change: the setter (now in 4) blocks the middle.
	var change := PlayerRoleException.new()
	change.slot = 0
	change.phases = Phase.DEFENCE
	change.changes = {"block_lane": Role.Lane.MIDDLE}
	tmd.role_exceptions.append(change)
	for _i in range(3):
		tmd.rotate_on_sideout()
	var setter := tmd.court_players.filter(func(a): return F.kind(tmd, a) == F.S)[0] as AthleteData
	check_eq(setter.rotation_position, 4)
	check_eq(RoleResolver.behaviours_for(tmd, setter, Phase.DEFENCE).block_lane, Role.Lane.MIDDLE)
	check_eq(RoleResolver.behaviours_for(tmd, setter, Phase.RECEIVE).block_lane, Role.Lane.LEFT, "only in defence")
	var exceptions_before := team_data.active_system.exceptions.size()
	check_eq(RoleResolver.system_for(tmd).exceptions.size(), exceptions_before, "the club's system is untouched")
	var other_match := F.match_data(team_data)
	for _i in range(3):
		other_match.rotate_on_sideout()
	check_eq(RoleResolver.behaviours_for(other_match, F.at(other_match, 4), Phase.DEFENCE).block_lane, Role.Lane.LEFT,
		"another match of the same team doesn't see it")

# Layer 6: rules

func test_back_row_players_cannot_block() -> void:
	var back := _resolve(6, Phase.DEFENCE)
	check_eq(back.block_lane, Role.Lane.NONE)
	check_eq(back.block_can_shift_to, [])
	check_eq(back.rules_applied, [] as Array[String], "not applicable, not overridden")
	check_eq(back.may_block, false)
	var front := _resolve(3, Phase.DEFENCE)
	check_eq(front.block_lane, Role.Lane.MIDDLE)
	check(front.may_block)
	check_eq(front.rules_applied, [] as Array[String])

func test_back_row_attack_uses_the_back_lane_and_decoys_stay_legal() -> void:
	tmd.rotate_on_sideout()
	tmd.rotate_on_sideout()
	tmd.rotate_on_sideout()
	# The middle who started in 3 is now in 6: a back-row middle attack and a decoy at the net.
	var middle := F.at(tmd, 6)
	check_eq(F.kind(tmd, middle), F.MB)
	var change := PlayerRoleException.new()
	change.slot = RoleResolver.slot_for(tmd, middle)
	change.changes = {"decoy_lane": Role.Lane.MIDDLE}
	tmd.role_exceptions.append(change)
	var instructions := RoleResolver.behaviours_for(tmd, middle)
	check_eq(instructions.attack_lane, Role.Lane.MIDDLE, "back-row middle lane")
	check_eq(instructions.decoy_lane, Role.Lane.MIDDLE, "dummying a quick from the back row is legal")
	check_eq(instructions.rules_applied, [] as Array[String])

func test_designated_libero_gets_the_libero_restrictions() -> void:
	# An outside designated as libero keeps their receive job but loses attack and block.
	var outside := F.at(tmd, 2)
	tmd.liberos.append(outside)
	var instructions := RoleResolver.behaviours_for(tmd, outside, Phase.RECEIVE)
	check(instructions.is_libero)
	check_eq(instructions.receive_priority, Role.ReceivePriority.PRIMARY)
	check_eq(instructions.attack_lane, Role.Lane.NONE)
	check_eq(instructions.front_attack_lane, Role.Lane.NONE)
	check_eq(instructions.back_attack_lane, Role.Lane.NONE)
	check_eq(instructions.block_lane, Role.Lane.NONE)
	check(instructions.rules_applied.has(RoleResolver.RULE_LIBERO_NO_ATTACK))
	check(instructions.rules_applied.has(RoleResolver.RULE_LIBERO_NO_BLOCK))
	check_eq(instructions.may_serve, false)
	check_eq(instructions.may_attack_above_net, false)
	check_eq(instructions.front_zone_overhand_set_attackable, false)
	check_eq(_resolve(3).is_libero, false)

# Layer 7: the reach-in-time fallback

func test_switch_happens_only_if_the_player_can_get_there() -> void:
	# After five side-outs the outside who started in 2 is in 3: their role says left.
	for _i in range(5):
		tmd.rotate_on_sideout()
	var outside := F.at(tmd, 3)
	check_eq(F.kind(tmd, outside), F.OH)
	var always := func(_athlete, _field, _lane): return true
	var never := func(_athlete, _field, _lane): return false
	var switched := RoleResolver.behaviours_for(tmd, outside, Phase.TRANSITION, {"can_reach": always})
	check_eq(switched.attack_lane, Role.Lane.LEFT)
	check_eq(switched.switches_skipped, [] as Array[String])
	var stayed := RoleResolver.behaviours_for(tmd, outside, Phase.TRANSITION, {"can_reach": never})
	check_eq(stayed.attack_lane, Role.Lane.MIDDLE, "plays where they are")
	check(stayed.switches_skipped.has("front_attack_lane"))
	check(not stayed.switches_skipped.has("cover_slot"), "own-lane behaviours aren't switches")

func test_reach_callback_sees_the_field_and_lane() -> void:
	var asked: Array = []
	var record := func(athlete, field, lane):
		asked.append([athlete.first_name, field, lane])
		return true
	RoleResolver.behaviours_for(tmd, F.at(tmd, 4), Phase.TRANSITION, {"can_reach": record})
	# The opposite in 4 attacks right (a switch from the left) and blocks left (their own lane).
	check(asked.has([F.at(tmd, 4).first_name, "front_attack_lane", Role.Lane.RIGHT]), str(asked))
	check(not asked.any(func(entry): return entry[1] == "block_lane"), "own lane isn't asked about")

# Second ball

func test_setter_for_matches_todays_setter_in_every_rotation() -> void:
	for _rotation in range(6):
		check_eq(RoleResolver.setter_for(tmd), team_data.team_strategy.choose_setter(tmd))
		tmd.rotate_on_sideout()

func test_setter_for_prefers_the_back_row_primary() -> void:
	var six_two := F.match_data(F.team([F.S, F.OH, F.MB, F.S, F.OH, F.MB]))
	for _rotation in range(6):
		var setter := RoleResolver.setter_for(six_two)
		check_eq(F.kind(six_two, setter), F.S)
		check(not CourtCoordinateSystem.is_front_court(setter.rotation_position))
		six_two.rotate_on_sideout()

func test_when_the_setter_played_the_first_ball() -> void:
	var setter := F.at(tmd, 1)
	var best_hands := F.at(tmd, 5)
	_set_rating(best_hands, 90.0)
	# No backup in the 5-1 templates: today's stand-in rule, the best hands among the rest.
	check_eq(RoleResolver.setter_for(tmd, Phase.RECEIVE, {"first_contact": setter}), best_hands)
	# A designated backup goes first.
	var backup := PlayerRoleException.new()
	backup.slot = RoleResolver.slot_for(tmd, F.at(tmd, 4))
	backup.changes = {"set_priority": Role.SetPriority.BACKUP}
	tmd.role_exceptions.append(backup)
	check_eq(RoleResolver.setter_for(tmd, Phase.RECEIVE, {"first_contact": setter}), F.at(tmd, 4))
	# A setter who can't reach the ball is skipped like one who played it.
	var not_setter := func(athlete): return athlete != setter
	check_eq(RoleResolver.setter_for(tmd, Phase.RECEIVE, {"can_reach_ball": not_setter}), F.at(tmd, 4))

func _set_rating(athlete: AthleteData, value: float) -> void:
	var untyped: Variant = athlete
	untyped["set"] = value
