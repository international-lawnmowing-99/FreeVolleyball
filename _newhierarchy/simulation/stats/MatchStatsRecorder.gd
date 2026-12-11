class_name MatchStatsRecorder
extends RefCounted

## Builds a MatchResult by reading finished rallies (M9).
##
## Stats are a reader of rally records, like replays: the rally engine doesn't
## count anything. Each rally is first turned into a plain record (see
## record_from_rally_state) and then scored by record_rally, so tests can feed
## hand-built records.
##
## Rally record:
##   {
##     "serving_team": "a" | "b",
##     "point_winner": "a" | "b",
##     "rally_time": float,                                           # optional, seconds
##     "set_number": int,                                             # optional
##     "events": [ {
##         "action": "serve" | "receive" | "dig" | "set" | "spike" | "block" | "fault" | "landing" | "net_cord",
##         "actor_id": String, "actor_name": String, "team": "a" | "b",
##         "success": bool, "terminal": bool,
##         "result": String,              # AttemptResults value (M2b); optional
##         "reception_grade": "perfect" | "good" | "poor" | "error",  # receive only
##         "blocker_ids": Array[String],                              # block only
##     }, ... ]
##   }
##
## Who scored is decided from point_winner, not from each outcome's success
## flag: the scoreboard is the authority, so the box score always reconciles
## with the score. The last contact by the team that won the point earns it
## (kill, ace or block); a losing team's own terminal contact is an error.

## A touch-rule fault (four touches, double contact) is a ball-handling error, so it
## counts with setting errors.
const CONCEDED_BY_ERROR := {"serve": &"service_errors", "spike": &"attack_errors", "set": &"setting_errors", "fault": &"setting_errors", "blocking_error": &"blocking_errors"}

var result: MatchResult = MatchResult.new()

var _slot_by_athlete: Dictionary = {}
var _name_by_athlete: Dictionary = {}

## Timeout bookkeeping (M7c), all within the current set: each team's recent
## receive results (true = sided out, newest last), the current scoring run,
## and which teams called a timeout before the rally about to be recorded.
const TIMEOUT_LOOKBACK := 4
const COMPARABLE_RUN := 3
var _set_number: int = 1
var _receive_history: Dictionary = {"a": [], "b": []}
var _run_slot: String = ""
var _run_length: int = 0
var _timeout_before_rally: Dictionary = {}

func _init(team_a: TeamData = null, team_b: TeamData = null) -> void:
	if team_a != null:
		register_team("a", team_a)
	if team_b != null:
		register_team("b", team_b)

func register_team(slot: String, team_data: TeamData) -> void:
	result.team(slot).team_name = team_data.team_name
	for roster in [team_data.match_players, team_data.court_players, team_data.bench_players]:
		for athlete in roster:
			if athlete == null:
				continue
			var key := athlete_key(athlete)
			_slot_by_athlete[key] = slot
			_name_by_athlete[key] = "%s %s" % [athlete.first_name, athlete.last_name]

static func athlete_key(athlete: AthleteData) -> String:
	if athlete == null:
		return ""
	if not athlete.athlete_id.is_empty():
		return athlete.athlete_id
	return "%s %s" % [athlete.first_name, athlete.last_name]

## Turns a resolved rally into a plain record. Read-only on the rally.
func record_from_rally_state(state: RallyState) -> Dictionary:
	var events: Array[Dictionary] = []
	for outcome in state.event_log.events:
		var actor_id := athlete_key(outcome.actor)
		var event := {
			"action": str(outcome.metadata.get("action", "")),
			"actor_id": actor_id,
			"actor_name": _name_by_athlete.get(actor_id, actor_id),
			"team": str(_slot_by_athlete.get(actor_id, "")),
			"success": outcome.success,
			"terminal": outcome.terminal,
		}
		if outcome.metadata.has("result"):
			event["result"] = str(outcome.metadata["result"])
		if outcome.metadata.has("reception_grade"):
			event["reception_grade"] = str(outcome.metadata["reception_grade"])
		if outcome.metadata.has("blocker_ids"):
			event["blocker_ids"] = outcome.metadata["blocker_ids"].duplicate()
		if outcome.metadata.has("attempted_phase"):
			event["attempted_phase"] = str(outcome.metadata["attempted_phase"])
		events.append(event)
	return {
		"serving_team": _slot_for_team(state, state.serving_team),
		"point_winner": _slot_for_team(state, state.point_winner),
		"rally_time": state.ball_time,
		"set_number": state.set_number,
		"events": events,
	}

