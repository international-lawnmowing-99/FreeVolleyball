class_name WorldSave
extends RefCounted

## Saving and loading a whole world (P1). `create()` turns a SimulationWorldState into a
## WorldSaveData; `restore()` builds a fresh SimulationWorldState from one. Save it with
## `write(save, "user://….res")` (binary: floats are kept exactly) and load it with
## `ResourceLoader.load()`; `save_to()` and `load_from()` do both.
##
## Kept: the generation settings, every athlete, every team (squad, court order, bench,
## strategy and system), clubs, league tiers with their formats, national teams, the
## international and club circuits, sponsors, each club's identity (U7) and the hidden per-save values. Not yet: a
## calendar and a match in progress (the world has neither; MatchSaveData records a
## finished match), and a policy for keeping replays (C1/G2 decide where they live).

static func create(world: SimulationWorldState) -> WorldSaveData:
	var save := WorldSaveData.new()
	save.gender = world.gender
	save.timeout_effect = world.timeout_effect
	var athletes := {}
	var order: Array[AthleteData] = []
	var add := func(list: Array) -> void:
		for athlete in list:
			if athlete != null and not athletes.has(athlete):
				athletes[athlete] = order.size()
				order.append(athlete)
	add.call(world.players)
	add.call(world.free_agent_players)
	add.call(world.retired_players)
	var team_index := {}
	var teams: Array[TeamData] = []
	var add_team := func(team: TeamData) -> int:
		if team == null:
			return -1
		if not team_index.has(team):
			team_index[team] = teams.size()
			teams.append(team)
			add.call(team.match_players)
			add.call(team.court_players)
			add.call(team.bench_players)
		return team_index[team]
	var clubs: Array = []
	for club in world.clubs:
		clubs.append({"id": club.id, "name": club.name, "nation_id": club.nation_id, "tier": club.tier,
			"reputation": club.reputation, "budget": club.budget, "facilities": club.facilities, "balance": club.balance,
			"stadium_capacity": club.stadium_capacity, "sponsor": club.sponsor.duplicate(true), "form": club.form.duplicate(),
			"training_plan": club.training_plan.duplicate(), "training_overrides": club.training_overrides.duplicate(true),
			"ledger": Ledger.to_dict(club), "team": add_team.call(club.team),
			"identity": club.identity.to_dict() if club.identity != null else {}})
	var leagues: Array = []
	for league in world.leagues:
		leagues.append({"id": league.id, "nation_id": league.nation_id, "tier": league.tier,
			"clubs": league.clubs.map(func(club: ClubData) -> String: return club.id),
			"format": league.format, "foreign_player_cap": league.foreign_player_cap,
			"promotion_places": league.promotion_places, "transfer_windows": league.transfer_windows.duplicate(true)})
	var national := {}
	for nation_id in world.national_team_by_nation:
		national[nation_id] = add_team.call(world.national_team_by_nation[nation_id])
	var extra_national: Array = []
	for team in world.national_teams:
		extra_national.append(add_team.call(team))
	var professional: Array = []
	for team in world.professional_teams:
		professional.append(add_team.call(team))
	save.athletes = order
	save.teams = teams
	save.world = {
		"settings": _settings_to_dict(world.generation_settings),
		"players": _ids(world.players), "free_agents": _ids(world.free_agent_players),
		"retired": _ids(world.retired_players),
		"clubs": clubs, "leagues": leagues, "national_team_by_nation": national,
		"national_teams": extra_national, "professional_teams": professional,
		"international_circuit": world.international_circuit.to_dict() if world.international_circuit != null else {},
		"club_circuit": world.club_circuit.to_dict() if world.club_circuit != null else {},
		"sponsors": world.sponsors.duplicate(true),
		"managers": world.managers.map(func(manager: ManagerData) -> Dictionary: return manager.to_dict()),
		"manager_of": world.manager_of.duplicate(),
		"loans": world.loans.duplicate(true),
		"late_registrations": world.late_registrations.duplicate(true),
		"suspensions": world.suspensions.duplicate(true),
		"national_duty": world.national_duty.duplicate(true),
		"window_signings": world.window_signings.duplicate(),
	}
	return save

