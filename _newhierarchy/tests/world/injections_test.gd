extends "res://_newhierarchy/tests/framework/TestCase.gd"

## W4b: hand-authored athletes, clubs and sponsors placed into a new world.

const NATIONS: Array[String] = ["VAT", "ITA", "ATA"]

func test_the_default_file_puts_its_easter_eggs_in() -> void:
	var world := _world(NATIONS, WorldInjections.DEFAULT_PATH)
	var jesus: AthleteData = null
	for athlete in world.players:
		if athlete.athlete_id == "INJ-vatican-jesus":
			jesus = athlete
	check(jesus != null, "Vatican Jesus is in the world")
	if jesus == null:
		return
	check_eq(jesus.nationality_id, "VAT", "a Vatican player")
	check(jesus.presentation_tags.has("block_crucifix"), "who blocks crucifixion-style (for R5)")
	check_eq(jesus.block, 95.0, "with the file's ratings")
	var in_club := false
	for club in world.clubs:
		if club.nation_id == "VAT" and club.team.match_players.has(jesus):
			in_club = true
			check_eq(club.tier, 0, "at a top-tier Vatican club")
	check(in_club, "playing for a club")
	check(world.national_team_by_nation["VAT"].match_players.has(jesus), "and picked for his country")
	check(world.sponsors.any(func(s: Dictionary) -> bool: return s.get("name") == "Venus Packaging" and bool(s.get("default", false))),
		"Venus Packaging is the default sponsor")

func test_clubs_are_renamed_and_squads_stay_full() -> void:
	var world := _world(["ITA"], "")
	var squad_sizes := {}
	for club in world.clubs:
		squad_sizes[club.id] = club.team.match_players.size()
	var free_before := world.free_agent_players.size()
	var report := WorldInjections.apply(world, {
		"clubs": [{"nation": "ITA", "tier": 0, "index": 0, "name": "Penguins"}],
		"athletes": [
			{"id": "backer-1", "first_name": "Ada", "last_name": "Backer", "nation": "ITA", "skill": 40, "club": "Penguins"},
			{"id": "backer-2", "first_name": "Bo", "last_name": "Backer", "nation": "ITA", "free_agent": true},
			{"id": "elsewhere", "first_name": "No", "last_name": "Body", "nation": "BRA"},
		]}, {}, world.generation_settings.squad_size)
	check_eq((report["clubs"] as Array).size(), 1, "one club renamed")
	var penguins: ClubData = null
	for club in world.clubs:
		if club.name == "Penguins":
			penguins = club
	check(penguins != null and penguins.team.team_name == "Penguins", "the club and its team carry the new name")
	check(penguins.team.match_players.any(func(a: AthleteData) -> bool: return a.athlete_id == "INJ-backer-1"), "the backer joined the named club")
	check_eq(penguins.team.match_players.size(), int(squad_sizes[penguins.id]), "the squad stayed the same size")
	check_eq(world.free_agent_players.size(), free_before + 2, "the weakest went to the free agents, with the free-agent backer")
	check((report["skipped"] as Array).has("athlete elsewhere"), "a nation not in the world is skipped")

func test_the_same_entry_gives_the_same_athlete() -> void:
	var spec := {"id": "x", "first_name": "Same", "last_name": "Each Time", "nation": "ITA", "age": 22, "ratings": {"spike": 88}}
	var one := WorldInjections.make_athlete(spec)
	var two := WorldInjections.make_athlete(spec)
	check_eq(one.serve, two.serve, "drawn from the same seed")
	check_eq(one.birth_date, two.birth_date, "same birth date")
	check_eq(one.spike, 88.0, "override applied")

func _world(nations: Array, path: String) -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(nations)
	world.generation_settings.injections_path = path
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	SimulationDirector.new().generate_game_world(world, rng)
	return world
