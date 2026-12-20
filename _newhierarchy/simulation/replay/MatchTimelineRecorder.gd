class_name MatchTimelineRecorder
extends RefCounted

## Writes a MatchSimulation's MatchTimeline as the match plays (R1): coin tosses, lineups
## and side switches at each set, the decisions taken between rallies, and every rally's
## line-up, touches and point. It reads what the sim already records (the rally's event
## log and per-touch snapshots, the decision events) and never changes the match.
##
## The match clock is the rallies' own ball time plus fixed dead-ball gaps; it only
## orders and spaces events for playback and isn't used by the sim.

## Seconds from one rally's end to the next serve.
const BETWEEN_RALLIES: float = 15.0
## Seconds a substitution or a removal takes.
const SUBSTITUTION_SECONDS: float = 10.0
## M15: seconds before the first serve, for the server's run-up to it.
const OPENING_SECONDS: float = 4.0
## How long after a point the players are still recorded: they land, and finish their moves.
const AFTERMATH_SECONDS: float = 1.5
## Between rallies everyone walks to the next formation at about WALKING_SPEED (metres per
## second), is there SETTLED_SECONDS before the serve (the server, before the run-up), and
## takes at most LONGEST_WALK seconds.
const WALKING_SPEED: float = 2.6
const SETTLED_SECONDS: float = 0.5
const LONGEST_WALK: float = 6.0
## Where a player coming on steps over the sideline: this far from the net and past the line.
const COMES_ON_AT := Vector2(2.5, 1.5)

var timeline := MatchTimeline.new()
var clock: float = 0.0
var _last_team_a_side: float = 0.0
## Where everyone was left after the last rally (athlete key -> Vector3), and which ends and
## set that was in: after a change of ends nobody is drawn walking round.
var _left_at: Dictionary = {}
var _left_side_a: float = 0.0
var _left_in_set: int = 0

func _init(sim: MatchSimulation = null) -> void:
	if sim != null:
		timeline.team_names = {"a": sim.team_a.team_name, "b": sim.team_b.team_name}
		var court: CourtGeometry = sim.court
		if not court.is_standard():
			timeline.court = {"half_length": court.half_length, "half_width": court.half_width, "attack_line": court.attack_line}

## The start of a set: the coin toss (first set and deciding set), the change of ends
## otherwise, and both lineups. Called at the end of the set break.
func record_set_start(sim: MatchSimulation) -> void:
	var set_number := sim.current_set_number()
	if set_number > 1:
		clock += sim.rules.set_interval_seconds
	var side_a := _team_a_side(sim)
	var serving := sim.slot_for_team(sim.serving_team)
	if set_number == 1 or sim.rules.is_deciding_set(set_number):
		var toss := _event(sim, "coin_toss", "match_start" if set_number == 1 else "deciding_set")
		toss.details = {"first_server": serving, "team_a_side": side_a}
		timeline.append(toss)
	elif side_a != _last_team_a_side:
		var switch := _event(sim, "side_switch", "set_start")
		switch.details = {"team_a_side": side_a}
		timeline.append(switch)
	_last_team_a_side = side_a
	for slot in ["a", "b"]:
		var match_data := sim.match_data_for_slot(slot)
		var lineup := _event(sim, "lineup", "set_start")
		lineup.team = slot
		var six: Array = []
		var names := {}
		for athlete in match_data.court_players + match_data.bench_players:
			names[MatchStatsRecorder.athlete_key(athlete)] = "%s %s" % [athlete.first_name, athlete.last_name]
		for athlete in match_data.court_players:
			six.append(MatchStatsRecorder.athlete_key(athlete))
		var liberos: Array = []
		for libero in match_data.liberos:
			liberos.append(MatchStatsRecorder.athlete_key(libero))
		lineup.details = {
			"positions": six,
			"liberos": liberos,
			"acting_libero": MatchStatsRecorder.athlete_key(match_data.acting_libero),
			"libero_plan": match_data.libero_plan.to_dict() if match_data.libero_plan != null else {},
			"serving": slot == serving,
			"names": names,
		}
		timeline.append(lineup)
	if set_number == 1:
		clock += OPENING_SECONDS

## Commands, libero replacements and incomplete-team calls from a decision point.
func record_decisions(sim: MatchSimulation, decision_events: Array) -> void:
	for decision in decision_events:
		var type := str(decision.get("type", ""))
		if not MatchTimeline.EVENT_TYPES.has(type):
			continue
		var event := _event(sim, type, str(decision.get("reason", decision.get("rejected_because", ""))))
		event.team = str(decision.get("team", ""))
		event.rally = int(decision.get("before_rally", sim.rally_number + 1))
		event.details = decision.duplicate(true)
		if not bool(decision.get("applied", true)):
			event.cause = "rejected: " + str(decision.get("rejected_because", ""))
		timeline.append(event)
		if bool(decision.get("applied", true)):
			match type:
				"timeout":
					clock += sim.rules.timeout_seconds
				"technical_timeout":
					clock += sim.rules.technical_timeout_seconds
				"substitution", "forced_removal":
					clock += SUBSTITUTION_SECONDS

