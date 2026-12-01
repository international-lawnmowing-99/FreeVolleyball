extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5a: the version 2 role schema. One role per slot, exceptions by rotation and phase,
## out-of-system patches, and "play where you are" (`CURRENT`, `hold_position`).

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")
const Phase = RoleException.Phase

## Slot 0 sets, 1 and 4 are outsides (left), 2 and 5 middles, 3 the opposite (right).
## In rotation 1 slot s stands in position s + 1.
func _five_one() -> TeamSystem:
	var system := TeamSystem.new()
	system.initialise_default_roles()
	for slot in range(6):
		var role := system.role_for_slot(slot)
		match slot:
			0:
				role.set_priority = Role.SetPriority.PRIMARY
				role.receive_preparation = Role.Preparation.SET_SECOND_BALL
				role.block_lane = Role.Lane.RIGHT
				role.defensive_slot = Role.DefensiveSlot.RIGHT
			1, 4:
				role.receive_priority = Role.ReceivePriority.PRIMARY
				role.front_attack_lane = Role.Lane.LEFT
				role.back_attack_lane = Role.Lane.MIDDLE
				role.block_lane = Role.Lane.LEFT
				role.defensive_slot = Role.DefensiveSlot.MIDDLE
			2, 5:
				role.front_attack_lane = Role.Lane.MIDDLE
				role.block_lane = Role.Lane.MIDDLE
			3:
				role.set_priority = Role.SetPriority.BACKUP
				role.front_attack_lane = Role.Lane.RIGHT
				role.back_attack_lane = Role.Lane.RIGHT
				role.block_lane = Role.Lane.RIGHT
				role.defensive_slot = Role.DefensiveSlot.LEFT
	return system

func _hold(slot: int, rotations: Array[int], phases: int) -> PlayerRoleException:
	var exception := PlayerRoleException.new()
	exception.slot = slot
	exception.rotations = rotations
	exception.phases = phases
	exception.hold_position = true
	return exception

func test_new_system_has_six_blank_roles() -> void:
	var system := TeamSystem.new()
	system.initialise_default_roles()
	check_eq(system.slot_roles.size(), 6)
	check_eq(system.role_for_slot(2).display_name, "Player C")
	check_eq(system.exceptions.size(), 0)
	check_eq(system.schema_version, 2)

func test_current_resolves_to_the_lane_of_the_court_position() -> void:
	check_eq(Role.lane_for_position(4), Role.Lane.LEFT)
	check_eq(Role.lane_for_position(3), Role.Lane.MIDDLE)
	check_eq(Role.lane_for_position(2), Role.Lane.RIGHT)
	check_eq(Role.lane_for_position(5), Role.Lane.LEFT)
	check_eq(Role.lane_for_position(6), Role.Lane.MIDDLE)
	check_eq(Role.lane_for_position(1), Role.Lane.RIGHT)
	var system := _five_one()
	# By default everyone covers and takes free balls from where they are.
	var setter := system.instructions_for(0, 1)
	check_eq(setter.physical_position, 1)
	check_eq(setter.cover_slot, Role.DefensiveSlot.RIGHT)
	check_eq(system.instructions_for(0, 4).cover_slot, Role.DefensiveSlot.LEFT, "setter in 4")
	check(not setter.holds_position, "no patch turned a switch off")
	for field in Role.POSITIONAL_FIELDS:
		check(int(setter[field]) != Role.Lane.CURRENT, "%s left unresolved" % field)

func test_outside_stays_right_in_one_receive_rotation() -> void:
	# Section 4: in rotation 1 the outside (slot 1) starts in position 2. Swapping to
	# the left takes too long, so for that reception they attack right and the
	# opposite (slot 3, in position 4) takes the left.
	var system := _five_one()
	var single: Array[int] = [1]
	system.exceptions.append(_hold(1, single, Phase.RECEIVE))
	system.exceptions.append(_hold(3, single, Phase.RECEIVE))
	check_eq(system.instructions_for(1, 1, Phase.RECEIVE).front_attack_lane, Role.Lane.RIGHT)
	check_eq(system.instructions_for(3, 1, Phase.RECEIVE).front_attack_lane, Role.Lane.LEFT)
	check(system.instructions_for(1, 1, Phase.RECEIVE).holds_position)
	# They still switch in transition, in defence and in other rotations.
	check_eq(system.instructions_for(1, 1, Phase.TRANSITION).front_attack_lane, Role.Lane.LEFT)
	check_eq(system.instructions_for(1, 1, Phase.DEFENCE).block_lane, Role.Lane.LEFT)
	check_eq(system.instructions_for(1, 2, Phase.RECEIVE).front_attack_lane, Role.Lane.LEFT)
	check(not system.instructions_for(1, 2, Phase.RECEIVE).holds_position)
	check_eq(system.instructions_for(3, 1, Phase.RECEIVE).front_attack_lane, Role.Lane.LEFT)

func test_holding_position_does_not_switch_on_missing_behaviours() -> void:
	var system := _five_one()
	var all_rotations: Array[int] = [1, 2, 3, 4, 5, 6]
	system.exceptions.append(_hold(2, all_rotations, Phase.ALL))
	var middle := system.instructions_for(2, 1)
	check_eq(middle.defensive_slot, Role.DefensiveSlot.NONE, "the middle still has no back-court job")
	check_eq(middle.back_attack_lane, Role.Lane.NONE)
	check_eq(middle.front_attack_lane, Role.Lane.MIDDLE, "position 3 is the middle lane anyway")