func record_rally_state(state: RallyState) -> void:
	record_rally(record_from_rally_state(state))

func record_rally(record: Dictionary) -> void:
	var serving: String = record["serving_team"]
	var winner: String = record["point_winner"]
	var events: Array = record.get("events", [])
	var serving_stats := result.team(serving)
	var receiving_stats := result.opponent(serving)

	result.mark_set(int(record.get("set_number", maxi(_set_number, 1))))
	result.total_rallies += 1
	result.total_contacts += events.size()
	result.total_rally_time += float(record.get("rally_time", 0.0))
	serving_stats.serve_rallies += 1
	receiving_stats.receive_rallies += 1
	if winner == serving:
		serving_stats.break_points += 1
	else:
		receiving_stats.side_outs += 1
	result.team(winner).points_won += 1
	_record_timeout_context(record, serving, winner)

	for index in range(events.size()):
		_count_attempt(events, index)
	_credit_point(events, winner)

## Counts a sanction (P6) on the sanctioned team's line.
func record_sanction(event: Dictionary) -> void:
	_mark_set(event)
	var stats := result.team(str(event.get("team", "a")))
	match str(event.get("sanction", "")):
		Sanctions.VERBAL_WARNING, Sanctions.MISCONDUCT_WARNING, Sanctions.DELAY_WARNING:
			stats.sanction_warnings += 1
		Sanctions.PENALTY, Sanctions.DELAY_PENALTY:
			stats.sanction_penalties += 1
		Sanctions.EXPULSION:
			stats.expulsions += 1
		Sanctions.DISQUALIFICATION:
			stats.disqualifications += 1

## A point from the opponents' penalty (P6): the opponents' error, outside any rally.
## `set_number` is the set it was awarded in (0: the set being counted, or the first).
func record_penalty_point(winner: String, set_number: int = 0) -> void:
	result.mark_set(maxi(set_number, 1))
	var stats := result.team(winner)
	stats.points_won += 1
	stats.points_from_penalties += 1

## Counts an applied between-rally command (a MatchCommandQueue event, M7).
func record_command_event(event: Dictionary) -> void:
	if not event.get("applied", false):
		return
	_mark_set(event)
	var stats := result.team(str(event.get("team", "a")))
	match str(event.get("type", "")):
		"timeout":
			stats.timeouts += 1
			var slot := str(event.get("team", "a"))
			var history: Array = _receive_history[slot]
			stats.timeout_pre_receive_rallies += history.size()
			stats.timeout_pre_side_outs += history.count(true)
			_timeout_before_rally[slot] = true
		"substitution":
			stats.substitutions += event.get("players_in", []).size()
		"forced_removal":
			if str(event.get("outcome", "")) in ["substitution", "exceptional_substitution"]:
				stats.substitutions += 1

## Side-out straight after a timeout, against the rallies before it and against
## comparable runs with no timeout: the data that shows the "timeouts work"
## illusion (docs/timeouts.md).
func _record_timeout_context(record: Dictionary, serving: String, winner: String) -> void:
	var set_number := int(record.get("set_number", _set_number))
	if set_number != _set_number:
		_set_number = set_number
		_receive_history = {"a": [], "b": []}
		_run_slot = ""
		_run_length = 0
	var receiving := "b" if serving == "a" else "a"
	var sided_out := winner == receiving
	var stats := result.team(receiving)
	var opponent_run := _run_length if _run_slot == serving else 0
	if _timeout_before_rally.get(receiving, false):
		stats.timeout_next_receive_rallies += 1
		stats.timeout_next_side_outs += 1 if sided_out else 0
	elif opponent_run >= COMPARABLE_RUN:
		stats.run_no_timeout_receive_rallies += 1
		stats.run_no_timeout_side_outs += 1 if sided_out else 0
	_timeout_before_rally.clear()

	var history: Array = _receive_history[receiving]
	history.append(sided_out)
	if history.size() > TIMEOUT_LOOKBACK:
		history.pop_front()
	if winner == _run_slot:
		_run_length += 1
	else:
		_run_slot = winner
		_run_length = 1

