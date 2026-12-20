class_name RallyRecorder
extends RefCounted

## Writes a rally down as RallyEngine plays it: each touch's ball flight and the snapshot of
## who stood where, faults, the net's own touch on a serve, and the step text for the debug
## views. It decides nothing and rolls nothing.

## Flight times for touches that don't project their own trajectory: a missed dig
## dropping to the floor, and a touch-rule fault (play stops). Serve, attack and block
## fly with BallFlight (M2c); pass and set project their own.
const PLANNED_FLIGHT_TIMES := {"dig": 0.0, "fault": 0.0}

## A serve that clipped the tape and rolled over. It is the net's touch, not a player's
## (no actor), recorded so the replay shows the ball's new path and the record shows why
## the reception was hard.
static func record_net_cord(engine: RallyEngine, ctx: RallyState, net_cord: Dictionary) -> void:
	var outcome := AttemptOutcome.new()
	outcome.actor = null
	outcome.success = true
	outcome.terminal = false
	outcome.metadata["action"] = "net_cord"
	outcome.metadata["result"] = AttemptResults.NET_CORD_OVER
	outcome.metadata["flight_origin"] = VectorData.to_dict(net_cord["origin"])
	outcome.metadata["gravity_scale"] = 1.0
	outcome.metadata["projected_topspin"] = 1.0
	outcome.metadata["projected_velocity"] = VectorData.to_dict(net_cord["velocity"])
	outcome.metadata["projected_target_position"] = VectorData.to_dict(net_cord["target"])
	outcome.metadata["projected_flight_time"] = float(net_cord["time"])
	ctx.event_log.add(outcome)
	record_ball_touch(engine, ctx, outcome, "net_cord", ctx.serving_team, ctx.team_with_ball)
	log_action(engine, ctx, "NET CORD", outcome, ctx.serving_team)

static func record_rule_fault(engine: RallyEngine, ctx: RallyState, actor: AthleteData, fault: String, rule: String,
		faulting_team: TeamData, other_team: TeamData, phase: String, details: Dictionary) -> void:
	var outcome := AttemptOutcome.new()
	outcome.actor = actor
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = other_team
	outcome.metadata["action"] = "fault"
	outcome.metadata["fault"] = fault
	outcome.metadata["rule"] = rule
	outcome.metadata["attempted_phase"] = phase
	outcome.metadata["result"] = fault
	for key in details:
		outcome.metadata[key] = details[key]
	engine._apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	record_ball_touch(engine, ctx, outcome, "fault", faulting_team, other_team)
	log_action(engine, ctx, "FAULT", outcome, faulting_team)

static func log_action(engine: RallyEngine, ctx: RallyState, action: String, outcome: AttemptOutcome, team: TeamData) -> void:
	if not engine.record_detail and not engine.echo_to_console:
		return
	var athlete_name := athlete_name(outcome.actor)
	var result := str(outcome.metadata.get("result", ""))
	emit_step(engine, ctx,
		"[Rally %d] %s | %s: %s (%s)"
		% [ctx.rally_number, team.team_name, athlete_name, action, result]
	)

static func log_rally_end(engine: RallyEngine, ctx: RallyState) -> void:
	if not engine.record_detail and not engine.echo_to_console:
		return
	emit_step(engine, ctx, "[Rally %d] RALLY END: %s wins point" % [ctx.rally_number, ctx.point_winner.team_name])

static func athlete_name(athlete: AthleteData) -> String:
	if athlete == null:
		return "Unknown Athlete"

	return "%s %s" % [athlete.first_name, athlete.last_name]

