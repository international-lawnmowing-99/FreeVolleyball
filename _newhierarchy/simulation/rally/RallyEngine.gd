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
	ctx.ball_time += _ball_flight_time(ctx, outcome, phase)
	var snapshot := _build_ball_snapshot(ctx, outcome, phase, source_team, target_team)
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

func _ball_flight_time(_ctx: RallyState, outcome: AttemptOutcome, phase: String) -> float:
	if outcome.metadata.has("projected_flight_time"):
		return maxf(float(outcome.metadata.get("projected_flight_time", 0.0)), 0.0)
	return float(_phase_trajectory(phase).get("travel_time", 0.0))

func _build_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, target_team: TeamData) -> Dictionary:
	if outcome.metadata.has("projected_velocity"):
		return _projected_ball_snapshot(ctx, outcome, phase, source_team)

	var source_side: float = ctx.court_side_for(source_team)
	var target_side: float = ctx.court_side_for(target_team)
	var trajectory: Dictionary = _phase_trajectory(phase)
	var position: Vector3 = CourtGeometry.to_world(Vector3(
		float(trajectory["source_x"]),
		float(trajectory["height"]),
		float(trajectory["z"])
	), source_side)
	var target_position: Vector3 = CourtGeometry.to_world(Vector3(
		float(trajectory["target_x"]),
		float(trajectory["target_height"]),
		float(trajectory["target_z"])
	), target_side)
	var travel_time: float = float(trajectory["travel_time"])
	var velocity: Vector3 = (target_position - position) / max(travel_time, 0.01)
	var topspin: float = 1

	if phase == "block" and str(outcome.metadata.get("result", "")) == "stuff_block":
		velocity = Vector3(-velocity.x * 0.55, max(velocity.y * 0.2, -2.0), velocity.z * 0.25)

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"team_name": source_team.teamName if source_team != null else "",
		"position": position,
		"velocity": velocity,
		"topspin": topspin,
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

func _phase_trajectory(phase: String) -> Dictionary:
	match phase:
		"serve":
			return {
				"source_x": CourtGeometry.HALF_LENGTH - 0.4,
				"height": 2.7,
				"z": rng.randf_range(-3.5, 3.5),
				"target_x": CourtGeometry.HALF_LENGTH - 3.2,
				"target_height": 1.05,
				"target_z": rng.randf_range(-3.2, 3.2),
				"travel_time": 0.78
			}
		"receive":
			return {
				"source_x": CourtGeometry.HALF_LENGTH - 3.6,
				"height": 0.95,
				"z": rng.randf_range(-3.0, 3.0),
				"target_x": 2.8,
				"target_height": 2.3,
				"target_z": rng.randf_range(-1.0, 1.0),
				"travel_time": 0.62
			}
		"set":
			return {
				"source_x": 2.2,
				"height": 2.35,
				"z": rng.randf_range(-1.0, 1.0),
				"target_x": 1.2,
				"target_height": 3.05,
				"target_z": rng.randf_range(-4.0, 4.0),
				"travel_time": 0.54
			}
		"attack":
			return {
				"source_x": 1.6,
				"height": 3.15,
				"z": rng.randf_range(-4.2, 4.2),
				"target_x": CourtGeometry.HALF_LENGTH - 2.2,
				"target_height": 0.9,
				"target_z": rng.randf_range(-3.8, 3.8),
				"travel_time": 0.38
			}
		"block":
			return {
				"source_x": 0.3,
				"height": NET_HEIGHT + CONTACT_HEIGHT_MARGIN,
				"z": rng.randf_range(-2.7, 2.7),
				"target_x": 2.8,
				"target_height": 1.4,
				"target_z": rng.randf_range(-2.5, 2.5),
				"travel_time": 0.24
			}
		_:
			return {
				"source_x": 0.0,
				"height": 0.0,
				"z": 0.0,
				"target_x": 0.0,
				"target_height": 0.0,
				"target_z": 0.0,
				"travel_time": 0.5
			}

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