## Counts an event towards its "set"'s line (M9.1); without one, the set being counted.
func _mark_set(event: Dictionary) -> void:
	result.mark_set(maxi(int(event.get("set", 1)), 1))

## Fills in the final score and the per-set lines. score_data is Score.serialise().
func finish(score_data: Dictionary) -> MatchResult:
	result.set_scores.clear()
	for set_score in score_data.get("previous_set_scores", []):
		result.set_scores.append(Vector2i(int(set_score["a"]), int(set_score["b"])))
	var sets_won: Dictionary = score_data.get("sets_won", {})
	result.winner_slot = ""
	var sets_to_win := int(score_data.get("sets_to_win", 3))
	if int(sets_won.get("a", 0)) >= sets_to_win:
		result.winner_slot = "a"
	elif int(sets_won.get("b", 0)) >= sets_to_win:
		result.winner_slot = "b"
	result.refresh_set_lines()
	return result

func _count_attempt(events: Array, index: int) -> void:
	var event: Dictionary = events[index]
	var action := str(event.get("action", ""))
	if not action in ["serve", "spike", "receive", "dig"]:
		return
	var line := _line_for(event)
	if line == null:
		return
	match action:
		"serve":
			line.serve_attempts += 1
		"spike":
			line.attack_attempts += 1
		"receive", "dig":
			if _is_serve_reception(events, index):
				line.reception_attempts += 1
				match str(event.get("reception_grade", "")):
					"perfect":
						line.reception_perfect += 1
					"good":
						line.reception_good += 1
					"poor":
						line.reception_poor += 1
					"error":
						line.reception_errors += 1
			elif bool(event.get("success", true)):
				line.digs += 1

func _credit_point(events: Array, winner: String) -> void:
	var winning_stats := result.team(winner)
	if events.is_empty():
		winning_stats.points_unattributed += 1
		return
	var last_index := events.size() - 1
	var last: Dictionary = events[last_index]
	if str(last.get("action", "")) == "landing":
		# The ball came down untouched. In court, it is scored like the contact that sent
		# it (an ace, a kill, a block). Out, it is the error of whoever touched it last, so
		# score it as if their own contact had ended the rally.
		var before: Array = events.slice(0, last_index)
		if str(last.get("result", "")) == AttemptResults.LANDING_OUT:
			var sender_id := str(last.get("actor_id", ""))
			var index := before.size() - 1
			while index >= 0 and str(before[index].get("actor_id", "")) != sender_id:
				index -= 1
			if index >= 0:
				before = before.slice(0, index + 1)
		_credit_point(before, winner)
		return
	if _team_of(last) == winner:
		_credit_winning_contact(events, last_index, winner)
		return

	# The losing team made the last contact.
	var action := str(last.get("action", ""))
	if action == "block" and str(last.get("result", "")) == AttemptResults.BLOCK_ERROR:
		action = "blocking_error"
	# Rule faults (M6): an attack-hit fault is the attacker's error; a positional fault
	# is the team's, with no player line to charge it to.
	if action == "fault":
		var fault_result := str(last.get("result", ""))
		if fault_result in [AttemptResults.FAULT_BACK_ROW_ATTACK, AttemptResults.FAULT_LIBERO_SET_ATTACK]:
			action = "spike"
		elif fault_result in [AttemptResults.FAULT_NET_TOUCH, AttemptResults.FAULT_CENTRE_LINE,
				AttemptResults.FAULT_ATTACK_BEYOND_NET, AttemptResults.FAULT_BLOCK_BEYOND_NET]:
			# The fault's actor made it: a hitter's counts as an attack error, a blocker's
			# as a blocking error.
			action = "blocking_error" if str(last.get("attempted_phase", "")) == "block" else "spike"
		elif fault_result == AttemptResults.FAULT_ILLEGAL_BLOCK:
			action = "blocking_error"
		elif fault_result == AttemptResults.FAULT_POSITIONAL:
			winning_stats.points_from_opponent_errors += 1
			return
	if CONCEDED_BY_ERROR.has(action):
		var line := _line_for(last)
		if line != null:
			line.set(CONCEDED_BY_ERROR[action], int(line.get(CONCEDED_BY_ERROR[action])) + 1)
			winning_stats.points_from_opponent_errors += 1
		else:
			winning_stats.points_unattributed += 1
		return
	# A ball the loser couldn't return (failed reception, dig, or a block the
	# attack beat): the winner's last contact earned the point.
	_credit_winning_contact(events, last_index, winner)

