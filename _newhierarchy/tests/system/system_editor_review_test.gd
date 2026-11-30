extends "res://_newhierarchy/tests/framework/TestCase.gd"

const SystemDefinition = preload("res://_newhierarchy/simulation/system/TeamSystem.gd")
const SystemCatalogue = preload("res://_newhierarchy/simulation/system/SystemLibrary.gd")
const Validator = preload("res://_newhierarchy/simulation/system/SystemValidator.gd")

func test_five_one_and_four_two_are_valid() -> void:
	check_eq(Validator.validate(_complete_system(1)).size(), 0, "5-1 findings")
	check_eq(Validator.validate(_complete_system(2)).size(), 0, "4-2 findings")

func test_unusual_but_legal_system_is_valid() -> void:
	var bizarre := _complete_system(1)
	bizarre.role_for(1, 0).receive = false
	bizarre.role_for(1, 0).attack = true
	bizarre.role_for(1, 1).set_role = true
	bizarre.role_for(1, 1).receive = false
	bizarre.role_for(1, 1).attack = true
	check_eq(Validator.validate(bizarre).size(), 0, "findings")

func test_roles_are_independent_per_rotation() -> void:
	var system := _complete_system(1)
	system.role_for(1, 0).receive = false
	system.role_for(2, 0).receive = true
	check(system.role_for(1, 0).receive != system.role_for(2, 0).receive,
		"rotation 1 and rotation 2 roles should be separate objects")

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
	edited.role_for(1, 0).receive = false
	catalogue.add_or_replace(edited)
	check_eq(catalogue.find_system(original.id).guide_text, "Edited copy", "replaced guide text")
	check(original.guide_text != "Edited copy", "original should be untouched")

	var saved_copy: TeamSystem = edited.duplicate_system()
	saved_copy.guide_text = "Saved as copy"
	catalogue.add_or_replace(saved_copy)
	check(saved_copy.id != edited.id, "copy should get a new id")
	check_eq(catalogue.find_system(edited.id).guide_text, "Edited copy", "edited system kept")
	check_eq(catalogue.find_system(saved_copy.id).guide_text, "Saved as copy", "copy stored")
	check(saved_copy.role_for(1, 0) != edited.role_for(1, 0), "copy should not share role objects")

func _complete_system(setter_count: int) -> TeamSystem:
	var system := SystemDefinition.new()
	system.initialise_default_roles()
	for rotation in range(1, 7):
		for index in range(6):
			var role := system.role_for(rotation, index)
			role.receive = true
			role.attack = true
			role.block = true
			role.defend = true
		for index in range(setter_count):
			system.role_for(rotation, index).set_role = true
	return system
