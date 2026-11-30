extends RefCounted

class_name RallyEngine

const SetPlayAnalysisScript = preload("res://_newhierarchy/simulation/tactics/SetPlayAnalysis.gd")
const PlayerMovementPlannerScript = preload("res://_newhierarchy/simulation/team/PlayerMovementPlanner.gd")

var rng:RandomNumberGenerator
var workflow_log: SimulationEventLog
## When true, rally step messages are also printed to stdout (debug scenes).
var echo_to_console: bool = false

const NET_HEIGHT: float = 2.43
const CONTACT_HEIGHT_MARGIN: float = 0.35
const GRAVITY: float = 9.8
const SERVE_CONTACT_HEIGHT: float = 2.7
const RECEIVE_CONTACT_HEIGHT: float = 0.9
const DIG_CONTACT_HEIGHT: float = 0.8
## Flight times for touches that don't project their own trajectory yet.
const PLANNED_FLIGHT_TIMES := {"serve": 0.78, "attack": 0.38, "block": 0.24}

func _init(_rng, _workflow_log: SimulationEventLog = null) -> void:
	rng = _rng
	workflow_log = _workflow_log

func Resolve(ctx: RallyState) -> RallyState:
	PlayerMovementPlannerScript.initialise_rally_tracking(ctx)
	_log_phase(ctx, "pre serve", "Choosing serving strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_serving_strategy(ctx)
	_log_phase(ctx, "pre serve - receiving team", "Choosing serve-receive strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_receiving_strategy(ctx)

	var current_result:RallyState = _resolve_serve(ctx)

	while not current_result.is_terminal:
		match current_result.next_phase:
			SimEnums.Phase.Receive:

				_log_phase(ctx, "receive", "Executing receive. Choosing serve receiver/resolving outcome", current_result.team_with_ball)
				current_result = _resolve_pass(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Set:
				if current_result.chosen_set_option.is_empty():
					_assess_set_phase(current_result)
				_log_phase(ctx, "pass", "Defending team assessing likely set threats.", current_result.team_without_ball)
				_log_phase(ctx, "set", "Choosing set option.", current_result.team_with_ball)
				current_result = _resolve_set(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Attack:
				_log_phase(ctx, "attack", "Attackers reacting to the actual set trajectory.", current_result.team_with_ball)
				_log_phase(ctx, "defence", "Defending team reacting to set.", current_result.team_without_ball)
				_log_phase(ctx, "attack", "Attacker assessing defence and attack type.", current_result.team_with_ball)
				current_result = _resolve_attack(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Block:
				current_result = _resolve_block(current_result)
				if current_result.is_terminal: break

				_log_phase(ctx, "rally", "Resolving continuation after block phase.")
				current_result = _resolve_defence_phase(current_result)
				if current_result.is_terminal: break

	_log_rally_end(current_result)
	return current_result

func _resolve_serve(ctx: RallyState) -> RallyState:
	_log_phase(ctx, "serve", "Executing serve.", ctx.serving_team, ctx.server)
	var server: AthleteStats = ctx.server
	if server == null and ctx.serving_team_match_data != null:
		server = ctx.serving_team_match_data.get_server()
	if server == null:
		server = ctx.serving_team.get_server()
	var attempt := ServeAttempt.new(server, ctx, rng)

	var outcome := attempt.resolve()
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "serve", ctx.serving_team, ctx.team_with_ball)
	_log_action(ctx, "SERVE", outcome, ctx.serving_team)

	ctx.next_phase = SimEnums.Phase.Receive
	return ctx

func _resolve_pass(ctx: RallyState) -> RallyState:

	_log_phase(ctx, "prePass", "TODO: consult strategy to decide if attacking (dog-shotting the serve), or setting off the serve is a desirable option")
	if true: #how do we decide this?
		ctx.next_phase = SimEnums.Phase.Set

	var passer = ctx.team_with_ball.teamStrategy.choose_passer_for_ball(
		ctx.team_with_ball_match_data,
		ctx.ball_position,
		ctx.court_side_for(ctx.team_with_ball)
	)
	_log_phase(ctx, "pass", "Executing pass.", ctx.team_with_ball, passer)
	var attempt := PassAttempt.new(passer, ctx, rng)

	var outcome := attempt.resolve()

	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	ctx.last_pass_target = _vector3_from_metadata(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
	_assess_set_phase(ctx)
	_record_ball_touch(ctx, outcome, "receive", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "RECEIVE", outcome, ctx.team_with_ball)

	return ctx

func _resolve_set(ctx:RallyState) -> RallyState:

	_log_phase(ctx, "prePass", "TODO: consult strategy to decide if attacking (dumping) is a desirable option")
	if true:
		ctx.next_phase = SimEnums.Phase.Attack

	var setter = ctx.team_with_ball.teamStrategy.choose_setter(ctx.team_with_ball_match_data, rng)
	if ctx.chosen_set_option.is_empty():
		_assess_set_phase(ctx, setter)
	_log_phase(ctx, "set", "Executing set.", ctx.team_with_ball, setter)
	var attempt := SetAttempt.new(setter, ctx, rng)

	var outcome := attempt.resolve()
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "set", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "SET", outcome, ctx.team_with_ball)

	return ctx

func _resolve_attack(ctx:RallyState) -> RallyState:
	ctx.next_phase = SimEnums.Phase.Block
	var attacker: AthleteStats = ctx.chosen_set_option.get("attacker", null)
	if attacker == null:
		attacker = ctx.team_with_ball.teamStrategy.choose_attacker(ctx.team_with_ball_match_data, rng)
	_log_phase(ctx, "attack", "Executing spike.", ctx.team_with_ball, attacker)
	var attempt := AttackAttempt.new(attacker, ctx, rng)

	var outcome := attempt.resolve()
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "attack", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "SPIKE", outcome, ctx.team_with_ball)

	return ctx

func _resolve_block(ctx:RallyState) -> RallyState:
	var blocker = ctx.chosen_blocker
	if blocker == null:
				blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	if blocker == null:
		blocker = ctx.team_without_ball.teamStrategy.choose_blocker(ctx.team_without_ball_match_data, rng)
	_log_phase(ctx, "block", "Executing block.", ctx.team_without_ball, blocker)
	var attempt := BlockAttempt.new(blocker, ctx, rng)

	var outcome := attempt.resolve()
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "block", ctx.team_without_ball, ctx.team_with_ball)
	_log_action(ctx, "BLOCK ATTEMPT", outcome, ctx.team_without_ball)

	return ctx

func _resolve_defence_phase(ctx:RallyState) -> RallyState:
	var previous_team_without_ball: TeamData = ctx.team_without_ball
	var previous_team_without_ball_match_data: TeamMatchData = ctx.team_without_ball_match_data
	ctx.team_without_ball = ctx.team_with_ball
	ctx.team_without_ball_match_data = ctx.team_with_ball_match_data
	ctx.team_with_ball = previous_team_without_ball
	ctx.team_with_ball_match_data = previous_team_without_ball_match_data
	_reset_sideout_assessment(ctx)
	return ctx

func _apply_outcome(ctx: RallyState, outcome: AttemptOutcome) -> void:
	if outcome.terminal:
		ctx.is_terminal = true
		ctx.point_winner = outcome.point_winner

func _log_action(ctx: RallyState, action: String, outcome: AttemptOutcome, team: TeamData) -> void:
	var athlete_name := _athlete_name(outcome.actor)
	var result := str(outcome.metadata.get("result", ""))
	_emit_step(ctx,
		"[Rally %d] %s | %s: %s (%s)"
		% [ctx.rally_number, team.teamName, athlete_name, action, result]
	)

func _log_rally_end(ctx: RallyState) -> void:
	_emit_step(ctx, "[Rally %d] RALLY END: %s wins point" % [ctx.rally_number, ctx.point_winner.teamName])

func _athlete_name(athlete: AthleteStats) -> String:
	if athlete == null:
		return "Unknown Athlete"

	return "%s %s" % [athlete.firstName, athlete.lastName]

func _record_ball_touch(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, target_team: TeamData) -> void:
	ctx.touch_count += 1
	var flight: Dictionary = {}
	if not outcome.metadata.has("projected_velocity"):
		flight = _planned_ball_flight(ctx, outcome, phase, source_team, target_team)
	ctx.ball_time += _ball_flight_time(ctx, outcome, flight)
	var snapshot := _build_ball_snapshot(ctx, outcome, phase, source_team, flight)
	ctx.ball_position = snapshot["position"]
	ctx.ball_velocity = snapshot["velocity"]
	ctx.ball_topspin = snapshot["topspin"]
	PlayerMovementPlannerScript.advance_phase(ctx, phase, source_team, target_team, outcome, ctx.ball_time)
	var phase_context: Dictionary = _build_phase_context_snapshot(ctx, phase, outcome, source_team, target_team)
	ctx.phase_context = phase_context
	ctx.phase_context_history.append(phase_context.duplicate(true))
	outcome.metadata["ball_snapshot"] = _serialise_ball_snapshot(snapshot)
	outcome.metadata["phase_context"] = phase_context.duplicate(true)
	ctx.event_log.add_ball_touch(_serialise_ball_snapshot(snapshot))
	ctx.event_log.add_context_snapshot(phase_context.duplicate(true))

	_emit_step(ctx,
		"[Rally %d] BALL %s | pos=%s vel=%s topspin=%.3f"
		% [
			ctx.rally_number,
			phase.to_upper(),
			str(snapshot["position"]),
			str(snapshot["velocity"]),
			snapshot["topspin"]
		]
	)

func _ball_flight_time(_ctx: RallyState, outcome: AttemptOutcome, flight: Dictionary) -> float:
	if outcome.metadata.has("projected_flight_time"):
		return maxf(float(outcome.metadata.get("projected_flight_time", 0.0)), 0.0)
	return float(flight.get("travel_time", 0.0))

func _build_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, flight: Dictionary) -> Dictionary:
	if outcome.metadata.has("projected_velocity"):
		return _projected_ball_snapshot(ctx, outcome, phase, source_team)

	var origin: Vector3 = flight["origin"]
	var target: Vector3 = flight["target"]
	var travel_time: float = maxf(float(flight["travel_time"]), 0.01)
	# Straight-line velocity plus the lift needed to cancel gravity over the flight.
	var velocity: Vector3 = (target - origin) / travel_time
	velocity.y += 0.5 * GRAVITY * travel_time

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"team_name": source_team.teamName if source_team != null else "",
		"position": target,
		"velocity": velocity,
		"topspin": 1.0,
		"result": str(outcome.metadata.get("result", ""))
	}

