class_name MatchCommandQueue
extends RefCounted

## Between-rally commands for one match (M7): the queue of submitted commands,
## each team's TeamSetLedger, and the record of what was applied.
## Commands only change match-local state (TeamMatchData, its athlete copies and
## its strategy copy), never the club's TeamData (AGENTS.md sim rule 6).
##
## Commands are validated when submitted (so a UI can say why straight away) and
## again when applied at the decision point, since the situation may have
## changed. MatchSimulation decides when the decision points are; this class
## only checks and applies. Methods take the simulation as an argument rather
## than holding it, so there is no reference cycle.

var pending: Array[MatchCommand] = []
## "a"/"b" -> TeamSetLedger for the current set.
var ledgers: Dictionary = {}
## Every command that reached a decision point, applied or rejected, in order.
## Plain data, for the replay timeline (R1) and saves.
var events: Array[Dictionary] = []
## True while the match is between sets; SET_LINEUP is only legal then.
var at_set_break: bool = true
## The match's rules (F8), for each set's ledgers. MatchSimulation sets it.
var rules: RulesProfile = RulesProfile.new()

## Athlete key -> system slot at the start of the match, so a starter coming back
## (e.g. at the end of a double sub) can take up their own role again.
var _slot_originals: Dictionary = {}

func _init(team_a_data: TeamMatchData = null, team_b_data: TeamMatchData = null) -> void:
	for match_data in [team_a_data, team_b_data]:
		if match_data == null:
			continue
		for athlete in match_data.court_players:
			_slot_originals[MatchStatsRecorder.athlete_key(athlete)] = RoleResolver.slot_for(match_data, athlete)

func ledger(slot: String) -> TeamSetLedger:
	return ledgers.get(slot)

func start_set(set_number: int, team_a_data: TeamMatchData, team_b_data: TeamMatchData) -> void:
	ledgers["a"] = TeamSetLedger.new(set_number, team_a_data.court_players, rules)
	ledgers["b"] = TeamSetLedger.new(set_number, team_b_data.court_players, rules)

## The slot a starter had at the start of the match (for a starter returning to their
## spot), or KEEP_OUTGOING_SLOT for anyone else.
func original_slot(athlete: AthleteData) -> int:
	return int(_slot_originals.get(MatchStatsRecorder.athlete_key(athlete), MatchCommand.KEEP_OUTGOING_SLOT))

## Queues a command for the next decision point. Returns "" when accepted, else why not.
func submit(sim: MatchSimulation, command: MatchCommand) -> String:
	var problem := validate(sim, command)
	if problem.is_empty():
		pending.append(command)
	return problem

## Takes the pending commands for one team, in submission order, of the given types
## (all types when empty).
func take_pending(slot: String, types: Array = []) -> Array[MatchCommand]:
	var taken: Array[MatchCommand] = []
	var kept: Array[MatchCommand] = []
	for command in pending:
		if command.team_slot == slot and (types.is_empty() or types.has(command.type)):
			taken.append(command)
		else:
			kept.append(command)
	pending = kept
	return taken

func validate(sim: MatchSimulation, command: MatchCommand) -> String:
	if command == null:
		return "no command"
	if command.team_slot != "a" and command.team_slot != "b":
		return "unknown team slot '%s'" % command.team_slot
	if sim.match_over:
		return "the match is over"
	var match_data := sim.match_data_for_slot(command.team_slot)
	var team_ledger := ledger(command.team_slot)
	match command.type:
		MatchCommand.Type.TIMEOUT:
			if at_set_break:
				return "timeouts are called during a set"
			return team_ledger.validate_timeout() if team_ledger != null else "no set in progress"
		MatchCommand.Type.SUBSTITUTION:
			if team_ledger == null:
				return "no set in progress"
			return _validate_substitution(match_data, team_ledger, command)
		MatchCommand.Type.TACTIC_CHANGE:
			var range_of: Variant = MatchCommand.tactic_range(command.tactic_key)
			if range_of == null:
				return "'%s' is not a tactic that can change during a match" % command.tactic_key
			var allowed: Vector2 = range_of
			if command.tactic_value < allowed.x or command.tactic_value > allowed.y:
				return "%s must be between %s and %s" % [command.tactic_key, allowed.x, allowed.y]
			if command.tactic_key.begins_with(MatchCommand.RECEIVE_PRIORITY + ":"):
				if match_data.find_athlete(command.tactic_key.get_slice(":", 1)) == null:
					return "no such player in the team"
				if command.tactic_value != roundf(command.tactic_value):
					return "a receive priority is 0, 1 or 2"
			return ""
		MatchCommand.Type.LIBERO_CHANGE:
			var libero := match_data.find_athlete(command.libero)
			if libero == null or not match_data.is_libero(libero):
				return "%s is not a designated libero" % command.libero
			if libero == match_data.acting_libero:
				return "already the acting libero"
			if not match_data.is_available(libero):
				return "%s may not play now" % command.libero
			return ""
		MatchCommand.Type.FORCED_REMOVAL:
			if command.players_out.size() != 1:
				return "a removal names one player"
			if not ForcedRemoval.REASONS.has(command.removal):
				return "'%s' is not a reason for a removal" % command.removal
			var removed := match_data.find_athlete(command.players_out[0])
			if removed == null:
				return "%s is not in the squad" % command.players_out[0]
			if not match_data.is_available(removed):
				return "%s is already out" % command.players_out[0]
			return ""
		MatchCommand.Type.SET_LINEUP:
			if not at_set_break:
				return "a new lineup can only be given between sets"
			return _validate_lineup(match_data, command)
	return "unknown command type"

