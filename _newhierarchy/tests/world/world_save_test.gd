extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P1: the whole world saved and loaded. A loaded world holds the same athletes, teams,
## clubs, leagues and circuits, shares athletes the same way, and plays on exactly as the
## world that never saved: the same domestic season and the same year end.

const NATIONS: Array[String] = ["ITA", "POL", "BRA", "USA", "JPN", "VAT"]
const PATH := "user://world_save_test.res"

func test_save_load_and_play_on_as_if_never_saved() -> void:
	var original := _world()
	check_eq(WorldSave.save_to(original, PATH), OK, "saved")
	var loaded := WorldSave.load_from(PATH)
	check(loaded != null, "loaded")
	if loaded == null:
		return
	check_eq(loaded.players.size(), original.players.size(), "every athlete")
	check_eq(loaded.free_agent_players.size(), original.free_agent_players.size(), "every free agent")
	check_eq(loaded.clubs.size(), original.clubs.size(), "every club")
	check_eq(loaded.leagues.size(), original.leagues.size(), "every league")
	check_eq(loaded.timeout_effect.effect_pp, original.timeout_effect.effect_pp, "the hidden timeout effect")
	check_eq(loaded.international_circuit.to_dict(), original.international_circuit.to_dict(), "the international circuit")
	check_eq(loaded.club_circuit.to_dict(), original.club_circuit.to_dict(), "the club circuit")
	for i in range(original.players.size()):
		if not _same_athlete(original.players[i], loaded.players[i]):
			check(false, "athlete %s differs after loading" % original.players[i].athlete_id)
			break
	# Shared, not copied: a club's player is the same object as in the world's list.
	var club: ClubData = loaded.clubs[0]
	check(loaded.players.has(club.team.match_players[0]), "squads share the world's athletes")
	check(club.team.team_strategy.team_data == club.team, "the strategy knows its team again")
	var nation_team: TeamData = loaded.national_team_by_nation["ITA"]
	for athlete in nation_team.match_players:
		check(loaded.players.has(athlete), "national teams share them too")
	# Play on: a season and a year end, from the original and from the loaded world.
	var season_a := SeasonRunner.new().run(original, SeasonRunner.quick_play(original, 77)).duplicate(true)
	var season_b := SeasonRunner.new().run(loaded, SeasonRunner.quick_play(loaded, 77)).duplicate(true)
	check_eq(season_b, season_a, "the same season")
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 8
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 8
	AthleteLifecycle.run_year(original, 2026, rng_a)
	AthleteLifecycle.run_year(loaded, 2026, rng_b)
	check_eq(_fingerprint(loaded), _fingerprint(original), "the same year end")
	# And it saves again to the same thing.
	check_eq(WorldSave.create(WorldSave.restore(WorldSave.create(loaded))).world.hash(), WorldSave.create(loaded).world.hash(),
		"a second round trip changes nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func test_an_old_save_loads_as_an_empty_world() -> void:
	var old := WorldSaveData.new()
	old.version = 0
	old.gender = RulesProfile.Gender.WOMEN
	var world := WorldSave.restore(old)
	check_eq(world.gender, RulesProfile.Gender.WOMEN, "keeps what it had")
	check(world.clubs.is_empty() and world.players.is_empty(), "and nothing else")
	check_eq(old.version, WorldSaveData.VERSION, "migrated")

## Teams playing an unchanged built-in system are saved as its id and rebuilt; a changed
## or custom system is saved whole; and the world keeps its systems while saving.
func test_built_in_systems_are_saved_by_id() -> void:
	var world := _world()
	var custom := RoleTemplates.five_one_system()
	custom.display_name = "Our 5-1"
	world.clubs[0].team.active_system = custom
	world.clubs[1].team.active_system = RoleTemplates.six_two_system()
	var plain: TeamSystem = world.clubs[2].team.active_system
	check_eq(WorldSave.save_to(world, PATH), OK, "saved")
	check(world.clubs[2].team.active_system == plain, "the world keeps its systems")
	var loaded := WorldSave.load_from(PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check_eq(loaded.clubs[0].team.active_system.display_name, "Our 5-1", "a changed built-in is kept whole")
	check_eq(loaded.clubs[1].team.active_system.to_dict(), RoleTemplates.six_two_system().to_dict(), "a built-in 6-2 is rebuilt")
	check_eq(loaded.clubs[2].team.active_system.to_dict(), plain.to_dict(), "and the 5-1")
	check(loaded.clubs[2].team.active_system != loaded.clubs[3].team.active_system, "each team its own copy")

func _world() -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(NATIONS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	SimulationDirector.new().generate_game_world(world, rng)
	world.international_circuit = InternationalCircuit.new()
	world.international_circuit.run_year(world, 2025, InternationalCircuit.quick_play(world, 3), rng)
	var domestic := SeasonRunner.new().run(world, SeasonRunner.quick_play(world, 4)).duplicate(true)
	world.club_circuit = ClubCircuit.new()
	world.club_circuit.run_year(world, 2025, domestic, SeasonRunner.quick_play(world, 5), rng)
	return world

static func _same_athlete(a: AthleteData, b: AthleteData) -> bool:
	for property in a.get_property_list():
		if property["usage"] & PROPERTY_USAGE_STORAGE and property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property["name"]
			if a.get(name) != b.get(name):
				return false
	return true

static func _fingerprint(world: SimulationWorldState) -> Array:
	var rows: Array = []
	for athlete in world.players:
		rows.append([athlete.athlete_id, snappedf(athlete.overall(), 0.0001)])
	for club in world.clubs:
		rows.append([club.id, club.team.match_players.map(func(a: AthleteData) -> String: return a.athlete_id)])
	for nation_id in world.national_team_by_nation:
		rows.append([nation_id, (world.national_team_by_nation[nation_id] as TeamData).match_players.map(
			func(a: AthleteData) -> String: return a.athlete_id)])
	return rows