func _projected_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData) -> Dictionary:
	var position: Vector3 = ctx.ball_position
	var velocity: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_velocity", {}), Vector3.ZERO)
	var target_position: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), position)
	var topspin: float = 1

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"team_name": source_team.teamName if source_team != null else "",
		"position": target_position,
		"velocity": velocity,
		"topspin": topspin,
		"result": str(outcome.metadata.get("result", ""))
	}

func _build_phase_context_snapshot(ctx: RallyState, phase: String, outcome: AttemptOutcome, source_team: TeamData, target_team: TeamData) -> Dictionary:
	var source_match_data: TeamMatchData = _match_data_for_team(ctx, source_team)
	var target_match_data: TeamMatchData = _match_data_for_team(ctx, target_team)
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
		"receive":
			target_position = _vector3_from_metadata(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
		"set":
			target_position = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
		"attack":
			target_position = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var target_snapshot := {}
	if target_position != Vector3.ZERO:
		target_snapshot = {"x": target_position.x, "y": target_position.y, "z": target_position.z}
	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"timestamp": ctx.ball_time,
		"ball_state": {
			"position": {"x": position.x, "y": position.y, "z": position.z},
			"velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z},
			"topspin": ctx.ball_topspin
		},
		"target_position": target_snapshot,
		"teams": [source_context, target_context]
	}

