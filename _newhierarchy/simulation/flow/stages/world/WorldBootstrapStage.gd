class_name WorldBootstrapStage
extends RefCounted

## The new game's world: the hidden per-save values, then WorldGenerator's nations, athletes,
## clubs, leagues, rosters and national teams (W2–W5). What the first version planned here
## beyond that has owners now (P4.2): contract negotiation is E1, foreign-player caps E2,
## budget splits E3, team and coach preferences E4 and E5.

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
		if world.nations == null:
			world.nations = NationCatalogue.load_default()
		var seed_value := rng.randi() if rng != null else 0
		WorldGenerator.new().generate(world, world.generation_settings, seed_value)
		event_log.log("world", "Generated %d athletes, %d clubs in %d leagues, %d national teams." % [
			world.players.size(), world.clubs.size(), world.leagues.size(), world.national_teams.size()])
	event_log.log("world", "Initial world creation completed.")