static func restore(save: WorldSaveData) -> SimulationWorldState:
	migrate(save)
	var world := SimulationWorldState.new()
	world.gender = save.gender
	world.timeout_effect = save.timeout_effect
	var data: Dictionary = save.world
	world.generation_settings = _settings_from_dict(data.get("settings", {}))
	world.nations = NationCatalogue.load_default()
	var by_id := {}
	for athlete in save.athletes:
		by_id[athlete.athlete_id] = athlete
	world.players.assign(_athletes(data.get("players", []), by_id))
	world.free_agent_players.assign(_athletes(data.get("free_agents", []), by_id))
	world.retired_players.assign(_athletes(data.get("retired", []), by_id))
	var builtin: Dictionary = data.get("builtin_systems", {})
	for index in range(save.teams.size()):
		var team: TeamData = save.teams[index]
		if team.active_system == null and builtin.has(str(index)):
			team.active_system = builtin_system(str(builtin[str(index)]))
		relink_team(team)
	var clubs_by_id := {}
	for entry in data.get("clubs", []):
		var club := ClubData.new()
		club.id = str(entry["id"])
		club.name = str(entry["name"])
		club.nation_id = str(entry["nation_id"])
		club.tier = int(entry["tier"])
		club.reputation = float(entry["reputation"])
		club.budget = float(entry["budget"])
		club.facilities = float(entry["facilities"])
		club.balance = float(entry.get("balance", 0.0))
		club.stadium_capacity = int(entry.get("stadium_capacity", 0))
		club.sponsor = (entry.get("sponsor", {}) as Dictionary).duplicate(true)
		club.form = (entry.get("form", []) as Array).map(func(result: Variant) -> int: return int(result))
		club.training_plan = (entry.get("training_plan", {}) as Dictionary).duplicate()
		club.training_overrides = (entry.get("training_overrides", {}) as Dictionary).duplicate(true)
		Ledger.from_dict(club, entry.get("ledger", {}))
		club.team = save.teams[int(entry["team"])]
		if not (entry.get("identity", {}) as Dictionary).is_empty():
			club.identity = ClubIdentity.from_dict(entry["identity"])
		world.clubs.append(club)
		clubs_by_id[club.id] = club
	# U7: a save from before club identity gets it generated, the same on every load (the
	# world's seed isn't saved, so from seed 0 and the nation ids).
	ClubIdentity.assign(world.clubs, 0)
	for entry in data.get("leagues", []):
		var league := LeagueData.new()
		league.id = str(entry["id"])
		league.nation_id = str(entry["nation_id"])
		league.tier = int(entry["tier"])
		for club_id in entry["clubs"]:
			league.clubs.append(clubs_by_id[club_id])
		league.format = entry["format"]
		league.foreign_player_cap = int(entry["foreign_player_cap"])
		league.promotion_places = int(entry["promotion_places"])
		league.transfer_windows = (entry["transfer_windows"] as Array).duplicate(true) if entry.has("transfer_windows") \
			else TransferWindows.for_nation(league.nation_id)
		world.leagues.append(league)
		if not world.leagues_by_nation.has(league.nation_id):
			var nation_leagues: Array[LeagueData] = []
			world.leagues_by_nation[league.nation_id] = nation_leagues
		world.leagues_by_nation[league.nation_id].append(league)
	var national: Dictionary = data.get("national_team_by_nation", {})
	for nation_id in national:
		world.national_team_by_nation[nation_id] = save.teams[int(national[nation_id])]
	for index in data.get("national_teams", []):
		world.national_teams.append(save.teams[int(index)])
	for index in data.get("professional_teams", []):
		world.professional_teams.append(save.teams[int(index)])
	if not (data.get("international_circuit", {}) as Dictionary).is_empty():
		world.international_circuit = InternationalCircuit.from_dict(data["international_circuit"])
	if not (data.get("club_circuit", {}) as Dictionary).is_empty():
		world.club_circuit = ClubCircuit.from_dict(data["club_circuit"])
	for sponsor in data.get("sponsors", []):
		world.sponsors.append((sponsor as Dictionary).duplicate(true))
	for manager in data.get("managers", []):
		world.managers.append(ManagerData.from_dict(manager))
	world.manager_of = (data.get("manager_of", {}) as Dictionary).duplicate()
	world.loans.assign((data.get("loans", []) as Array).duplicate(true))
	world.late_registrations.assign((data.get("late_registrations", []) as Array).duplicate(true))
	world.window_signings = (data.get("window_signings", {}) as Dictionary).duplicate()
	world.suspensions.assign((data.get("suspensions", []) as Array).duplicate(true))
	world.national_duty.assign((data.get("national_duty", []) as Array).duplicate(true))
	Registrations.restore(world)
	Suspensions.restore(world)
	NationalDuty.restore(world)
	Injuries.restore(world)
	return world

