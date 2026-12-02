extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5i: editing a system as roles plus exceptions. Changing a slot's role applies in
## every rotation; per-rotation edits stay exceptions; a rotation can be reset; a slot can
## start from a built-in template. Then the same through the system editor scene.

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")
const Phase = RoleException.Phase

func test_role_changes_apply_in_every_rotation() -> void:
	var system := RoleTemplates.five_one_system()
	system.set_role_changes(0, {"block_lane": Role.Lane.MIDDLE, "defensive_slot": Role.DefensiveSlot.LEFT})
	check_eq(system.role_for_slot(0).block_lane, Role.Lane.MIDDLE)
	for rotation in range(1, 7):
		var defence := system.instructions_for(0, rotation, Phase.DEFENCE)
		check_eq(defence.block_lane, Role.Lane.MIDDLE, "rotation %d" % rotation)
		check_eq(defence.defensive_slot, Role.DefensiveSlot.LEFT, "rotation %d" % rotation)

func test_role_changes_drop_exceptions_that_now_repeat_the_role() -> void:
	var system := RoleTemplates.five_one_system()
	var before := system.exceptions.size()
	system.set_rotation_changes(2, 3, {"receive_priority": Role.ReceivePriority.PRIMARY})
	check_eq(system.exceptions.size(), before + 1)
	system.set_role_changes(2, {"receive_priority": Role.ReceivePriority.PRIMARY})
	check_eq(system.exceptions.size(), before, "the rotation exception is now redundant")

func test_resetting_a_rotation_removes_its_exceptions() -> void:
	var system := RoleTemplates.five_one_system()
	# The outside (slot 1) holds the right side in rotation 1 by a built-in exception.
	check(not system.overridden_fields(1, 1, Phase.ALL).is_empty())
	system.set_rotation_changes(1, 1, {"set_priority": Role.SetPriority.BACKUP})
	system.clear_rotation_changes(1, 1)
	check_eq(system.overridden_fields(1, 1, Phase.ALL), [] as Array[String])
	check_eq(system.instructions_for(1, 1).front_attack_lane, Role.Lane.LEFT, "plays the role: left")
	# An exception covering several rotations keeps the others.
	var multi := PlayerRoleException.new()
	multi.slot = 2
	multi.rotations = [2, 3]
	multi.changes = {"can_dump": true}
	system.exceptions.append(multi)
	system.clear_rotation_changes(2, 2)
	check_eq(multi.rotations, [3] as Array[int])

func test_a_slot_can_start_from_a_template() -> void:
	var system := RoleTemplates.five_one_system()
	system.use_template(3, RoleTemplates.SETTER_ID)
	check_eq(system.role_for_slot(3).id, RoleTemplates.SETTER_ID)
	check_eq(system.role_for_slot(3).set_priority, Role.SetPriority.PRIMARY)
	system.use_template(3, "no-such-template")
	check_eq(system.role_for_slot(3).id, RoleTemplates.SETTER_ID, "unknown ids are ignored")

func test_overridden_fields_name_what_a_rotation_changes() -> void:
	var system := RoleTemplates.five_one_system()
	check(system.overridden_fields(1, 1, Phase.RECEIVE).has("front_attack_lane"), "outside holds right in rotation 1")
	check_eq(system.overridden_fields(1, 2, Phase.RECEIVE), [] as Array[String])
	check(system.overridden_fields(0, 3).has("front_attack_lane"), "setter attacks right from 3")

# --- the system editor scene ---
# Scenes need a running scene tree, which the test runner doesn't have while it runs
# tests, so a probe drives the editor in a separate Godot process.

const EDITOR_PROBE := "res://_newhierarchy/tests/framework/system_editor_probe.gd"

func test_system_editor_edits_roles_and_exceptions() -> void:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", EDITOR_PROBE], output, true)
	var text := "\n".join(output)
	for line in text.split("\n"):
		if line.contains("EDITOR_CHECK_FAILED") or line.contains("SCRIPT ERROR"):
			fail(line.strip_edges())
	check_eq(code, 0, "probe exit code")
	check(text.contains("EDITOR_PROBE_DONE"), "the probe ran to the end")