## A rally that has just been committed: the line-up for the serve, every touch with the
## ball's trajectory and where everyone was, then the point (and the set or match end).
func record_rally(sim: MatchSimulation, rally: RallyState, score_before: Array, score_event: Dictionary) -> void:
	var side_a := rally.court_side_for(rally.team_a)
	if _last_team_a_side != 0.0 and side_a != _last_team_a_side:
		var switch := _rally_event(rally, "side_switch", "deciding_set", score_before)
		switch.details = {"team_a_side": side_a, "at": rally.rules.deciding_set_switch_at}
		timeline.append(switch)
	_last_team_a_side = side_a

	var start := _rally_event(rally, "rally_start", "", score_before)
	start.team = sim.slot_for_team(rally.serving_team)
	start.actor = MatchStatsRecorder.athlete_key(rally.server)
	start.players = _players_from_tracking(rally.initial_player_tracking_states)
	if rally.record_paths:
		_walk_to_formation(start, rally, side_a)
	timeline.append(start)

	var outcomes: Array = rally.event_log.events
	# R2c: each note goes with its touch; one from before the rally with the line-up.
	var notes := {}
	for note in rally.trace:
		var touch_index := int(note["touch"])
		if not notes.has(touch_index):
			notes[touch_index] = []
		notes[touch_index].append(note)
	start.trace = notes.get(-1, [])
	var touches: Array = rally.event_log.ball_touches
	var contexts: Array = rally.event_log.context_snapshots
	var origin: Vector3 = Vector3.ZERO
	for i in range(outcomes.size()):
		var outcome: AttemptOutcome = outcomes[i]
		var action := str(outcome.metadata.get("action", ""))
		var touch: Dictionary = touches[i] if i < touches.size() else {}
		var context: Dictionary = contexts[i] if i < contexts.size() else {}
		var flight_time := maxf(float(outcome.metadata.get("projected_flight_time", 0.0)), 0.0)
		var event := _rally_event(rally, action if MatchTimeline.EVENT_TYPES.has(action) else "fault",
			str(outcome.metadata.get("result", "")), score_before)
		event.time = clock + maxf(float(context.get("contact_time", 0.0)), 0.0)
		event.actor = MatchStatsRecorder.athlete_key(outcome.actor)
		event.team = _slot_of_name(sim, str(touch.get("team_name", "")))
		var end := VectorData.from_variant(touch.get("position", {}))
		# Each touch starts where the last one sent the ball; the serve from the hand.
		if outcome.metadata.has("flight_origin"):
			origin = VectorData.from_variant(outcome.metadata["flight_origin"])
		if flight_time > 0.0 and outcome.metadata.has("projected_velocity"):
			event.ball = {"origin": origin, "velocity": VectorData.from_variant(touch.get("velocity", {})),
				"gravity_scale": float(touch.get("topspin", 1.0)), "duration": flight_time}
		# The players as they stood at this contact (M12): the snapshot before was taken at
		# the end of the last flight, which is this touch's contact; the first touch has its
		# own, from the rally's start.
		var at_contact: Array = context.get("contact_teams", []) if i == 0 else \
			(contexts[i - 1] as Dictionary).get("teams", []) if i - 1 < contexts.size() else []
		event.players = _players_from_context({"teams": at_contact}, origin)
		# Each player's path from this contact to the next (M12): the planner's waypoints
		# for the window this touch starts, on the timeline's clock.
		var paths := _paths_from_context(context, clock)
		for player in event.players:
			if paths.has(player["athlete"]):
				player["path"] = paths[player["athlete"]]
		event.details = _touch_details(outcome)
		if rally.tracing:
			event.trace = notes.get(i, [])
			event.facts = outcome.metadata
		timeline.append(event)
		origin = end

	clock += rally.ball_time
	var point := _rally_event(rally, "point", str(score_event.get("type", "point")), score_before)
	point.team = sim.slot_for_team(rally.point_winner)
	point.details = {"score_after": [int(sim.score.points[sim.team_a]), int(sim.score.points[sim.team_b])]}
	if rally.record_paths:
		_record_aftermath(point, rally, side_a)
	timeline.append(point)
	_record_score_event(sim, score_event)
	clock += BETWEEN_RALLIES