## Where a touch without its own projected trajectory (serve, attack, block) sends the
## ball. Like the projected touches, the snapshot's position is where the ball is going:
## the next contact point. Everything is built in team-relative space so both ends of the
## court behave identically. M2's DigAttempt will start from the attack's landing point.
func _planned_ball_flight(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, target_team: TeamData) -> Dictionary:
	var source_side: float = ctx.court_side_for(source_team)
	var target_side: float = ctx.court_side_for(target_team)
	var travel_time: float = float(PLANNED_FLIGHT_TIMES.get(phase, 0.5))
	match phase:
		"serve":
			return {
				"origin": _serve_contact_point(ctx, outcome.actor, source_team, source_side),
				"target": _serve_reception_point(ctx, target_side),
				"travel_time": travel_time
			}
		"attack":
			var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
			if contact == Vector3.ZERO:
				contact = CourtGeometry.to_world(Vector3(1.0, NET_HEIGHT + CONTACT_HEIGHT_MARGIN, 0.0), source_side)
			return {
				"origin": contact,
				"target": _attack_landing_point(contact, target_side),
				"travel_time": travel_time
			}
		"block":
			return _block_flight(ctx, outcome, source_side, target_side, travel_time)
	return {"origin": ctx.ball_position, "target": ctx.ball_position, "travel_time": travel_time}

