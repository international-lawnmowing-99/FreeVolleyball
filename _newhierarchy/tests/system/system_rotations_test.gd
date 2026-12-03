extends "res://_newhierarchy/tests/framework/TestCase.gd"

## ROADMAP M5's criterion: the 5-1, 6-2 and 4-2 systems the editor offers produce
## different, valid rotations. In every rotation: who sets (front or back row) and how
## many front-row hitters the setter has.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

func _match_for(system: TeamSystem) -> TeamMatchData:
	var kinds: Array[String] = []
	for slot in range(6):
		kinds.append(system.role_for_slot(slot).id)
	var team_data := F.team(kinds)
	team_data.active_system = system
	team_data.team_strategy.configure_system(system)
	return F.match_data(team_data)

## Per rotation: [the setter's court position, front-row attack options besides them].
func _signature(system: TeamSystem) -> Array:
	var tmd := _match_for(system)
	var rotations: Array = []
	for _rotation in range(6):
		var setter := RoleResolver.setter_for(tmd)
		var hitters := 0
		for player in tmd.court_players:
			if player != setter and CourtCoordinateSystem.is_front_court(player.rotation_position) \
					and TeamAttackStrategy.can_attack(player, tmd):
				hitters += 1
		rotations.append([setter.rotation_position, hitters])
		tmd.rotate_on_sideout()
	return rotations

func test_the_editor_offers_the_three_systems() -> void:
	var ids := RoleTemplates.systems().map(func(system): return system.id)
	check_eq(ids, [RoleTemplates.FIVE_ONE_ID, RoleTemplates.SIX_TWO_ID, RoleTemplates.FOUR_TWO_ID])

func test_every_system_is_valid() -> void:
	for system in RoleTemplates.systems():
		check_eq(SystemValidator.validate(system), [] as Array[Dictionary], "%s: no advice" % system.display_name)
		for finding in RoleLineupValidator.validate(system):
			check(finding.level != "Error", "%s rotation %d: %s" % [system.display_name, finding.rotation, finding.message])

func test_five_one_setter_goes_round_the_court() -> void:
	var rotations := _signature(RoleTemplates.five_one_system())
	var positions := rotations.map(func(entry): return entry[0])
	positions.sort()
	check_eq(positions, [1, 2, 3, 4, 5, 6], "one setter in every position")
	for entry in rotations:
		check_eq(entry[1], 2 if CourtCoordinateSystem.is_front_court(entry[0]) else 3, "hitters with the setter in %d" % entry[0])

func test_six_two_always_sets_from_the_back_with_three_hitters() -> void:
	for entry in _signature(RoleTemplates.six_two_system()):
		check(not CourtCoordinateSystem.is_front_court(entry[0]), "setter in %d" % entry[0])
		check_eq(entry[1], 3)

func test_four_two_always_sets_from_the_front_with_two_hitters() -> void:
	for entry in _signature(RoleTemplates.four_two_system()):
		check(CourtCoordinateSystem.is_front_court(entry[0]), "setter in %d" % entry[0])
		check_eq(entry[1], 2)

func test_the_three_systems_differ() -> void:
	var signatures := RoleTemplates.systems().map(func(system): return _signature(system))
	check(signatures[0] != signatures[1] and signatures[1] != signatures[2] and signatures[0] != signatures[2])

func test_the_six_two_preview_draws_one_setter() -> void:
	for rotation in range(1, 7):
		var at_window := 0
		var system := RoleTemplates.six_two_system()
		for row in RolePreviewResolver.build_phase(rotation, "set", system):
			if row.target == system.tactical_positions.setter_target:
				at_window += 1
		check_eq(at_window, 1, "rotation %d" % rotation)
