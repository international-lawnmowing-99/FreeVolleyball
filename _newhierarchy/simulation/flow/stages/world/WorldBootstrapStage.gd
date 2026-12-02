class_name WorldBootstrapStage
extends RefCounted

var event_log: SimulationEventLog

func _init(_log: SimulationEventLog) -> void:
	event_log = _log

## `rng` is the new game's RNG. Without one, the hidden per-save values are
## left undrawn (debug flows), since the sim never seeds its own randomness.
func create_initial_world(world: SimulationWorldState, rng: RandomNumberGenerator = null) -> void:
	event_log.log("world", "Initial world creation started.")
	if rng != null:
		world.ensure_hidden_traits(rng)
	if world.generation_settings != null:
		# W2–W5: nations, athletes, clubs, leagues, rosters and national teams.
		if world.nations == null:
			world.nations = NationCatalogue.load_default()
		var seed_value := rng.randi() if rng != null else 0
		WorldGenerator.new().generate(world, world.generation_settings, seed_value)
		event_log.log("world", "Generated %d athletes, %d clubs in %d leagues, %d national teams." % [
			world.players.size(), world.clubs.size(), world.leagues.size(), world.national_teams.size()])
	generate_professional_athletes(world)
	generate_professional_teams(world)
	for team in world.professional_teams:
		assign_team_strategic_preferences(team)
		negotiate_contracts(team, world.free_agent_players)
		#apply_international_player_limits(team)
		#finalise_roster(team)
		allocate_team_budget(team)
	event_log.log("world", "Initial world creation completed.")

func generate_professional_athletes(_world: SimulationWorldState) -> void:
	event_log.log("world", "Generating professional athletes distributed around the world.")
	# TODO: Create athletes with nationality, age, current ability, potential, and location.
	# TODO: Add athletes to world.players and world.free_agent_players.

func generate_professional_teams(_world: SimulationWorldState) -> void:
	event_log.log("world", "Generating professional teams.")
	# TODO: Create professional teams, leagues, budgets, and operating context.
	# TODO: Add teams to world.professional_teams.

func assign_team_strategic_preferences(team: TeamData) -> void:
	event_log.log("world", "Assigning team and coach strategic preferences.", team)
	# TODO: Set strategy weights for youth, key stats, international status, role priorities, and contract length.
	# TODO: Decide later whether coaches remain abstract or become separate hireable entities.

func negotiate_contracts(team: TeamData, _free_agents: Array[AthleteData]) -> void:
	event_log.log("world", "Negotiating contracts to build roster.", team)
	# TODO: Model team spending priorities against athlete goals, promises, salary demands, and court-time expectations.
	# TODO: Track athlete happiness and future re-sign desire based on offer quality and promises kept.
	# TODO: Move signed players from free_agents into the team roster.

#func apply_international_player_limits(team: TeamData) -> void:
	#log.log("world", "Applying international-player restrictions for league context.", team)
	## TODO: Enforce league-specific foreign-player caps where applicable.

#func finalise_roster(team: TeamData) -> void:
	#log.log("world", "Finalising roster after negotiations.", team)
	## TODO: Confirm final roster size, role balance, and depth chart.

func allocate_team_budget(team: TeamData) -> void:
	event_log.log("world", "Allocating budget to training, facilities, and operations.", team)
	# TODO: Decide budget split for training, facilities, staff, scouting, and other operating expenses.
