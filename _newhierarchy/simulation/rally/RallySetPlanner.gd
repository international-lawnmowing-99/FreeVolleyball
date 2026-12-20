class_name RallySetPlanner
extends RefCounted

## The second ball, planned while the pass is in the air: who sets it, which hitters can be
## there in time, the set chosen, how the defence reads it, and whether the setter dumps it.

## The setter's dump (M3): only off a pass that arrives on the setter's side within
## DUMP_MAX_NET_DISTANCE of the net and at least DUMP_OVER_TAPE above it, where the
## setter plays it; DUMP_RATE is the chance at full value (a
## dump rating of 100, a pass on the net and a short zone at least DUMP_OPEN_SPACE from
## every defender). A first guess for M10b.
const DUMP_MAX_NET_DISTANCE: float = 1.5
const DUMP_RATE: float = 0.6
const DUMP_OPEN_SPACE: float = 3.0
const DUMP_SPOT_DEPTH: float = 1.5
const DUMP_OVER_TAPE: float = 0.05
const DUMP_LANE_EDGE: float = 1.5

## Whether the setter dumps the second ball over instead of setting (M3, decision 20): a
## decision, not the legacy 1-in-30 roll. Only a front-row setter whose role allows it
## (`can_dump`), never a libero, and only off a pass tight to the net. They weigh their
## `dump` rating against how open the short zone looks, from their noisy read of where the
## blockers and the back-court defence stand.
static func setter_dumps(engine: RallyEngine, ctx: RallyState, setter: AthleteData, origin: Vector3) -> bool:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	if setter == null or match_data == null or match_data.is_libero(setter):
		return _no_dump(ctx, setter, "a libero can't attack it")
	if not CourtCoordinateSystem.is_front_court(int(setter.rotation_position)):
		return _no_dump(ctx, setter, "in the back row")
	if not bool(RoleResolver.behaviours_for(match_data, setter).get("can_dump", false)):
		return _no_dump(ctx, setter, "their role doesn't dump")
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin_local: Vector3 = CourtGeometry.to_team_relative(origin, side)
	var tightness: float = clampf(1.0 - origin_local.x / DUMP_MAX_NET_DISTANCE, 0.0, 1.0)
	if tightness <= 0.0 or origin_local.x <= 0.0 or origin.y < ctx.rules.net_height + DUMP_OVER_TAPE:
		return _no_dump(ctx, setter, "the pass is %.2f m off the net at %.2f m" % [origin_local.x, origin.y])
	# M15: at the ball in time to get up over the tape for it, not stretching for it.
	if ctx.tracking_by_athlete.has(setter) and ctx.movement_time > 0.0:
		var meeting := PlayerMovementPlanner.meeting_for(ctx, setter, origin, ctx.movement_time, false, PlayerMovementPlanner.hitting_reach(setter))
		if meeting.gap > PlayerMovementPlanner.HITTING_ARM or meeting.low_by > 0.1:
			return _no_dump(ctx, setter, "they can't get up for it in time")
	# Where the dump would land, in the defenders' frame, and how open it looks.
	var defending_side: float = ctx.court_side_for(ctx.team_without_ball)
	var spot_local := Vector3(DUMP_SPOT_DEPTH, 0.0, -origin_local.z)
	var misread: float = ThreatModel.misread_for(float(setter.game_read)) * AttackAttempt.READ_ERROR_METRES
	var nearest: float = DUMP_OPEN_SPACE
	for plan_key in ["blockers", "backcourt"]:
		for plan in ctx.defensive_positioning_plan.get(plan_key, []):
			var at: Vector3 = plan.get("start_position", plan.get("base_position", Vector3.ZERO))
			var local: Vector3 = CourtGeometry.to_team_relative(at, defending_side)
			var seen := Vector2(local.x + engine.rng.randfn(0.0, misread), local.z + engine.rng.randfn(0.0, misread))
			nearest = minf(nearest, seen.distance_to(Vector2(spot_local.x, spot_local.z)))
	var value: float = clampf(float(setter.dump) / 100.0, 0.0, 1.2) * tightness * clampf(nearest / DUMP_OPEN_SPACE, 0.0, 1.0)
	var dump_roll: float = engine.rng.randf()
	var dumps: bool = dump_roll < DUMP_RATE * value
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "set", ctx.team_with_ball, setter, "dump it over" if dumps else "no dump: set it",
			[RallyTrace.against(dump_roll, DUMP_RATE * value),
			"dump rating %.1f, pass tightness %.2f, nearest defender seen %.2f m from the spot" % [float(setter.dump), tightness, nearest]])
	# M7b: the team's provider may call the dump (or call it off); the AI's roll comes first.
	var called: Variant = engine._decide(ctx, "dump", ctx.team_with_ball, [true, false], dumps, setter)
	return bool(called) if called is bool else dumps