func _serve_contact_point(ctx: RallyState, server: AthleteStats, serving_team: TeamData, serving_side: float) -> Vector3:
	var local := Vector3(CourtGeometry.HALF_LENGTH + 0.9, SERVE_CONTACT_HEIGHT, 0.0)
	var match_data: TeamMatchData = _match_data_for_team(ctx, serving_team)
	if match_data != null and server != null:
		var stand: Vector3 = CourtGeometry.to_team_relative(
			match_data.get_phase_position_for_player(server, "serve", serving_side, server, true),
			serving_side
		)
		local = Vector3(maxf(stand.x, CourtGeometry.HALF_LENGTH), SERVE_CONTACT_HEIGHT, stand.z)
	return CourtGeometry.to_world(local, serving_side)

## The serve plan's target, at the height the receiver plays it.
func _serve_reception_point(ctx: RallyState, receiving_side: float) -> Vector3:
	var local := Vector3(CourtGeometry.HALF_LENGTH - 3.2, 0.0, 0.0)
	if ctx.serve_target != Vector3.ZERO:
		local = CourtGeometry.to_team_relative(ctx.serve_target, receiving_side)
	local.y = RECEIVE_CONTACT_HEIGHT
	return CourtGeometry.to_world(local, receiving_side)

## Where an attack comes down in the defending team's half, at dig height. The attacker
## hits somewhere between line (same sideline) and cross-court (the far sideline).
func _attack_landing_point(contact: Vector3, defending_side: float) -> Vector3:
	var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, defending_side)
	var cross_amount: float = rng.randf()
	var z: float = lerpf(contact_local.z, -contact_local.z, cross_amount) + rng.randf_range(-1.0, 1.0)
	z = clampf(z, -(CourtGeometry.HALF_WIDTH - 0.3), CourtGeometry.HALF_WIDTH - 0.3)
	var depth: float = rng.randf_range(CourtGeometry.ATTACK_LINE, CourtGeometry.HALF_LENGTH - 0.8)
	return CourtGeometry.to_world(Vector3(depth, DIG_CONTACT_HEIGHT, z), defending_side)

## The block touch starts at the net in front of the attack. A stuffed ball drops into the
## attacking team's half, a soft touch stays in the blockers' half (they play it next),
## and a ball that beats the block carries on to its landing point.
func _block_flight(ctx: RallyState, outcome: AttemptOutcome, blocking_side: float, attacking_side: float, travel_time: float) -> Dictionary:
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var block_z: float = CourtGeometry.to_team_relative(contact, blocking_side).z if contact != Vector3.ZERO else 0.0
	var origin: Vector3 = CourtGeometry.to_world(Vector3(0.3, NET_HEIGHT + CONTACT_HEIGHT_MARGIN, block_z), blocking_side)
	var target: Vector3
	if outcome.terminal and outcome.success:
		var attacking_z: float = CourtGeometry.to_team_relative(origin, attacking_side).z
		target = CourtGeometry.to_world(Vector3(rng.randf_range(0.5, 2.5), 0.0, attacking_z), attacking_side)
	elif outcome.terminal:
		target = ctx.ball_position
	else:
		var z: float = clampf(block_z + rng.randf_range(-1.0, 1.0), -(CourtGeometry.HALF_WIDTH - 0.3), CourtGeometry.HALF_WIDTH - 0.3)
		target = CourtGeometry.to_world(Vector3(rng.randf_range(2.0, 4.5), DIG_CONTACT_HEIGHT, z), blocking_side)
	return {"origin": origin, "target": target, "travel_time": travel_time}

