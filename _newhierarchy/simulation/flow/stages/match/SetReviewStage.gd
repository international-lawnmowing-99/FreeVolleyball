class_name SetReviewStage
extends RefCounted

## AI decisions at the start of each set (M7): the six and the rotation they
## start in, and a tactic adjustment after a heavy set loss. Human teams submit
## SET_LINEUP / TACTIC_CHANGE commands instead (or keep last set's six).
##
## Deterministic, like PointBreakStage. M8's fatigue and E4's manager traits
## will feed into these choices.

## Losing a set by at least this many points makes the AI block more aggressively.
const HEAVY_SET_LOSS := 5
const BLOCK_COMMIT_STEP := 0.1

var event_log: SimulationEventLog

func _init(_log: SimulationEventLog = null) -> void:
	event_log = _log

## The AI's commands for the set about to start. `previous_six` is the six that
## started the last set (or the selected lineup before the first set).
func decide_set_commands(sim: MatchSimulation, slot: String, previous_six: Array[AthleteStats]) -> Array[MatchCommand]:
	var commands: Array[MatchCommand] = []
	var lineup := decide_lineup(sim, slot, previous_six)
	if lineup != null:
		commands.append(lineup)
	var tactic := decide_tactic_change(sim, slot)
	if tactic != null:
		commands.append(tactic)
	return commands

## The same six as last set, turned to the rotation the lineup strategy scores
## best. A fixed-position setter system keeps its order.
func decide_lineup(sim: MatchSimulation, slot: String, previous_six: Array[AthleteStats]) -> MatchCommand:
	if previous_six.size() != 6:
		return null
	var strategy: TeamStrategy = sim.match_data_for_slot(slot).strategy
	var offset := 0
	if strategy != null and strategy.preferred_setter_system != TeamStrategy.SetterSystem.FIXED_POSITION_SETTER:
		offset = strategy.lineup_strategy.choose_rotation_for(previous_six)
	var keys: Array[String] = []
	for athlete in TeamMatchData.rotated(previous_six, offset):
		keys.append(MatchStatsRecorder.athlete_key(athlete))
	_log("Choosing rotation %d for the next set." % offset, sim.match_data_for_slot(slot).team)
	return MatchCommand.set_lineup(slot, keys, "rotation %d" % offset)

## After losing a set heavily, commit the block a little more.
func decide_tactic_change(sim: MatchSimulation, slot: String) -> MatchCommand:
	var history: Array = sim.score.previous_set_scores
	if history.is_empty():
		return null
	var last: Dictionary = history[history.size() - 1]
	var own_team: TeamData = sim.match_data_for_slot(slot).team
	var other_team: TeamData = sim.match_data_for_slot(MatchSimulation.other_slot(slot)).team
	if int(last[other_team]) - int(last[own_team]) < HEAVY_SET_LOSS:
		return null
	var strategy: TeamStrategy = sim.match_data_for_slot(slot).strategy
	var allowed: Vector2 = MatchCommand.TACTIC_RANGES["block_commit_tendency"]
	var value := minf(strategy.block_commit_tendency + BLOCK_COMMIT_STEP, allowed.y)
	if is_equal_approx(value, strategy.block_commit_tendency):
		return null
	return MatchCommand.tactic_change(slot, "block_commit_tendency", value, "lost the set heavily")

## Kept for SimulationDirector's world-level flow; the match calls decide_set_commands().
func evaluate_post_set(team: TeamData) -> void:
	_log("Evaluating end-of-set decisions.", team)

func _log(message: String, team: TeamData) -> void:
	if event_log != null:
		event_log.log("post_set", message, team)
