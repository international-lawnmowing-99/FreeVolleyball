class_name PointBreakStage
extends RefCounted

## AI decisions between rallies (M7): timeouts and planned substitutions. The
## match asks decide_commands() for each AI team at every point break, the team
## that lost the point first; human teams submit their own commands instead.
##
## The rules are deterministic and draw no random numbers, so adding a team's
## AI doesn't shift the rally RNG. They are simple placeholders: E4's manager
## traits ("timeout faith") and M8's fatigue will drive them later.

## A run of this many opponent points prompts a timeout at any score...
## The default of the manager's `timeout_after_run` order (TeamStrategy).
const TIMEOUT_RUN := 3
## ...and a shorter run does late in a close set.
const LATE_TIMEOUT_RUN := 2
const LATE_SET_POINTS := 20
const LATE_FIFTH_SET_POINTS := 11
## No timeout while leading by more than this.
const MAX_LEAD_FOR_TIMEOUT := 1
## Late-set timeouts only when trailing by at most this.
const MAX_LATE_DEFICIT := 4
## A planned double sub only goes ahead if the reverse swap will still be legal.
const DOUBLE_SUB_COST := 4
## M8 fatigue substitutions: a starter whose jump capacity has dropped below
## TIRED_CAPACITY (the default of the manager's `rest_tired_below` order) is replaced if a bench player scores at least SUB_SCORE_MARGIN
## better for the position; the starter comes back once rested to FRESH_CAPACITY.
const TIRED_CAPACITY := 0.93
const FRESH_CAPACITY := 0.98
const SUB_SCORE_MARGIN := 0.03

var event_log: SimulationEventLog

func _init(_log: SimulationEventLog = null) -> void:
	event_log = _log

## The commands an AI team gives before the next rally.
func decide_commands(sim: MatchSimulation, slot: String) -> Array[MatchCommand]:
	var commands: Array[MatchCommand] = []
	var timeout := decide_timeout(sim, slot)
	if timeout != null:
		commands.append(timeout)
	var double_sub := decide_double_substitution(sim, slot)
	if double_sub != null:
		commands.append(double_sub)
	else:
		var fatigue_sub := decide_fatigue_substitution(sim, slot)
		if fatigue_sub != null:
			commands.append(fatigue_sub)
	return commands

## One substitution for fatigue (M8), the one that gains most: a tired starter
## off for the best fresher bench player at the position, or a rested starter
## back for the substitute who replaced them. Ratings at the decision point are
## fatigue-only (MatchConditionTracker.apply_fatigue_only), so the comparison is
## like for like. Keeps enough substitutions for a planned double sub.
func decide_fatigue_substitution(sim: MatchSimulation, slot: String) -> MatchCommand:
	var match_data := sim.match_data_for_slot(slot)
	var ledger := sim.command_queue.ledger(slot)
	var strategy: TeamStrategy = match_data.strategy
	if ledger == null or strategy == null:
		return null
	var reserve := DOUBLE_SUB_COST if strategy.plan_setter_opposite_double_sub else 0
	if ledger.substitutions_left() <= reserve:
		return null
	var tracker := sim.condition_tracker
	var best_gain := SUB_SCORE_MARGIN
	var best_out: AthleteData = null
	var best_in: AthleteData = null
	var tired_below: float = _strategy(sim, slot).rest_tired_below
	for athlete in match_data.court_players:
		if RoleResolver.slot_for(match_data, athlete) < 0 or match_data.is_libero(athlete):
			continue
		var key := MatchStatsRecorder.athlete_key(athlete)
		var candidates: Array[AthleteData] = []
		if ledger.is_starter(key):
			if tracker.jump_capacity(athlete) >= tired_below:
				continue
			candidates = _eligible_bench(match_data, ledger)
		else:
			var starter := match_data.find_athlete(str(ledger.partner.get(key, "")))
			if starter == null or tracker.jump_capacity(starter) < FRESH_CAPACITY:
				continue
			candidates = [starter]
		# Like for like: the replacement is judged on the role the tired player plays. Only
		# looked up for a player who may come off (P2: nearly every player at nearly every
		# point break is fresh enough, and their slot was just made current above).
		var role := RoleResolver.role_of(match_data, athlete)
		var legal: Array[AthleteData] = []
		for candidate in candidates:
			if ledger.validate_substitution(match_data.court_players, match_data.bench_players,
					match_data.liberos, athlete, candidate).is_empty():
				legal.append(candidate)
		var incoming := TeamLineupStrategy.best_player_for(legal, role)
		if incoming == null:
			continue
		var current_score := RoleFit.fit(athlete, role)
		if current_score <= 0.0:
			continue
		var gain := RoleFit.fit(incoming, role) / current_score - 1.0
		if gain > best_gain:
			best_gain = gain
			best_out = athlete
			best_in = incoming
	if best_out == null:
		return null
	var why := "fatigue" if ledger.is_starter(MatchStatsRecorder.athlete_key(best_out)) else "rested starter back"
	_log("AI substitution: %s." % why, match_data.team)
	return MatchCommand.substitution(slot, MatchStatsRecorder.athlete_key(best_out),
		MatchStatsRecorder.athlete_key(best_in), MatchCommand.KEEP_OUTGOING_SLOT, why)

