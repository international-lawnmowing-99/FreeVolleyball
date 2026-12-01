extends "res://_newhierarchy/tests/framework/TestCase.gd"

const SystemDefinition = preload("res://_newhierarchy/simulation/system/TeamSystem.gd")
const SystemCatalogue = preload("res://_newhierarchy/simulation/system/SystemLibrary.gd")
const Validator = preload("res://_newhierarchy/simulation/system/SystemValidator.gd")

func test_five_one_and_four_two_are_valid() -> void:
	check_eq(Validator.validate(_complete_system(1)).size(), 0, "5-1 findings")
	check_eq(Validator.validate(_complete_system(2)).size(), 0, "4-2 findings")

func test_unusual_but_legal_system_is_valid() -> void:
	var bizarre := _complete_system(1)
	bizarre.set_rotation_changes(0, 1, {"receive_priority": PlayerRoleDefinition.ReceivePriority.NONE, "set_priority": PlayerRoleDefinition.SetPriority.NONE})
	bizarre.set_rotation_changes(1, 1, {"set_priority": PlayerRoleDefinition.SetPriority.PRIMARY, "receive_priority": PlayerRoleDefinition.ReceivePriority.NONE})
	check_eq(Validator.validate(bizarre).size(), 0, "findings")

func test_rotation_changes_apply_only_to_that_rotation() -> void:
	# v1 kept 36 independent copies; v2 keeps one role per slot and records a
	# per-rotation edit as an exception.
	var system := _complete_system(1)
	system.set_rotation_changes(0, 1, {"receive_priority": PlayerRoleDefinition.ReceivePriority.NONE})
	check(not PlayerRoleDefinition.has_responsibility(system.instructions_for(0, 1), "receive"), "rotation 1 changed")
	check(PlayerRoleDefinition.has_responsibility(system.instructions_for(0, 2), "receive"), "rotation 2 unchanged")
	check(PlayerRoleDefinition.has_responsibility(system.role_for_slot(0).behaviours(), "receive"), "role unchanged")

func test_blank_system_warns_in_every_area() -> void:
	var blank := SystemDefinition.new()
	blank.initialise_default_roles()
	check_eq(Validator.validate(blank).size(), 30, "warning count (5 areas x 6 rotations)")

func test_catalogue_replace_and_save_as_copy() -> void:
	var catalogue := SystemCatalogue.new()
	var original := _complete_system(1)
	catalogue.add_system(original)

	var edited := original.duplicate(true)
	edited.guide_text = "Edited copy"
	edited.set_rotation_changes(0, 1, {"receive_priority": PlayerRoleDefinition.ReceivePriority.NONE})
	catalogue.add_or_replace(edited)
	check_eq(catalogue.find_system(original.id).guide_text, "Edited copy", "replaced guide text")
	check(original.guide_text != "Edited copy", "original should be untouched")

	var saved_copy: TeamSystem = edited.duplicate_system()
	saved_copy.guide_text = "Saved as copy"
	catalogue.add_or_replace(saved_copy)
	check(saved_copy.id != edited.id, "copy should get a new id")
	check_eq(catalogue.find_system(edited.id).guide_text, "Edited copy", "edited system kept")
	check_eq(catalogue.find_system(saved_copy.id).guide_text, "Saved as copy", "copy stored")
	check(saved_copy.role_for_slot(0) != edited.role_for_slot(0), "copy should not share role objects")
	check(saved_copy.exceptions[0] != edited.exceptions[0], "copy should not share exceptions")

## Everyone receives, attacks, blocks and defends where they stand; the first
## `setter_count` slots also set.
func _complete_system(setter_count: int) -> TeamSystem:
	var system := SystemDefinition.new()
	system.initialise_default_roles()
	for index in range(6):
		var role := system.role_for_slot(index)
		role.receive_priority = PlayerRoleDefinition.ReceivePriority.PRIMARY
		role.front_attack_lane = PlayerRoleDefinition.Lane.CURRENT
		role.back_attack_lane = PlayerRoleDefinition.Lane.CURRENT
		role.block_lane = PlayerRoleDefinition.Lane.CURRENT
		role.defensive_slot = PlayerRoleDefinition.DefensiveSlot.CURRENT
		if index < setter_count:
			role.set_priority = PlayerRoleDefinition.SetPriority.PRIMARY
	return system