## The match log's note that a dump was never on.
static func _no_dump(ctx: RallyState, setter: AthleteData, why: String) -> bool:
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.CHECK, "set", ctx.team_with_ball, setter, "no dump: %s" % why)
	return false

static func assess_set_phase(engine: RallyEngine, ctx: RallyState, provided_setter: AthleteData = null) -> void:
	if ctx == null or ctx.team_with_ball == null or ctx.team_with_ball_match_data == null:
		return

	var setter: AthleteData = provided_setter
	if setter == null:
		setter = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, engine.rng)
	if setter == null:
		return

	var side_with_ball := ctx.court_side_for(ctx.team_with_ball)
	var set_origin := ctx.last_pass_target
	if set_origin == Vector3.ZERO:
		set_origin = Vector3(side_with_ball * 1.0, max(float(setter.jump_set_height), 2.4), 0.0)

	ctx.set_options = SetPlayAnalysis.evaluate_attacking_options(
		set_origin,
		side_with_ball,
		ctx.team_with_ball_match_data,
		setter,
		ctx.strategy_for(ctx.team_with_ball)
	)
	ctx.set_options = _refine_set_options_for_pass(ctx.set_options)
	var rows: Variant = ctx.trace_rows()
	ctx.set_options = _hitters_in_time(ctx, ctx.set_options, rows)
	var blocking_side: float = ctx.court_side_for(ctx.team_without_ball)
	var blocking_strategy: TeamStrategy = ctx.strategy_for(ctx.team_without_ball)
	ctx.defensive_positioning_plan = SetPlayAnalysis.build_defensive_positioning_plan(
		blocking_side,
		ctx.team_without_ball_match_data,
		blocking_strategy,
		ctx.set_options
	)
	# M3b: the setter reads each option against the block it would meet; the blockers read
	# the threats and move to them.
	var lane_blockers: Dictionary = ThreatModel.blockers_by_lane(ctx.defensive_positioning_plan)
	ctx.set_options = ThreatModel.setter_view(ctx.set_options, setter, ctx.last_toucher, lane_blockers, engine.rng)
	ctx.set_options = SetPlayAnalysis.weigh_attacking_options(ctx.set_options, ctx.strategy_for(ctx.team_with_ball))
	ctx.chosen_set_option = SetPlayAnalysis.pick_weighted_option(ctx.set_options, engine.rng, rows)
	ctx.chosen_set_option = engine._decide_set_option(ctx, setter)
	if ctx.tracing:
		RallyTrace.set_choice(ctx, setter, rows)
	var option_threats: Array[float] = []
	if not ctx.defensive_positioning_plan.is_empty() and not ctx.set_options.is_empty():
		option_threats = ThreatModel.threats(
			ctx.set_options, lane_blockers, _blocking_read(ctx.defensive_positioning_plan),
			ctx.team_with_ball_match_data.set_lane_history, engine.rng)
		ThreatModel.apply_to_plan(ctx.defensive_positioning_plan, ctx.set_options, option_threats,
			blocking_strategy.block_commit_tendency if blocking_strategy != null else 1.0, blocking_side)
	ctx.chosen_blocker = SetPlayAnalysis.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	ctx.chosen_blocker = engine._decide_blocker(ctx)
	if ctx.tracing:
		RallyTrace.block_plan(ctx, option_threats, _blocking_read(ctx.defensive_positioning_plan))

	if engine.record_detail or engine.echo_to_console:
		RallyRecorder.emit_step(engine, ctx, RallyRecorder.set_assessment_summary(ctx))

