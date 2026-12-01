extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5a: version 1 systems load, migrate to one role per slot plus exceptions, and
## validate as they did before.
##
## `fixtures/v1_system_library.tres` was saved by the version 1 code (commit before
## M5a) and `v1_expected_findings.json` holds what the version 1 validators and preview
## said about it:
## - "Editor 5-1" uses the coarse flags the v1 system editor sets, and differs by
##   rotation (the setter doesn't block in rotation 3, slot F doesn't defend in 2, nobody
##   receives in 6). Compared with SystemValidator.
## - "Detailed" uses the detailed flags, the same in every rotation, plus a position
##   override (slot B attacks right in position 3 in rotation 2). Compared with
##   RoleLineupValidator and the preview, which read the detailed flags in v1.

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const LIBRARY_PATH := "res://_newhierarchy/tests/system/fixtures/v1_system_library.tres"
const EXPECTED_PATH := "res://_newhierarchy/tests/system/fixtures/v1_expected_findings.json"
const SAVE_PATH := "user://test_role_migration.tres"

var expected: Dictionary
var library: SystemLibrary

func before_each() -> void:
	expected = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED_PATH))
	library = ResourceLoader.load(LIBRARY_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)

func after_each() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

## JSON round trip, so ints compare equal to the parsed fixture's floats.
func _plain(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func _editor_system() -> TeamSystem:
	return library.systems[0]

func _detailed_system() -> TeamSystem:
	return library.systems[1]

func test_fixture_is_version_one() -> void:
	check_eq(_editor_system().rotation_roles.size(), 36, "v1 rotation copies loaded")
	check_eq(_detailed_system().rotation_roles.size(), 36)

func test_editor_system_validates_identically() -> void:
	check_eq(_plain(SystemValidator.validate(_editor_system())), expected["editor_system_findings"])

func test_detailed_system_lineup_validates_identically() -> void:
	check_eq(_plain(RoleLineupValidator.validate(_detailed_system())), expected["detailed_lineup_findings"])

func test_detailed_system_previews_identically() -> void:
	var system := _detailed_system()
	for rotation in range(1, 7):
		for phase in ["receive", "set", "attack", "block", "defence"]:
			var rows := []
			for row in RolePreviewResolver.build_phase(rotation, phase, system):
				rows.append([row.slot, row.physical_position, var_to_str(row.target)])
			var key := "%d:%s" % [rotation, phase]
			check_eq(_plain(rows), expected["detailed_preview"][key], key)

func test_detailed_system_becomes_six_roles_and_one_exception() -> void:
	var system := _detailed_system()
	system.initialise_default_roles()
	check_eq(system.rotation_roles.size(), 0, "v1 storage cleared")
	check_eq(system.player_roles.size(), 0)
	check_eq(system.slot_roles.size(), 6)
	check_eq(system.role_for_slot(0).display_name, "Setter")
	check_eq(system.role_for_slot(0).set_priority, Role.SetPriority.PRIMARY)
	check_eq(system.role_for_slot(0).receive_preparation, Role.Preparation.SET_SECOND_BALL)
	check_eq(system.role_for_slot(1).receive_priority, Role.ReceivePriority.PRIMARY)
	check_eq(system.role_for_slot(2).set_priority, Role.SetPriority.EMERGENCY)
	check_eq(system.role_for_slot(3).set_priority, Role.SetPriority.BACKUP)
	check_eq(system.role_for_slot(3).defensive_slot, Role.DefensiveSlot.LEFT)
	check_eq(system.exceptions.size(), 1, "only the position override differs")
	var exception: PlayerRoleException = system.exceptions[0]
	check_eq(exception.slot, 1)
	check_eq(exception.rotations, [2] as Array[int])
	check_eq(exception.changes, {"front_attack_lane": Role.Lane.RIGHT})

func test_editor_system_becomes_roles_plus_rotation_exceptions() -> void:
	var system := _editor_system()
	system.initialise_default_roles()
	var setter := system.role_for_slot(0)
	check_eq(setter.set_priority, Role.SetPriority.PRIMARY)
	check_eq(setter.receive_preparation, Role.Preparation.SET_SECOND_BALL, "v1 'Prepare for next role'")
	check_eq(system.role_for_slot(2).receive_preparation, Role.Preparation.NONE, "v1 'Chill'")
	check_eq(system.role_for_slot(4).front_attack_lane, Role.Lane.CURRENT, "coarse Attack means 'where you are'")
	# Nobody receives in rotation 6: the outsides (B, E) get an exception there. Slot D
	# receives only in the back row, so its role doesn't receive and it needs none.
	var rotation_six := system.exceptions.filter(func(e): return e.rotations.has(6) and e.changes.has("receive_priority"))
	check_eq(rotation_six.map(func(e): return e.slot), [1, 4], "slots B and E stop receiving in rotation 6")
	check_eq(system.role_for_slot(3).receive_priority, Role.ReceivePriority.NONE)
	for exception in system.exceptions:
		check(exception.rotations.size() < 6, "a change in every rotation belongs in the role")

func test_migrated_system_saves_without_version_one_fields() -> void:
	var system := _detailed_system()
	system.initialise_default_roles()
	var before := RoleLineupValidator.validate(system)
	check_eq(ResourceSaver.save(system, SAVE_PATH), OK)
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	for legacy in ["rotation_roles", "player_roles", "designated_receiver", "designated_setter_good_pass", "position_overrides", "set_role"]:
		check(not (legacy + " =") in text, "%s saved" % legacy)
	var loaded: TeamSystem = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	check_eq(RoleLineupValidator.validate(loaded), before, "same findings after reload")
	check_eq(loaded.exceptions.size(), 1)

func test_system_with_only_six_player_roles_migrates() -> void:
	# A v1 system whose 36 copies were never created.
	var system := TeamSystem.new()
	var roles: Array[PlayerRoleDefinition] = []
	for slot in range(6):
		var role := PlayerRoleDefinition.new()
		role.display_name = "Slot %d" % slot
		role.receive = slot != 0
		role.set_role = slot == 0
		role.block = true
		role.designated_front_blocker = slot == 2
		role.block_lane = Role.Lane.MIDDLE if slot == 2 else Role.Lane.NONE
		roles.append(role)
	system.player_roles = roles
	system.initialise_default_roles()
	check_eq(system.exceptions.size(), 0)
	check_eq(system.role_for_slot(0).set_priority, Role.SetPriority.PRIMARY)
	check_eq(system.role_for_slot(1).receive_priority, Role.ReceivePriority.PRIMARY)
	check_eq(system.role_for_slot(1).block_lane, Role.Lane.CURRENT)
	check_eq(system.role_for_slot(2).block_lane, Role.Lane.MIDDLE)
	check_eq(system.role_for_slot(5).display_name, "Slot 5")