func _match_data_for_team(ctx: RallyState, team: TeamData) -> TeamMatchData:
	if team == ctx.team_without_ball:
		return ctx.team_without_ball_match_data
	if team == ctx.team_with_ball:
		return ctx.team_with_ball_match_data
	if team == ctx.serving_team:
		return ctx.serving_team_match_data
	if team == ctx.receiving_team:
		return ctx.receiving_team_match_data
	return null

func _assess_set_phase(ctx: RallyState, provided_setter: AthleteStats = null) -> void:
	if ctx == null or ctx.team_with_ball == null or ctx.team_with_ball_match_data == null:
		return

	var setter: AthleteStats = provided_setter
	if setter == null:
		setter = ctx.team_with_ball.teamStrategy.choose_setter(ctx.team_with_ball_match_data, rng)
	if setter == null:
		return

	var side_with_ball := ctx.court_side_for(ctx.team_with_ball)
	var set_origin := ctx.last_pass_target
	if set_origin == Vector3.ZERO:
		set_origin = Vector3(side_with_ball * 1.0, max(float(setter.jumpSetHeight), 2.4), 0.0)

	ctx.set_options = SetPlayAnalysisScript.evaluate_attacking_options(
		set_origin,
		side_with_ball,
		ctx.team_with_ball_match_data,
		setter,
		ctx.team_with_ball.teamStrategy
	)
	ctx.set_options = _refine_set_options_for_pass(ctx.set_options)
	ctx.chosen_set_option = SetPlayAnalysisScript.choose_attacking_option(ctx.set_options, ctx.team_with_ball.teamStrategy, rng)
	ctx.defensive_positioning_plan = SetPlayAnalysisScript.build_defensive_positioning_plan(
		ctx.court_side_for(ctx.team_without_ball),
		ctx.team_without_ball_match_data,
		ctx.team_without_ball.teamStrategy if ctx.team_without_ball != null else null,
		ctx.set_options
	)
	ctx.chosen_blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)

	_emit_step(ctx, _set_assessment_summary(ctx))

func _set_assessment_summary(ctx: RallyState) -> String:
	if ctx.chosen_set_option.is_empty():
		return "[Rally %d] SET READ | no viable set options found after pass trajectory assessment" % ctx.rally_number

	return "[Rally %d] SET READ | > %s selected (difficulty=%.2f, time=%.2fs, lane=%s)" % [
		ctx.rally_number,
		str(ctx.chosen_set_option.get("attacker_name", "")),
		float(ctx.chosen_set_option.get("set_difficulty", 0.0)),
		float(ctx.chosen_set_option.get("set_time", 0.0)),
		str(ctx.chosen_set_option.get("attack_lane", ""))
	]

func _reset_sideout_assessment(ctx: RallyState) -> void:
	ctx.last_pass_target = Vector3.ZERO
	ctx.set_options.clear()
	ctx.chosen_set_option = {}
	ctx.defensive_positioning_plan = {}
	ctx.chosen_blocker = null
	ctx.available_blockers.clear()
	ctx.available_blocker_plans.clear()

func _refine_set_options_for_pass(options: Array[Dictionary]) -> Array[Dictionary]:
	if options.is_empty():
		return options

	var difficulty_limit: float = 1.0
	var back_row_penalty: float = 1.0


	var refined: Array[Dictionary] = []
	for option_variant in options:
		var option: Dictionary = option_variant.duplicate(true)
		var difficulty: float = float(option.get("set_difficulty", 1.0))
		var is_back_row: bool = str(option.get("court_bucket", "")) == "back"
		if difficulty > difficulty_limit and refined.size() >= 2:
			continue
		var availability: float = clamp(1.1 - difficulty, 0.12, 1.35)
		if is_back_row:
			availability *= back_row_penalty
		option["availability_weight"] = availability
		option["tendency_weight"] = max(float(option.get("tendency_weight", 1.0)) * availability, 0.01)
		refined.append(option)

	if refined.is_empty():
		var fallback: Array[Dictionary] = options.duplicate(true)
		fallback.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("set_difficulty", 1.0)) < float(b.get("set_difficulty", 1.0))
		)
		return fallback.slice(0, min(2, fallback.size()))

	return refined