## How well the blocking team reads the setter: its blockers' mean game_read.
static func _blocking_read(plan: Dictionary) -> float:
	var total: float = 0.0
	var count: int = 0
	for blocker_plan in plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete != null:
			total += float(athlete.game_read)
			count += 1
	return total / float(count) if count > 0 else 0.5

static func reset_sideout_assessment(ctx: RallyState) -> void:
	ctx.last_pass_target = Vector3.ZERO
	ctx.set_options.clear()
	ctx.chosen_set_option = {}
	ctx.defensive_positioning_plan = {}
	ctx.chosen_blocker = null
	ctx.available_blockers.clear()
	ctx.available_blocker_plans.clear()

## Decision 40 (a, b): who plays the second ball. The setter takes it if they can get there
## with no more of a lunge than the manager's `setter_chase`; otherwise the fallback chain
## in the manager's order (the libero, the nearest player who can set it on their feet,
## anyone who can play it), and whoever plays it from the end of a long lunge plays it over
## as a free ball. Reach is judged from where each player stood when the pass was played,
## over its flight (MovementModel). With nobody in reach it comes down ("out_of_reach").
## `rows` (RallyState.trace_rows) gets each player's reach as text.
static func choose_second_ball(engine: RallyEngine, ctx: RallyState, first_contact: AthleteData, rows: Variant = null) -> Dictionary:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	if match_data == null or strategy == null:
		return {}
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin: Vector3 = ctx.last_pass_target
	var time: float = ctx.time_to_set_contact
	var lunge_of := func(athlete: AthleteData) -> float:
		var position: Vector3 = PlayerMovementPlanner.standing_at(ctx, athlete, true) if ctx.tracking_by_athlete.has(athlete) \
			else match_data.get_phase_position_for_player(athlete, "receive", side)
		var distance := Vector2(position.x - origin.x, position.z - origin.z).length()
		var on_feet: float = MovementModel.distance_in(athlete, time - MovementModel.reaction_time(athlete))
		# M15: the planner's own sums, so a player in the air or running the other way counts
		# as further off.
		var meeting := PlayerMovementPlanner.meeting_for(ctx, athlete, origin, ctx.movement_time + time, true)
		if meeting != null:
			distance = on_feet + meeting.gap if meeting.gap > 0.01 else minf(distance, on_feet)
		if rows != null:
			rows.append(RallyTrace.player_row(ctx, ctx.team_with_ball, athlete, "%s: %.2f m away, covers %.2f m on their feet in %.2f s%s" % [
				RallyTrace.name_of(athlete), distance, on_feet, time,
				"" if distance <= on_feet else (", a lunge of %.2f" % ((distance - on_feet) / MovementModel.LUNGE_REACH))]))
		return (distance - on_feet) / MovementModel.LUNGE_REACH
	var setter: AthleteData = strategy.choose_setter(match_data, engine.rng, first_contact)
	if setter != null and setter != first_contact:
		var lunge: float = lunge_of.call(setter)
		if rows != null:
			rows.append("the setter chases up to a lunge of %.2f: %s" % [strategy.setter_chase, "they take it" if lunge <= strategy.setter_chase else "someone else does"])
		if lunge <= strategy.setter_chase:
			return {"player": setter, "lunge": clampf(lunge, 0.0, 1.0), "free_ball": false}
	var others: Array = []
	for athlete in match_data.court_players:
		if athlete != null and athlete != first_contact and athlete != setter:
			others.append([athlete, float(lunge_of.call(athlete))])
	others.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	for step in strategy.setter_fallback:
		for pair in others:
			var athlete: AthleteData = pair[0]
			var lunge: float = pair[1]
			var fits: bool
			match step:
				"libero":
					fits = match_data.is_libero(athlete) and lunge < 1.0
				"standing_setter":
					fits = not match_data.is_libero(athlete) and lunge <= 0.0
				_:
					fits = lunge < 1.0
			if fits:
				return {"player": athlete, "lunge": clampf(lunge, 0.0, 1.0), "free_ball": lunge > RallyRescues.FREE_BALL_LUNGE}
	if others.is_empty():
		return {}
	# M15: out of everyone's reach. The nearest goes for it, and it drops.
	return {"player": others[0][0], "lunge": 1.0, "free_ball": true, "out_of_reach": true}