func _credit_winning_contact(events: Array, from_index: int, winner: String) -> void:
	var winning_stats := result.team(winner)
	var index := from_index
	while index >= 0 and _team_of(events[index]) != winner:
		index -= 1
	if index < 0:
		winning_stats.points_unattributed += 1
		return
	var event: Dictionary = events[index]
	var line := _line_for(event)
	if line == null:
		winning_stats.points_unattributed += 1
		return
	match str(event.get("action", "")):
		"spike":
			line.kills += 1
			winning_stats.points_from_kills += 1
			if index > 0:
				var previous: Dictionary = events[index - 1]
				var setter_line := _line_for(previous)
				if str(previous.get("action", "")) == "set" and _team_of(previous) == winner \
						and setter_line != null and setter_line != line:
					setter_line.set_assists += 1
		"serve":
			line.aces += 1
			winning_stats.points_from_aces += 1
		"block":
			_credit_block(event, winner)
			winning_stats.points_from_blocks += 1
			if index > 0:
				var attack: Dictionary = events[index - 1]
				if str(attack.get("action", "")) == "spike" and _team_of(attack) != winner and _line_for(attack) != null:
					_line_for(attack).attacks_blocked += 1
		_:
			winning_stats.points_unattributed += 1

func _credit_block(event: Dictionary, winner: String) -> void:
	var blocker_ids: Array[String] = [str(event.get("actor_id", ""))]
	for blocker_id in event.get("blocker_ids", []):
		if not blocker_ids.has(str(blocker_id)):
			blocker_ids.append(str(blocker_id))
	var stats := result.team(winner)
	for blocker_id in blocker_ids:
		var line := stats.ensure_player(blocker_id, str(_name_by_athlete.get(blocker_id, blocker_id)))
		if blocker_ids.size() == 1:
			line.block_solos += 1
		else:
			line.block_assists += 1

## Serve reception and digs are one action in the sim (M2d), but the box score keeps them
## apart by what sent the ball: the first contact after a serve (a net cord in between
## doesn't change that) is a reception; every other first contact is a dig.
func _is_serve_reception(events: Array, index: int) -> bool:
	var previous := index - 1
	while previous >= 0 and str(events[previous].get("action", "")) == "net_cord":
		previous -= 1
	return previous >= 0 and str(events[previous].get("action", "")) == "serve"

func _team_of(event: Dictionary) -> String:
	var team := str(event.get("team", ""))
	if team.is_empty():
		team = str(_slot_by_athlete.get(str(event.get("actor_id", "")), ""))
	return team

func _line_for(event: Dictionary) -> PlayerMatchStats:
	var actor_id := str(event.get("actor_id", ""))
	var team := _team_of(event)
	if actor_id.is_empty() or team.is_empty():
		return null
	var actor_name := str(event.get("actor_name", _name_by_athlete.get(actor_id, actor_id)))
	return result.team(team).ensure_player(actor_id, actor_name)

static func _slot_for_team(state: RallyState, team_data: TeamData) -> String:
	return "a" if team_data == state.team_a else "b"
