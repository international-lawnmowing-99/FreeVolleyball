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
func decide_set_commands(sim: MatchSimulation, slot: String, previous_six: Array[AthleteData]) -> Array[MatchCommand]:
	var commands: Array[MatchCommand] = []
	var lineup := decide_lineup(sim, slot, previous_six)
	if lineup != null:
		commands.append(lineup)
	var tactic := decide_tactic_change(sim, slot)
	if tactic != null:
		commands.append(tactic)
	return commands

## The same six as last set, turned to the rotation the lineup strategy scores
## best (a fixed-position setter system turns the setter to their fixed spot).
func decide_lineup(sim: MatchSimulation, slot: String, previous_six: Array[AthleteData]) -> MatchCommand:
	if previous_six.size() != 6:
		return null
	previous_six = rest_worsened_niggles(sim, slot, previous_six)
	var strategy: TeamStrategy = sim.match_data_for_slot(slot).strategy
	var offset := 0
	if strategy != null:
		offset = strategy.lineup_strategy.choose_rotation_for(previous_six, sim.match_data_for_slot(slot))
	var keys: Array[String] = []
	for athlete in TeamMatchData.rotated(previous_six, offset):
		keys.append(MatchStatsRecorder.athlete_key(athlete))
	_log("Choosing rotation %d for the next set." % offset, sim.match_data_for_slot(slot).team)
	return MatchCommand.set_lineup(slot, keys, "rotation %d" % offset)

## A3.1: `six` with each player whose niggle got worse in the match (sim.niggle_worsened)
## replaced by the bench player who fits his role best, if there is one; the six unchanged
## when nobody's did.
func rest_worsened_niggles(sim: MatchSimulation, slot: String, six: Array[AthleteData]) -> Array[AthleteData]:
	if sim.niggle_worsened.is_empty():
		return six
	var match_data := sim.match_data_for_slot(slot)
	var result: Array[AthleteData] = six.duplicate()
	for i in range(result.size()):
		var athlete := result[i]
		if not sim.niggle_worsened.has(MatchStatsRecorder.athlete_key(athlete)):
			continue
		var role := RoleResolver.role_of(match_data, athlete)
		var best: AthleteData = null
		var best_fit := -INF
		for candidate in match_data.bench_players:
			if result.has(candidate) or match_data.is_libero(candidate) or not match_data.is_available(candidate) \
					or sim.niggle_worsened.has(MatchStatsRecorder.athlete_key(candidate)):
				continue
			var fit := RoleFit.fit(candidate, role) if role != null else candidate.overall()
			if fit > best_fit:
				best = candidate
				best_fit = fit
		if best != null:
			_log("Resting %s, whose niggle got worse." % athlete.last_name, match_data.team)
			result[i] = best
	return result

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