static func save_to(world: SimulationWorldState, path: String) -> Error:
	return write(create(world), path)

## Writes `save` to `path`. A team playing an unchanged built-in system (the 5-1, 6-2 or
## 4-2, as RoleTemplates makes them) is saved as the system's id, rebuilt on loading: those
## copies were most of a world save (P1). The teams keep their systems; they are only taken
## off while the file is written.
static func write(save: WorldSaveData, path: String) -> Error:
	var builtin := {}
	var taken := {}
	var fresh := {}
	for id in [RoleTemplates.FIVE_ONE_ID, RoleTemplates.SIX_TWO_ID, RoleTemplates.FOUR_TWO_ID]:
		fresh[id] = builtin_system(id).to_dict()
	for index in range(save.teams.size()):
		var team: TeamData = save.teams[index]
		var system := team.active_system
		# to_dict() leaves out the tactical positions, which nothing edits yet.
		if system != null and fresh.has(system.id) and system.to_dict() == fresh[system.id]:
			builtin[str(index)] = system.id
			taken[index] = system
			team.active_system = null
	save.world["builtin_systems"] = builtin
	var error := ResourceSaver.save(save, path)
	for index in taken:
		save.teams[index].active_system = taken[index]
	save.world.erase("builtin_systems")
	return error

## A fresh copy of the built-in system with `id` that a save may name instead of keeping
## (write()), or null for any other id.
static func builtin_system(id: String) -> TeamSystem:
	match id:
		RoleTemplates.FIVE_ONE_ID:
			return RoleTemplates.five_one_system()
		RoleTemplates.SIX_TWO_ID:
			return RoleTemplates.six_two_system()
		RoleTemplates.FOUR_TWO_ID:
			return RoleTemplates.four_two_system()
	return null

static func load_from(path: String) -> SimulationWorldState:
	var save: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if not save is WorldSaveData:
		push_error("WorldSave: %s is not a world save" % path)
		return null
	return restore(save)

## Brings an older save up to WorldSaveData.VERSION. Version 0 (before P1) held only the
## hidden values and the gender: it loads as an empty world with those.
static func migrate(save: WorldSaveData) -> void:
	if save.version < 1:
		save.version = 1

## A loaded team's strategy doesn't know its team (the link isn't saved): put it back,
## and give the strategy the team's system as TeamData._init does.
static func relink_team(team: TeamData) -> void:
	if team.team_strategy == null:
		team.team_strategy = TeamStrategy.new(team)
	team.team_strategy.team_data = team
	if team.active_system == null:
		team.active_system = RoleTemplates.five_one_system()
	team.active_system.initialise_default_roles()
	team.team_strategy.configure_system(team.active_system)

static func _ids(list: Array) -> Array:
	return list.map(func(athlete: AthleteData) -> String: return athlete.athlete_id)

static func _athletes(ids: Array, by_id: Dictionary) -> Array:
	var list: Array = []
	for id in ids:
		list.append(by_id[id])
	return list

static func _settings_to_dict(settings: WorldGenerationSettings) -> Dictionary:
	if settings == null:
		return {}
	return {"scale": settings.scale, "nation_ids": settings.nation_ids.duplicate(), "squad_size": settings.squad_size,
		"max_teams_per_tier": settings.max_teams_per_tier, "min_teams_per_tier": settings.min_teams_per_tier,
		"max_tiers": settings.max_tiers, "foreign_player_cap": settings.foreign_player_cap,
		"abroad_share": settings.abroad_share, "gender": int(settings.gender),
		"national_squad_size": settings.national_squad_size, "injections_path": settings.injections_path}

static func _settings_from_dict(data: Dictionary) -> WorldGenerationSettings:
	if data.is_empty():
		return null
	var settings := WorldGenerationSettings.new()
	settings.scale = float(data["scale"])
	settings.nation_ids.assign(data["nation_ids"])
	settings.squad_size = int(data["squad_size"])
	settings.max_teams_per_tier = int(data["max_teams_per_tier"])
	settings.min_teams_per_tier = int(data["min_teams_per_tier"])
	settings.max_tiers = int(data["max_tiers"])
	settings.foreign_player_cap = int(data["foreign_player_cap"])
	settings.abroad_share = float(data["abroad_share"])
	settings.gender = int(data["gender"]) as RulesProfile.Gender
	settings.national_squad_size = int(data["national_squad_size"])
	settings.injections_path = str(data["injections_path"])
	return settings