func test_out_of_system_patch_applies_only_out_of_system() -> void:
	# Out of system the setter stops being the primary setter (the opposite takes
	# over), and the whole team freezes its switches.
	var system := _five_one()
	var patch := RoleBehaviourPatch.new()
	patch.changes = {"set_priority": Role.SetPriority.EMERGENCY}
	patch.hold_position = true
	system.role_for_slot(0).out_of_system = patch
	var opposite_patch := RoleBehaviourPatch.new()
	opposite_patch.changes = {"set_priority": Role.SetPriority.PRIMARY}
	system.role_for_slot(3).out_of_system = opposite_patch
	check_eq(system.instructions_for(0, 4, Phase.TRANSITION).set_priority, Role.SetPriority.PRIMARY)
	check_eq(system.instructions_for(0, 4, Phase.TRANSITION, false).set_priority, Role.SetPriority.EMERGENCY)
	check_eq(system.instructions_for(3, 4, Phase.TRANSITION, false).set_priority, Role.SetPriority.PRIMARY)
	# Setter in position 4 blocks right when in system, and left (where they are) out of it.
	check_eq(system.instructions_for(0, 4, Phase.DEFENCE).block_lane, Role.Lane.RIGHT)
	check_eq(system.instructions_for(0, 4, Phase.DEFENCE, false).block_lane, Role.Lane.LEFT)

func test_exceptions_win_over_out_of_system_and_later_exceptions_win() -> void:
	var system := _five_one()
	var patch := RoleBehaviourPatch.new()
	patch.changes = {"front_attack_lane": Role.Lane.NONE}
	system.role_for_slot(1).out_of_system = patch
	var first := PlayerRoleException.new()
	first.slot = 1
	first.changes = {"front_attack_lane": Role.Lane.MIDDLE}
	var second := PlayerRoleException.new()
	second.slot = 1
	second.rotations = [3]
	second.changes = {"front_attack_lane": Role.Lane.RIGHT}
	system.exceptions.append(first)
	system.exceptions.append(second)
	check_eq(system.instructions_for(1, 1, Phase.RECEIVE, false).front_attack_lane, Role.Lane.MIDDLE)
	check_eq(system.instructions_for(1, 3, Phase.RECEIVE, false).front_attack_lane, Role.Lane.RIGHT)
	check_eq(system.instructions_for(4, 1).front_attack_lane, Role.Lane.LEFT, "other slots untouched")

func test_rotation_edits_become_exceptions_and_disappear_when_undone() -> void:
	var system := _five_one()
	system.set_rotation_changes(2, 5, {"block_lane": Role.Lane.LEFT, "can_dump": false})
	check_eq(system.exceptions.size(), 1)
	check_eq(system.exceptions[0].changes, {"block_lane": Role.Lane.LEFT}, "values equal to the role are dropped")
	check_eq(system.instructions_for(2, 5, Phase.DEFENCE).block_lane, Role.Lane.LEFT)
	system.set_rotation_changes(2, 5, {"block_lane": Role.Lane.MIDDLE})
	check_eq(system.exceptions.size(), 0, "editing back to the role removes the exception")

func test_responsibilities_map_onto_behaviours() -> void:
	var blank := Role.new().behaviours()
	for key in Role.RESPONSIBILITIES:
		check(not Role.has_responsibility(blank, key), "blank role has %s" % key)
		var on: Dictionary = Role.responsibility_changes(blank, key, true)
		var with_key := blank.duplicate()
		with_key.merge(on, true)
		check(Role.has_responsibility(with_key, key), "switching on %s" % key)
		check_eq(Role.responsibility_changes(with_key, key, true), {}, "already on")
		var off: Dictionary = Role.responsibility_changes(with_key, key, false)
		with_key.merge(off, true)
		check(not Role.has_responsibility(with_key, key), "switching off %s" % key)
	# Switching attack on keeps a lane that is already chosen.
	var lane_set := blank.duplicate()
	lane_set.front_attack_lane = Role.Lane.RIGHT
	check_eq(Role.responsibility_changes(lane_set, "attack", true), {})

func test_unknown_exception_fields_are_ignored_and_reported() -> void:
	var system := _five_one()
	var typo := PlayerRoleException.new()
	typo.slot = 0
	typo.changes = {"blok_lane": Role.Lane.LEFT}
	system.exceptions.append(typo)
	check_eq(system.instructions_for(0, 1, Phase.DEFENCE).block_lane, Role.Lane.RIGHT)
	check(not system.instructions_for(0, 1).has("blok_lane"))
	var findings := SystemValidator.validate(system)
	check(findings.any(func(f): return f.area == "Exception" and "blok_lane" in f.message), "typo reported")

func test_exception_round_trips_through_resource_saver() -> void:
	var system := _five_one()
	var single: Array[int] = [1]
	system.exceptions.append(_hold(1, single, Phase.RECEIVE))
	var patch := RoleBehaviourPatch.new()
	patch.hold_position = true
	system.role_for_slot(4).out_of_system = patch
	var path := "user://test_role_schema.tres"
	check_eq(ResourceSaver.save(system, path), OK)
	var loaded: TeamSystem = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for rotation in range(1, 7):
		for slot in range(6):
			for phase in [Phase.RECEIVE, Phase.TRANSITION, Phase.DEFENCE]:
				for in_system in [true, false]:
					check_eq(loaded.instructions_for(slot, rotation, phase, in_system),
						system.instructions_for(slot, rotation, phase, in_system),
						"slot %d rotation %d phase %d" % [slot, rotation, phase])