static func record_ball_touch(engine: RallyEngine, ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, target_team: TeamData) -> void:
	ctx.touch_count += 1
	_meet_the_ball(ctx, outcome, phase)
	var flight: Dictionary = {}
	if not outcome.metadata.has("projected_velocity"):
		flight = _planned_ball_flight(ctx, outcome, phase, source_team, target_team)
	ctx.ball_time += _ball_flight_time(ctx, outcome, flight)
	var snapshot := _build_ball_snapshot(ctx, outcome, phase, source_team, flight)
	ctx.ball_position = snapshot["position"]
	ctx.ball_velocity = snapshot["velocity"]
	ctx.ball_topspin = snapshot["topspin"]
	var before := {}
	var window_start: float = ctx.movement_time
	if ctx.tracing:
		for athlete in ctx.tracking_by_athlete:
			before[athlete] = (ctx.tracking_by_athlete[athlete] as PlayerTrack).position
	var contact_time: float = ctx.movement_time
	# P2: the ball on the floor ends the rally, and in a background match nothing reads where
	# the players went after it (the timeline reads the line-up at the serve; the replay, the
	# step view and the trace, which do, are detail only), so that last move isn't planned.
	if phase != "landing" or engine.record_detail or ctx.tracing:
		PlayerMovementPlanner.advance_phase(ctx, phase, source_team, target_team, outcome, ctx.ball_time)
	if ctx.tracing:
		RallyTrace.movement(ctx, phase, [source_team, target_team], before, window_start)
	outcome.metadata["ball_snapshot"] = _serialise_ball_snapshot(snapshot)
	ctx.event_log.add_ball_touch(outcome.metadata["ball_snapshot"])
	if not engine.record_detail:
		# Background match (P2): only the timing the stats and the timeline read.
		ctx.event_log.add_context_snapshot({"phase": phase, "contact_time": contact_time, "timestamp": ctx.ball_time})
		return
	# Built once and shared: nothing changes a snapshot after it is recorded (P2).
	var phase_context: Dictionary = _build_phase_context_snapshot(ctx, phase, outcome, source_team, target_team)
	phase_context["contact_time"] = contact_time
	for index in range(2):
		var match_data: TeamMatchData = ctx.match_data_for([source_team, target_team][index])
		if match_data != null:
			var players: Array = phase_context["teams"][index]["players"]
			for place in range(players.size()):
				var track: PlayerTrack = ctx.tracking_by_athlete.get(match_data.court_players[place])
				if track != null:
					track.snapshot = players[place]
	if ctx.touch_count == 1:
		# M12: where everyone stood at the first contact (the serve), for the replay. Later
		# touches take theirs from the snapshot before, built at the end of that flight.
		phase_context["contact_teams"] = _contact_teams(ctx, phase, outcome, source_team, target_team)
	ctx.phase_context = phase_context
	ctx.phase_context_history.append(phase_context)
	ctx.event_log.add_context_snapshot(phase_context)

	emit_step(engine, ctx,
		"[Rally %d] BALL %s | pos=%s vel=%s topspin=%.3f"
		% [
			ctx.rally_number,
			phase.to_upper(),
			str(snapshot["position"]),
			str(snapshot["velocity"]),
			snapshot["topspin"]
		]
	)

## M15: whoever plays the ball is planned to it from where they were as it was sent
## (PlayerMovementPlanner.meet_ball), and has to have got there. The blockers went up in the
## set's flight; a landing's actor is only the last to send the ball, and a positional or
## service-clock fault has nobody at it.
static func _meet_the_ball(ctx: RallyState, outcome: AttemptOutcome, phase: String) -> void:
	if outcome.actor == null or ctx.movement_time <= 0.0:
		return
	var ball: Vector3 = VectorData.from_dict(outcome.metadata.get("flight_origin", {}), ctx.ball_position)
	var result: String = str(outcome.metadata.get("result", ""))
	if phase == "block":
		if result != AttemptResults.BLOCK_NO_TOUCH:
			MovementCheck.contact(ctx, outcome.actor, ball, "block")
		return
	var kind: String = str({"attack": "attack", "set": "set", "receive": "pass", "dig": "pass"}.get(
		str(outcome.metadata.get("attempted_phase", "")) if phase == "fault" else phase, ""))
	if kind.is_empty():
		return
	if ctx.ball_met_by != outcome.actor:
		PlayerMovementPlanner.meet_ball(ctx, outcome.actor, ball, kind)
	if phase != "fault" and result != AttemptResults.DIG_NOT_REACHED:
		MovementCheck.contact(ctx, outcome.actor, ball, kind)