## M15: the rally's end doesn't stop anyone in mid-air: where everyone's plans take them in the
## seconds after the point.
func _record_aftermath(point: TimelineEvent, rally: RallyState, side_a: float) -> void:
	point.players = _players_from_tracking(rally.player_tracking_states)
	_left_at = {}
	_left_side_a = side_a
	_left_in_set = rally.set_number
	var keys := rally.player_tracking_states.keys()
	keys.sort()
	for index in range(keys.size()):
		var track: PlayerTrack = rally.player_tracking_states[keys[index]]
		var motion := PlayerMovementPlanner.motion_of(track)
		var from: float = rally.ball_time
		point.players[index]["position"] = motion.at(from)
		point.players[index]["path"] = _on_clock(motion.waypoints(from, from + AFTERMATH_SECONDS, PlayerMovementPlanner.PATH_STEP), clock - from)
		var rests: Vector3 = motion.at(from + AFTERMATH_SECONDS)
		_left_at[track.athlete_key] = Vector3(rests.x, 0.0, rests.z)

## M15: the way to the next serve: everyone walks from where the last rally left them, a player
## coming on steps in from the sideline, and the server goes back, then makes their run-up.
func _walk_to_formation(start: TimelineEvent, rally: RallyState, side_a: float) -> void:
	var walks: bool = not _left_at.is_empty() and _left_side_a == side_a and _left_in_set == rally.set_number
	var lead: float = 0.0
	var ways: Array = []
	for player in start.players:
		# The server's run-up, ending at the contact (the rally's time zero).
		var runup: Array = _on_clock(player.get("path", []), clock)
		var arrives: float = (float(runup[0][0]) if not runup.is_empty() else clock) - SETTLED_SECONDS
		var to: Vector3 = Vector3(float(runup[0][1]), 0.0, float(runup[0][3])) if not runup.is_empty() else player["position"]
		var from: Vector3 = to
		if walks:
			var side: float = side_a if str(player["team"]) == "a" else -side_a
			from = _left_at.get(player["athlete"], Vector3(side * COMES_ON_AT.x, 0.0, rally.court().half_width + COMES_ON_AT.y))
		ways.append([from, to, arrives, runup])
		lead = maxf(lead, clock - arrives + from.distance_to(to) / WALKING_SPEED)
	lead = minf(lead, LONGEST_WALK)
	for index in range(start.players.size()):
		var from: Vector3 = ways[index][0]
		var to: Vector3 = ways[index][1]
		var arrives: float = ways[index][2]
		var path: Array = []
		# Eased at both ends, so nobody starts or stops dead.
		for i in range(9):
			var at: Vector3 = from.lerp(to, smoothstep(0.0, 1.0, i / 8.0))
			path.append([lerpf(clock - lead, arrives, i / 8.0), at.x, at.y, at.z])
		path.append_array(ways[index][3])
		start.players[index]["path"] = path

## Waypoints in a rally's own time, moved onto the timeline's clock (`start` is the rally's).
static func _on_clock(path: Array, start: float) -> Array:
	var shifted: Array = []
	for point in path:
		shifted.append([start + float(point[0]), float(point[1]), float(point[2]), float(point[3])])
	return shifted

## A point from a penalty (P6), outside any rally: the point, then any set or match end.
func record_penalty_point(sim: MatchSimulation, slot: String, score_event: Dictionary) -> void:
	var point := _event(sim, "point", "penalty")
	point.team = slot
	point.details = {"score_after": [int(sim.score.points[sim.team_a]), int(sim.score.points[sim.team_b])]}
	timeline.append(point)
	_record_score_event(sim, score_event)

## Set and match ends from a score event (also used when a team is incomplete).
func _record_score_event(sim: MatchSimulation, score_event: Dictionary) -> void:
	var kind := str(score_event.get("type", ""))
	if kind != "set_over" and kind != "match_over":
		return
	var finished: Dictionary = sim.score.previous_set_scores.back()
	var set_end := _event(sim, "set_end", "")
	set_end.set_number = sim.score.previous_set_scores.size()
	set_end.team = sim.slot_for_team(score_event.get("winner"))
	set_end.score = [int(finished[sim.team_a]), int(finished[sim.team_b])]
	set_end.details = {"sets_won": [int(sim.score.sets_won[sim.team_a]), int(sim.score.sets_won[sim.team_b])]}
	timeline.append(set_end)
	if kind == "match_over":
		var match_end := _event(sim, "match_end", "")
		match_end.set_number = set_end.set_number
		match_end.team = set_end.team
		match_end.score = set_end.score.duplicate()
		match_end.details = set_end.details.duplicate(true)
		timeline.append(match_end)