## Applies one command (validating it again) and records the result. Returns the event.
func apply(sim: MatchSimulation, command: MatchCommand) -> Dictionary:
	var event := command.to_dict()
	event["set"] = sim.score.previous_set_scores.size() + 1
	event["before_rally"] = sim.rally_number + 1
	event["score"] = [int(sim.score.points[sim.team_a]), int(sim.score.points[sim.team_b])]
	var problem := validate(sim, command)
	event["applied"] = problem.is_empty()
	if not problem.is_empty():
		event["rejected_because"] = problem
		events.append(event)
		return event

	var match_data := sim.match_data_for_slot(command.team_slot)
	match command.type:
		MatchCommand.Type.TIMEOUT:
			ledger(command.team_slot).record_timeout()
		MatchCommand.Type.SUBSTITUTION:
			for i in range(command.players_out.size()):
				var outgoing := match_data.find_athlete(command.players_out[i])
				var incoming := match_data.find_athlete(command.players_in[i])
				ledger(command.team_slot).record_substitution(outgoing, incoming)
				match_data.substitute(outgoing, incoming, command.slots_in[i])
		MatchCommand.Type.TACTIC_CHANGE:
			_apply_tactic(match_data, command.tactic_key, command.tactic_value)
		MatchCommand.Type.LIBERO_CHANGE:
			var exchange := LiberoReplacement.change_acting(match_data, match_data.find_athlete(command.libero), sim.rally_number + 1)
			if not exchange.is_empty():
				event["exchange"] = exchange
		MatchCommand.Type.FORCED_REMOVAL:
			event.merge(ForcedRemoval.apply(sim, command.team_slot, match_data.find_athlete(command.players_out[0]), command.removal))
		MatchCommand.Type.SET_LINEUP:
			var six: Array[AthleteData] = []
			for key in command.lineup:
				six.append(match_data.find_athlete(key))
			match_data.set_lineup(six)
	# P2: whatever the command changed, the role behaviours kept across rallies go. A
	# timeout changes only the ledger, so they stay (timeouts were most of the forgetting).
	if command.type != MatchCommand.Type.TIMEOUT:
		match_data.forget_resolved_behaviours()
	events.append(event)
	return event

## Applied commands of one type for a team, from the event record.
func count_applied(slot: String, type_name: String) -> int:
	var count := 0
	for event in events:
		if event.get("team") == slot and event.get("type") == type_name and event.get("applied", false):
			count += 1
	return count

func _validate_substitution(match_data: TeamMatchData, team_ledger: TeamSetLedger, command: MatchCommand) -> String:
	if command.players_out.is_empty() or command.players_out.size() != command.players_in.size() \
			or command.slots_in.size() != command.players_out.size():
		return "a substitution needs matching players out and in"
	# Check each swap against the state the swaps before it leave behind.
	var court: Array[AthleteData] = match_data.court_players.duplicate()
	var bench: Array[AthleteData] = match_data.bench_players.duplicate()
	var trial := team_ledger.copy()
	for i in range(command.players_out.size()):
		var outgoing := match_data.find_athlete(command.players_out[i])
		var incoming := match_data.find_athlete(command.players_in[i])
		if incoming != null and not match_data.is_available(incoming):
			return "%s may not play now" % TeamSetLedger._name(incoming)
		if incoming != null and incoming == match_data.libero_replaced:
			return "%s is replaced by the libero and can only come back for them" % TeamSetLedger._name(incoming)
		var problem := trial.validate_substitution(court, bench, match_data.liberos, outgoing, incoming)
		if not problem.is_empty():
			return problem
		trial.record_substitution(outgoing, incoming)
		court[court.find(outgoing)] = incoming
		bench.erase(incoming)
		bench.append(outgoing)
	return ""

func _validate_lineup(match_data: TeamMatchData, command: MatchCommand) -> String:
	if command.lineup.size() != 6:
		return "a lineup needs six players"
	var seen: Dictionary = {}
	for key in command.lineup:
		var athlete := match_data.find_athlete(key)
		if athlete == null:
			return "%s is not in the squad" % key
		if seen.has(athlete):
			return "%s is listed twice" % key
		if match_data.is_libero(athlete):
			return "a libero can't be in the starting six"
		# R6.2: a lineup is only given between sets, and a player expelled for a set may
		# play the next one (M7d), so only a removal for the match counts.
		if match_data.out_for_match.has(MatchStatsRecorder.athlete_key(athlete)):
			return "%s may not play again in this match" % key
		seen[athlete] = true
	return ""

## A TACTIC_CHANGE on the match's own strategy copy (the club's saved tactics stay as they
## are). G4.1: a serve weight goes into the copy's serving_strategies (copied first, so the
## club's dictionary is never written); a receive priority into the match's overrides.
static func _apply_tactic(match_data: TeamMatchData, key: String, value: float) -> void:
	var group := key.get_slice(":", 0)
	var name := key.get_slice(":", 1)
	if key.begins_with(MatchCommand.RECEIVE_PRIORITY + ":"):
		match_data.receive_priorities[name] = int(value)
		return
	if MatchCommand.SERVE_WEIGHT_GROUPS.has(group) and key.contains(":"):
		var serving: Dictionary = match_data.strategy.serving_strategies.duplicate(true)
		match group:
			"serve_target":
				serving[name] = value
			"serve_type":
				var types: Dictionary = serving.get("serve_types", {})
				types[name] = value
				serving["serve_types"] = types
			"serve_aggression":
				var aggression: Dictionary = serving.get("aggression", {})
				aggression[name] = value
				serving["aggression"] = aggression
		match_data.strategy.serving_strategies = serving
		return
	match_data.strategy.set(key, value)