## Corrects a player's entry in the last snapshot after their plan for its window changed.
static func correct_snapshot(state: PlayerTrack) -> void:
	if state.snapshot.is_empty():
		return
	state.snapshot["position"] = VectorData.to_dict(state.position)
	state.snapshot["internal_state"]["movement"] = TeamMatchData.movement_snapshot(state)

## M15: the ball in the air is played `time` seconds after it was sent, at `point`, not where
## and when its record said: the record, the rally clock and everyone's window end there.
static func end_flight_at(ctx: RallyState, outcome: AttemptOutcome, point: Vector3, time: float) -> void:
	outcome.metadata["projected_target_position"] = VectorData.to_dict(point)
	outcome.metadata["projected_flight_time"] = time
	var snapshot: Dictionary = outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = VectorData.to_dict(point)
	ctx.ball_position = point
	play_window_until(ctx, ctx.window_start + time)

## Moves the rally clock, and everyone's plans with it, to `time`.
static func play_window_until(ctx: RallyState, time: float) -> void:
	ctx.ball_time = time
	PlayerMovementPlanner.retime_window(ctx, time)

static func _ball_flight_time(_ctx: RallyState, outcome: AttemptOutcome, flight: Dictionary) -> float:
	if outcome.metadata.has("projected_flight_time"):
		return maxf(float(outcome.metadata.get("projected_flight_time", 0.0)), 0.0)
	return float(flight.get("travel_time", 0.0))

static func _build_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, flight: Dictionary) -> Dictionary:
	if outcome.metadata.has("projected_velocity"):
		return _projected_ball_snapshot(ctx, outcome, phase, source_team)

	var origin: Vector3 = flight["origin"]
	var target: Vector3 = flight["target"]
	var travel_time: float = maxf(float(flight["travel_time"]), 0.01)
	# Straight-line velocity plus the lift needed to cancel gravity over the flight.
	var velocity: Vector3 = (target - origin) / travel_time
	velocity.y += 0.5 * BallFlight.GRAVITY * travel_time

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": athlete_name(outcome.actor),
		"team_name": source_team.team_name if source_team != null else "",
		"position": target,
		"velocity": velocity,
		"topspin": 1.0,
		"result": str(outcome.metadata.get("result", ""))
	}

static func _projected_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData) -> Dictionary:
	var position: Vector3 = ctx.ball_position
	var velocity: Vector3 = VectorData.from_dict(outcome.metadata.get("projected_velocity", {}), Vector3.ZERO)
	var target_position: Vector3 = VectorData.from_dict(outcome.metadata.get("projected_target_position", {}), position)
	# The replay's "topspin" is the flight's gravity scale (legacy's name for it).
	var topspin: float = float(outcome.metadata.get("gravity_scale", 1.0))

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": athlete_name(outcome.actor),
		"team_name": source_team.team_name if source_team != null else "",
		"position": target_position,
		"velocity": velocity,
		"topspin": topspin,
		"result": str(outcome.metadata.get("result", ""))
	}

