class_name SimulationDirector
extends RefCounted

## Starts a new game's world. The match-time stages (PointBreakStage, SetReviewStage,
## LoadTrackingStage) belong to the match and MatchSimulation makes its own; the season's
## work runs from the calendar (CareerLoop, LiveSeason, AthleteLifecycle, InternationalCircuit,
## ClubCircuit, Board). The planning, training, condition and review stubs that were here went
## to the chunks that own them (P4.2: A2, A3, E5).

var event_log: SimulationEventLog
var world_bootstrap: WorldBootstrapStage

func _init(_log: SimulationEventLog = null) -> void:
	event_log = _log if _log != null else SimulationEventLog.new()
	world_bootstrap = WorldBootstrapStage.new(event_log)

func generate_game_world(world: SimulationWorldState, rng: RandomNumberGenerator = null) -> void:
	# The world plays the game the settings chose (men's or women's): the rules of every
	# match read world.gender.
	if world.generation_settings != null:
		world.gender = world.generation_settings.gender
	world_bootstrap.create_initial_world(world, rng)
