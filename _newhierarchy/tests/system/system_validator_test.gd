extends "res://_newhierarchy/tests/framework/TestCase.gd"

const SystemDefinition = preload("res://_newhierarchy/simulation/system/TeamSystem.gd")
const SystemCatalogue = preload("res://_newhierarchy/simulation/system/SystemLibrary.gd")
const Validator = preload("res://_newhierarchy/simulation/system/SystemValidator.gd")

const SAVE_PATH := "user://test_system_validator.tres"

func after_each() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func test_blank_system_reports_missing_setter() -> void:
	var system := SystemDefinition.new()
	system.initialise_default_roles()
	var findings := Validator.validate(system)
	check_false(findings.is_empty(), "a blank system should produce findings")
	check(findings.any(func(finding): return finding.area == "Set" and finding.rotation == 1),
		"expected a Set finding for rotation 1")

func test_complete_system_has_no_findings() -> void:
	var system := _complete_system()
	check_eq(Validator.validate(system).size(), 0, "findings for a complete system")

func test_catalogue_round_trips_through_resource_saver() -> void:
	var catalogue := SystemCatalogue.new()
	var system := _complete_system()
	system.set_rotation_changes(0, 3, {"set_priority": PlayerRoleDefinition.SetPriority.NONE})
	catalogue.add_system(system)
	check_eq(ResourceSaver.save(catalogue, SAVE_PATH), OK, "save result")
	var loaded = ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	if not check(loaded is SystemCatalogue, "loaded resource should be a SystemCatalogue"):
		return
	check_eq(loaded.systems.size(), 1, "system count")
	check_eq(loaded.systems[0].slot_roles.size(), 6, "slot role count")
	check_eq(loaded.systems[0].exceptions.size(), 1, "exception count")
	check_eq(loaded.systems[0].exceptions[0].changes, {"set_priority": PlayerRoleDefinition.SetPriority.NONE}, "exception survives")
	check_eq(Validator.validate(loaded.systems[0]), Validator.validate(system), "same findings after reload")

func _complete_system() -> TeamSystem:
	var system := SystemDefinition.new()
	system.initialise_default_roles()
	for index in range(6):
		var role := system.role_for_slot(index)
		role.receive_priority = PlayerRoleDefinition.ReceivePriority.PRIMARY
		role.front_attack_lane = PlayerRoleDefinition.Lane.CURRENT
		role.block_lane = PlayerRoleDefinition.Lane.CURRENT
		role.defensive_slot = PlayerRoleDefinition.DefensiveSlot.CURRENT
	system.role_for_slot(0).set_priority = PlayerRoleDefinition.SetPriority.PRIMARY
	return system