static func _build_phase_context_snapshot(ctx: RallyState, phase: String, outcome: AttemptOutcome, source_team: TeamData, target_team: TeamData) -> Dictionary:
	var source_match_data: TeamMatchData = ctx.match_data_for(source_team)
	var target_match_data: TeamMatchData = ctx.match_data_for(target_team)
	var source_side: float = ctx.court_side_for(source_team)
	var target_side: float = ctx.court_side_for(target_team)
	var source_context: Dictionary = {}
	var target_context: Dictionary = {}

	if source_match_data != null:
		source_context = source_match_data.build_phase_context(
			phase,
			source_side,
			outcome.actor,
			true,
			ctx.player_tracking_states,
			ctx.ball_time
		)
	if target_match_data != null:
		target_context = target_match_data.build_phase_context(
			phase,
			target_side,
			outcome.actor,
			false,
			ctx.player_tracking_states,
			ctx.ball_time
		)

	var position: Vector3 = ctx.ball_position
	var velocity: Vector3 = ctx.ball_velocity
	var target_position := Vector3.ZERO
	match phase:
		"serve":
			target_position = ctx.serve_target
		"receive", "dig":
			target_position = VectorData.from_dict(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
		"set":
			target_position = VectorData.from_dict(outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
		"attack":
			target_position = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var target_snapshot := {}
	if target_position != Vector3.ZERO:
		target_snapshot = VectorData.to_dict(target_position)
	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": athlete_name(outcome.actor),
		"timestamp": ctx.ball_time,
		"ball_state": {
			"position": VectorData.to_dict(position),
			"velocity": VectorData.to_dict(velocity),
			"topspin": ctx.ball_topspin
		},
		"target_position": target_snapshot,
		"teams": [source_context, target_context]
	}

## Each team's players as they stood at the rally's start (M12), from the tracking states
## the planner set up before anyone moved.
static func _contact_teams(ctx: RallyState, phase: String, outcome: AttemptOutcome, source_team: TeamData, target_team: TeamData) -> Array:
	var teams: Array = []
	for pair in [[source_team, true], [target_team, false]]:
		var match_data: TeamMatchData = ctx.match_data_for(pair[0])
		teams.append({} if match_data == null else match_data.build_phase_context(phase, ctx.court_side_for(pair[0]),
			outcome.actor, pair[1], ctx.initial_player_tracking_states, 0.0))
	return teams

## Where a touch without its own projected trajectory (a missed dig, a touch-rule fault)
## leaves the ball. Like the projected touches, the snapshot's position is where the ball
## is going.
static func _planned_ball_flight(ctx: RallyState, _outcome: AttemptOutcome, phase: String, _source_team: TeamData, _target_team: TeamData) -> Dictionary:
	var travel_time: float = float(PLANNED_FLIGHT_TIMES.get(phase, 0.0))
	match phase:
		"dig":
			# A dig that never reached the ball: the ball stays where it was; its landing
			# is recorded next.
			return {"origin": ctx.ball_position, "target": ctx.ball_position, "travel_time": 0.0}
	return {"origin": ctx.ball_position, "target": ctx.ball_position, "travel_time": travel_time}

static func set_assessment_summary(ctx: RallyState) -> String:
	if ctx.chosen_set_option.is_empty():
		return "[Rally %d] SET READ | no viable set options found after pass trajectory assessment" % ctx.rally_number

	return "[Rally %d] SET READ | > %s selected (difficulty=%.2f, time=%.2fs, lane=%s)" % [
		ctx.rally_number,
		str(ctx.chosen_set_option.get("attacker_name", "")),
		float(ctx.chosen_set_option.get("set_difficulty", 0.0)),
		float(ctx.chosen_set_option.get("set_time", 0.0)),
		str(ctx.chosen_set_option.get("attack_lane", ""))
	]

static func _serialise_ball_snapshot(snapshot: Dictionary) -> Dictionary:
	var position: Vector3 = snapshot["position"]
	var velocity: Vector3 = snapshot["velocity"]
	return {
		"touch_index": snapshot["touch_index"],
		"phase": snapshot["phase"],
		"actor_name": snapshot["actor_name"],
		"team_name": snapshot["team_name"],
		"position": VectorData.to_dict(position),
		"velocity": VectorData.to_dict(velocity),
		"topspin": snapshot["topspin"],
		#"timestamp": snapshot["timestamp"],
	}

static func log_phase(engine: RallyEngine, ctx: RallyState, phase: String, message: String, team: TeamData = null, athlete: AthleteData = null) -> void:
	if ctx != null and engine.workflow_log != null and engine.workflow_log.verbosity >= SimulationEventLog.Verbosity.BASIC:
		var team_name := "N/A"
		var athlete_name := "N/A"
		if team != null:
			team_name = team.team_name
		if athlete != null:
			athlete_name = "%s %s" % [athlete.first_name, athlete.last_name]
		emit_step(engine, ctx, "[Sim][%s] %s | Team=%s | Player=%s" % [phase, message, team_name, athlete_name])

	if engine.workflow_log == null:
		return
	engine.workflow_log.log(phase, message, team, athlete)

static func emit_step(engine: RallyEngine, ctx: RallyState, message: String) -> void:
	if ctx != null:
		ctx.step_messages.append(message)
	if engine.echo_to_console:
		print(message)