## M12 change 2: only hitters who can get to their approach in time are set. From where
## they stand now, a hitter needs to get to the run-up start and run up in one move, then
## rise to the contact (MovementModel), before the pass and the set have flown. Their move
## is planned (their job in transition), so there is no ball to react to. A late option is
## dropped; if every option is late, the least late stays (the hitter scrambles, and
## adjusts to the set as best they can).
static func _hitters_in_time(ctx: RallyState, options: Array[Dictionary], rows: Variant = null) -> Array[Dictionary]:
	if options.is_empty() or ctx.team_with_ball_match_data == null:
		return options
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	var in_time: Array[Dictionary] = []
	var least_late: Dictionary = {}
	var least_lateness: float = INF
	for option in options:
		var attacker: AthleteData = option.get("attacker", null)
		var contact: Vector3 = option.get("contact_position", Vector3.ZERO)
		if attacker == null or contact == Vector3.ZERO or strategy == null:
			in_time.append(option)
			continue
		var position: Vector3 = PlayerMovementPlanner.standing_at(ctx, attacker, true) if ctx.tracking_by_athlete.has(attacker) \
			else match_data.get_phase_position_for_player(attacker, "receive", side)
		var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, side)
		var runup_start: Vector3 = strategy.attack_strategy.attack_runup_start_local(contact_local, attacker, match_data)
		var from_local: Vector3 = CourtGeometry.to_team_relative(position, side)
		var to_runup: float = Vector2(from_local.x, from_local.z).distance_to(Vector2(runup_start.x, runup_start.z))
		var runup: float = Vector2(runup_start.x, runup_start.z).distance_to(Vector2(contact_local.x, contact_local.z))
		var needed: float = MovementModel.cover_time(attacker, to_runup + runup) + SpikeJump.time_to_apex(float(attacker.vertical_jump))
		var available: float = ctx.time_to_set_contact + float(option.get("set_time", 0.0))
		var lateness: float = needed - available
		if rows != null:
			rows.append(RallyTrace.player_row(ctx, ctx.team_with_ball, attacker, "%s needs %.2f s to get up for it and has %.2f s: %s" % [
				RallyTrace.name_of(attacker), needed, available, "in time" if lateness <= 0.0 else "%.2f s late" % lateness]))
		if lateness <= 0.0:
			in_time.append(option)
		elif lateness < least_lateness:
			least_lateness = lateness
			least_late = option
	if in_time.is_empty() and not least_late.is_empty():
		in_time.append(least_late)
	return in_time

## P2: writes into the options rather than copies of them: they are the ones
## evaluate_attacking_options has just made for assess_set_phase, its only caller, and
## nothing else holds them.
static func _refine_set_options_for_pass(options: Array[Dictionary]) -> Array[Dictionary]:
	if options.is_empty():
		return options

	var difficulty_limit: float = 1.0
	var back_row_penalty: float = 1.0
	var refined: Array[Dictionary] = []
	for option_variant in options:
		var option: Dictionary = option_variant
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
