class_name MatchCommandQueue
extends RefCounted

## Between-rally commands for one match (M7): the queue of submitted commands,
## each team's TeamSetLedger, the record of what was applied, and the tactic
## and role values to put back when the match ends.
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

## "a"/"b" -> {tactic key: value before the first change}.
var _tactic_originals: Dictionary = {"a": {}, "b": {}}
## AthleteStats -> role before the match. Substitutions write roles onto
## athletes (the rally reads them), so the originals are put back at the end.
var _role_originals: Dictionary = {}

func _init(team_a_data: TeamMatchData = null, team_b_data: TeamMatchData = null) -> void:
	for match_data in [team_a_data, team_b_data]:
		if match_data == null:
			continue
		for athlete in match_data.court_players + match_data.bench_players:
			_role_originals[athlete] = int(athlete.role)

func ledger(slot: String) -> TeamSetLedger:
	return ledgers.get(slot)

func start_set(set_number: int, team_a_data: TeamMatchData, team_b_data: TeamMatchData) -> void:
	ledgers["a"] = TeamSetLedger.new(set_number, team_a_data.court_players)
	ledgers["b"] = TeamSetLedger.new(set_number, team_b_data.court_players)

## The role an athlete had before the match (for a starter returning to their spot).
func original_role(athlete: AthleteStats) -> int:
	return int(_role_originals.get(athlete, int(athlete.role)))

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
			if not MatchCommand.TACTIC_RANGES.has(command.tactic_key):
				return "'%s' is not a tactic that can change during a match" % command.tactic_key
			var allowed: Vector2 = MatchCommand.TACTIC_RANGES[command.tactic_key]
			if command.tactic_value < allowed.x or command.tactic_value > allowed.y:
				return "%s must be between %s and %s" % [command.tactic_key, allowed.x, allowed.y]
			return ""
		MatchCommand.Type.LIBERO_CHANGE:
			var libero := match_data.find_athlete(command.libero)
			if libero == null or not match_data.is_libero(libero):
				return "%s is not a designated libero" % command.libero
			if libero == match_data.acting_libero:
				return "already the acting libero"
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
				match_data.substitute(outgoing, incoming, command.roles_in[i])
		MatchCommand.Type.TACTIC_CHANGE:
			var strategy: TeamStrategy = match_data.team.teamStrategy
			var originals: Dictionary = _tactic_originals[command.team_slot]
			if not originals.has(command.tactic_key):
				originals[command.tactic_key] = strategy.get(command.tactic_key)
			strategy.set(command.tactic_key, command.tactic_value)
		MatchCommand.Type.LIBERO_CHANGE:
			match_data.acting_libero = match_data.find_athlete(command.libero)
		MatchCommand.Type.SET_LINEUP:
			var six: Array[AthleteStats] = []
			for key in command.lineup:
				six.append(match_data.find_athlete(key))
			match_data.set_lineup(six)
	events.append(event)
	return event

## Puts back the tactics and athlete roles the match changed, so in-match
## decisions don't leak into the club's saved setup.
func restore_team_settings(sim: MatchSimulation) -> void:
	for slot in ["a", "b"]:
		var strategy: TeamStrategy = sim.match_data_for_slot(slot).team.teamStrategy
		var originals: Dictionary = _tactic_originals[slot]
		for key in originals.keys():
			strategy.set(key, originals[key])
		originals.clear()
	for athlete in _role_originals.keys():
		TeamLineupStrategy.assign_role(athlete, int(_role_originals[athlete]) as SimEnums.Role)

## Applied commands of one type for a team, from the event record.
func count_applied(slot: String, type_name: String) -> int:
	var count := 0
	for event in events:
		if event.get("team") == slot and event.get("type") == type_name and event.get("applied", false):
			count += 1
	return count

func _validate_substitution(match_data: TeamMatchData, team_ledger: TeamSetLedger, command: MatchCommand) -> String:
	if command.players_out.is_empty() or command.players_out.size() != command.players_in.size() \
			or command.roles_in.size() != command.players_out.size():
		return "a substitution needs matching players out and in"
	# Check each swap against the state the swaps before it leave behind.
	var court: Array[AthleteStats] = match_data.court_players.duplicate()
	var bench: Array[AthleteStats] = match_data.bench_players.duplicate()
	var trial := team_ledger.copy()
	for i in range(command.players_out.size()):
		var outgoing := match_data.find_athlete(command.players_out[i])
		var incoming := match_data.find_athlete(command.players_in[i])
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
		seen[athlete] = true
	return ""