## The set and match ends a team's incompleteness or a default caused (M7d).
func record_concession(sim: MatchSimulation, score_event: Dictionary) -> void:
	var sets_before := timeline.of_type("set_end").size()
	var target := sim.score.previous_set_scores.size()
	# concede_match can finish several sets at once: record each.
	for index in range(sets_before, target):
		var finished: Dictionary = sim.score.previous_set_scores[index]
		var set_end := _event(sim, "set_end", "conceded")
		set_end.set_number = index + 1
		set_end.score = [int(finished[sim.team_a]), int(finished[sim.team_b])]
		set_end.team = "a" if set_end.score[0] > set_end.score[1] else "b"
		timeline.append(set_end)
	if str(score_event.get("type", "")) == "match_over":
		var match_end := _event(sim, "match_end", "conceded")
		match_end.team = sim.slot_for_team(score_event.get("winner"))
		match_end.details = {"sets_won": [int(sim.score.sets_won[sim.team_a]), int(sim.score.sets_won[sim.team_b])]}
		timeline.append(match_end)

func _event(sim: MatchSimulation, type: String, cause: String) -> TimelineEvent:
	var event := TimelineEvent.new()
	event.time = clock
	event.type = type
	event.cause = cause
	event.set_number = sim.current_set_number()
	event.rally = sim.rally_number
	event.score = [int(sim.score.points[sim.team_a]), int(sim.score.points[sim.team_b])]
	return event

func _rally_event(rally: RallyState, type: String, cause: String, score_before: Array) -> TimelineEvent:
	var event := TimelineEvent.new()
	event.time = clock
	event.type = type
	event.cause = cause
	event.set_number = rally.set_number
	event.rally = rally.rally_number
	event.score = score_before.duplicate()
	return event

static func _team_a_side(sim: MatchSimulation) -> float:
	var state := RallyState.new()
	state.rules = sim.rules
	state.team_a = sim.team_a
	state.team_b = sim.team_b
	state.set_number = sim.current_set_number()
	state.team_a_initial_side = sim.team_a_initial_side
	state.team_a_fifth_set_side = sim.team_a_fifth_set_side
	return state.court_side_for(sim.team_a)

static func _players_from_tracking(states: Dictionary) -> Array:
	var players: Array = []
	var keys := states.keys()
	keys.sort()
	for key in keys:
		var state: PlayerTrack = states[key]
		var player := {
			"team": state.team_slot,
			"athlete": state.athlete_key,
			"name": state.player_name,
			"position": state.position,
			"facing": 0.0,
			"action": state.movement_state,
			"intent": state.movement_intent,
		}
		if not state.path.is_empty():
			player["path"] = state.path
		players.append(player)
	return players

static func _players_from_context(context: Dictionary, ball_target: Vector3) -> Array:
	var players: Array = []
	for team_context in context.get("teams", []):
		if not team_context is Dictionary or team_context.is_empty():
			continue
		var slot := str(team_context.get("team_slot", ""))
		for player in team_context.get("players", []):
			var position := VectorData.from_variant(player.get("position", {}))
			var movement: Dictionary = player.get("internal_state", {}).get("movement", {})
			var to_ball := ball_target - position
			players.append({
				"team": slot,
				"athlete": str(player.get("athlete_key", "")),
				"name": str(player.get("player_name", "")),
				"position": position,
				"facing": atan2(to_ball.z, to_ball.x),
				"action": str(movement.get("state", player.get("internal_state", {}).get("phase_focus", ""))),
				"intent": str(movement.get("intent", "")),
			})
	return players

## Athlete key -> [[time, x, y, z], …]: each player's recorded path in a touch's window,
## with times moved onto the timeline's clock (`clock` is the rally's start).
static func _paths_from_context(context: Dictionary, clock: float) -> Dictionary:
	var paths := {}
	for team_context in context.get("teams", []):
		if not team_context is Dictionary:
			continue
		for player in team_context.get("players", []):
			var path: Array = player.get("internal_state", {}).get("movement", {}).get("path", [])
			if path.is_empty():
				continue
			paths[str(player.get("athlete_key", ""))] = _on_clock(path, clock)
	return paths

## The attempt facts a touch's details keep, in this order. A constant (P2): written in the
## loop, the list was built afresh for every touch of every rally.
const TOUCH_DETAIL_KEYS: Array[String] = ["serve_type", "serve_aggression", "set_quality", "set_lane", "technique", "fault", "rule",
		"fault_kind", "reception_grade", "block_result", "lands_in", "out_kind", "serve_speed_kmh",
		"attack_type", "dump", "overpass_attack", "dog_shot",
		"libero_set_noticed", "libero_front_zone_overhand_set", "contact_adjustment", "hitter_late_by", "bad_set_rescue", "out_of_net", "external_space"]

static func _touch_details(outcome: AttemptOutcome) -> Dictionary:
	var details := {"success": outcome.success, "terminal": outcome.terminal}
	for key in TOUCH_DETAIL_KEYS:
		if outcome.metadata.has(key):
			details[key] = outcome.metadata[key]
	return details

static func _slot_of_name(sim: MatchSimulation, team_name: String) -> String:
	if team_name == sim.team_a.team_name:
		return "a"
	if team_name == sim.team_b.team_name:
		return "b"
	return ""