func _vector3_from_metadata(serialised: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(serialised) != TYPE_DICTIONARY:
		return fallback
	return Vector3(
		float(serialised.get("x", fallback.x)),
		float(serialised.get("y", fallback.y)),
		float(serialised.get("z", fallback.z))
	)

func _serialise_ball_snapshot(snapshot: Dictionary) -> Dictionary:
	var position: Vector3 = snapshot["position"]
	var velocity: Vector3 = snapshot["velocity"]
	return {
		"touch_index": snapshot["touch_index"],
		"phase": snapshot["phase"],
		"actor_name": snapshot["actor_name"],
		"team_name": snapshot["team_name"],
		"position": {"x": position.x, "y": position.y, "z": position.z},
		"velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z},
		"topspin": snapshot["topspin"],
		#"timestamp": snapshot["timestamp"],
	}


func _choose_receiving_strategy(ctx: RallyState) -> void:
	if ctx.receiving_team == null or ctx.receiving_team.teamStrategy == null:
		return
	_emit_step(ctx, "To do: have the receiving team decide on a serve reception layout")

func _choose_serving_strategy(ctx: RallyState) -> void:
	if ctx.serving_team == null or ctx.serving_team.teamStrategy == null:
		return


	if ctx.server == null and ctx.serving_team_match_data != null:
		ctx.server = ctx.serving_team_match_data.get_server()
	if ctx.server == null:
		ctx.server = ctx.serving_team.get_server()
	if ctx.server == null:
		return

	var plan: Dictionary = ctx.serving_team.teamStrategy.choose_serve_plan(
		ctx.server,
		ctx.serving_team_match_data,
		ctx.receiving_team_match_data,
		rng
	)
	# The serve plan's target is relative to the receiving team's half.
	var planned_target: Vector3 = plan.get("target", Vector3.ZERO)
	ctx.serve_target = CourtGeometry.to_world(planned_target, ctx.court_side_for(ctx.receiving_team)) if planned_target != Vector3.ZERO else Vector3.ZERO
	ctx.serve_type = str(plan.get("serve_type", "float"))
	ctx.serve_aggression = str(plan.get("aggression", "moderate"))
	ctx.serve_target_strategy = str(plan.get("strategy", ""))
	ctx.serve_target_receiver_name = str(plan.get("target_player_name", ""))
	ctx.serve_target_reception = float(plan.get("target_player_reception", 0.0))

	var target_summary := "target=%s type=%s aggression=%s strategy=%s" % [
		str(ctx.serve_target),
		ctx.serve_type,
		ctx.serve_aggression,
		ctx.serve_target_strategy
	]
	if ctx.serve_target_receiver_name != "":
		target_summary += " receiver=%s" % ctx.serve_target_receiver_name
	_emit_step(ctx, "[Sim][serve] Serve plan locked in | %s" % target_summary)

func _log_phase(ctx: RallyState, phase: String, message: String, team: TeamData = null, athlete: AthleteStats = null) -> void:
	if ctx != null and workflow_log != null and workflow_log.verbosity >= SimulationEventLog.Verbosity.BASIC:
		var team_name := "N/A"
		var athlete_name := "N/A"
		if team != null:
			team_name = team.teamName
		if athlete != null:
			athlete_name = "%s %s" % [athlete.firstName, athlete.lastName]
		_emit_step(ctx, "[Sim][%s] %s | Team=%s | Player=%s" % [phase, message, team_name, athlete_name])

	if workflow_log == null:
		return
	workflow_log.log(phase, message, team, athlete)

func _emit_step(ctx: RallyState, message: String) -> void:
	if ctx != null:
		ctx.step_messages.append(message)
	if echo_to_console:
		print(message)