## A timeout when the opponent is on a run. Following the calling patterns in
## docs/timeouts.md: mostly when trailing slightly, more readily late in the set, and
## never by the team that just won the point (it serves next).
func decide_timeout(sim: MatchSimulation, slot: String) -> MatchCommand:
	var opponent := MatchSimulation.other_slot(slot)
	if sim.last_point_winner_slot != opponent:
		return null
	var ledger := sim.command_queue.ledger(slot)
	if ledger == null or ledger.timeouts_left() <= 0:
		return null
	var own_points := sim.points_for_slot(slot)
	var opponent_points := sim.points_for_slot(opponent)
	var margin := own_points - opponent_points
	var run := sim.run_length if sim.run_slot == opponent else 0
	if margin > MAX_LEAD_FOR_TIMEOUT:
		return null
	var late_mark := LATE_FIFTH_SET_POINTS if sim.is_fifth_set() else LATE_SET_POINTS
	var late := maxi(own_points, opponent_points) >= late_mark
	var timeout_run: int = _strategy(sim, slot).timeout_after_run
	if run >= timeout_run or (late and run >= mini(LATE_TIMEOUT_RUN, timeout_run) and margin >= -MAX_LATE_DEFICIT):
		_log("AI timeout after an opponent run of %d." % run, sim.match_data_for_slot(slot).team)
		return MatchCommand.timeout(slot, "opponent run of %d" % run)
	return null

## The planned setter/opposite double substitution of a 5-1 (if the team's
## strategy asks for it): when the starting setter reaches position 4, a bench
## opposite replaces the setter and a bench setter replaces the opposite (who is
## then in the back row), keeping three hitters in the front row. When the bench
## setter reaches position 4, both starters come back.
func decide_double_substitution(sim: MatchSimulation, slot: String) -> MatchCommand:
	var match_data := sim.match_data_for_slot(slot)
	var strategy: TeamStrategy = match_data.strategy
	if strategy == null or not strategy.plan_setter_opposite_double_sub:
		return null
	if strategy.preferred_setter_system != TeamStrategy.SetterSystem.ONE_SETTER:
		return null
	var ledger := sim.command_queue.ledger(slot)
	if ledger == null or match_data.court_players.size() < 6:
		return null
	# The setter is the primary setter's slot; the opposite is the slot across from it.
	var setter := _primary_setter_on_court(match_data)
	if setter == null:
		return null
	var setter_slot := RoleResolver.slot_for(match_data, setter)
	var opposite_slot := (setter_slot + 3) % 6
	var opposite := _court_player_in_slot(match_data, opposite_slot)
	if opposite == null or match_data.court_players.find(setter) != 3:
		return null
	var setter_key := MatchStatsRecorder.athlete_key(setter)
	var opposite_key := MatchStatsRecorder.athlete_key(opposite)

	if ledger.is_starter(setter_key):
		# Going in: both starters must still be on, with room to bring them back.
		if not ledger.is_starter(opposite_key) or ledger.substitutions_left() < DOUBLE_SUB_COST:
			return null
		var candidates := _eligible_bench(match_data, ledger)
		var system := RoleResolver.system_for(match_data)
		var bench_setter := TeamLineupStrategy.best_player_for(candidates, system.role_for_slot(setter_slot))
		candidates.erase(bench_setter)
		var bench_opposite := TeamLineupStrategy.best_player_for(candidates, system.role_for_slot(opposite_slot))
		if bench_setter == null or bench_opposite == null:
			return null
		_log("AI double substitution: setter to the front row.", match_data.team)
		return MatchCommand.multi_substitution(slot, "planned double sub") \
			.add_pair(setter_key, MatchStatsRecorder.athlete_key(bench_opposite), opposite_slot) \
			.add_pair(opposite_key, MatchStatsRecorder.athlete_key(bench_setter), setter_slot)

	# Coming back: the bench setter has reached position 4.
	var starter_for_setter: String = str(ledger.partner.get(setter_key, ""))
	var starter_for_opposite: String = str(ledger.partner.get(opposite_key, ""))
	if starter_for_setter.is_empty() or starter_for_opposite.is_empty():
		return null
	var returning_opposite := match_data.find_athlete(starter_for_setter)
	var returning_setter := match_data.find_athlete(starter_for_opposite)
	if returning_opposite == null or returning_setter == null:
		return null
	_log("AI double substitution: starters back.", match_data.team)
	return MatchCommand.multi_substitution(slot, "planned double sub back") \
		.add_pair(setter_key, starter_for_setter, sim.command_queue.original_slot(returning_opposite)) \
		.add_pair(opposite_key, starter_for_opposite, sim.command_queue.original_slot(returning_setter))

## Kept for SimulationDirector's world-level flow; the match calls decide_commands().
func evaluate_post_point(team: TeamData) -> void:
	_log("Evaluating end-of-point decisions.", team)

static func _primary_setter_on_court(match_data: TeamMatchData) -> AthleteData:
	for athlete in match_data.court_players:
		if RoleResolver.role_of(match_data, athlete).set_priority == PlayerRoleDefinition.SetPriority.PRIMARY:
			return athlete
	return null

static func _court_player_in_slot(match_data: TeamMatchData, slot: int) -> AthleteData:
	for athlete in match_data.court_players:
		if RoleResolver.slot_for(match_data, athlete) == slot:
			return athlete
	return null

## Bench players who could come on for a starter now: not liberos, not already used.
static func _eligible_bench(match_data: TeamMatchData, ledger: TeamSetLedger) -> Array[AthleteData]:
	var eligible: Array[AthleteData] = []
	for athlete in match_data.bench_players:
		var key := MatchStatsRecorder.athlete_key(athlete)
		if match_data.is_libero(athlete) or ledger.is_starter(key) or ledger.substitutes_entered.has(key) \
				or not match_data.is_available(athlete):
			continue
		eligible.append(athlete)
	return eligible

## The team's strategy, where its manager's standing orders are (E4).
static func _strategy(sim: MatchSimulation, slot: String) -> TeamStrategy:
	return sim.match_data_for_slot(slot).team.team_strategy

func _log(message: String, team: TeamData) -> void:
	if event_log != null:
		event_log.log("post_point", message, team)
