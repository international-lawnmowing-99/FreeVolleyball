class_name RallyFaults
extends RefCounted

## The faults players commit in a rally, checked as RallyEngine plays it: touches, positions,
## screening, back-row attacks and blocks, the net and reaching beyond it, and the crossing
## space. Each check that finds one records it and ends the rally. Rolls use the engine's rng.

## A back-row take-off this far onto the attack line still counts as behind it (the line
## belongs to the front zone, but the sim's point feet are approximate).
const BACK_ROW_TAKEOFF_TOLERANCE: float = 0.02
## A blocker can reach over for a ball at least this far above the tape (14.6.1).
const REACH_OVER_MIN_HEIGHT: float = 0.2

## Counts a team contact and checks the touch rules. On a fault (a fourth contact, or the
## same player twice in a row) the rally ends with the point to the other team, the fault
## is recorded as its own event, and this returns true. Ball-handling errors from the
## contact itself are M2b's.
static func touch_fault(engine: RallyEngine, ctx: RallyState, actor: AthleteData, phase: String) -> bool:
	var fault: String = touch_fault_for(ctx, actor)
	ctx.team_touches += 1
	ctx.last_toucher = actor
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.CHECK, phase, ctx.team_with_ball, actor, "contact %d of %d: %s" % [ctx.team_touches,
			RallyEngine.MAX_TEAM_TOUCHES, "legal" if fault.is_empty() else RallyTrace.plain(fault)])
	if fault.is_empty():
		return false
	var outcome := AttemptOutcome.new()
	outcome.actor = actor
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = ctx.team_without_ball
	outcome.metadata["action"] = "fault"
	outcome.metadata["fault"] = fault
	outcome.metadata["attempted_phase"] = phase
	outcome.metadata["result"] = fault
	outcome.metadata["team_touches"] = ctx.team_touches
	engine._apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(engine, ctx, outcome, "fault", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(engine, ctx, "FAULT", outcome, ctx.team_with_ball)
	return true

## Screening (rule 12.5, M6c): a serve in play that the serving team hid from a
## receiver behind a group of players, and that passes over them, becomes a serve fault
## (12.6.2.3): point and service to the receivers.
static func check_screening(ctx: RallyState, outcome: AttemptOutcome) -> void:
	if str(outcome.metadata.get("result", "")) != AttemptResults.SERVE_IN_PLAY:
		return
	if ctx.serving_team_match_data == null or ctx.receiving_team_match_data == null:
		return
	var players := Screening.line_up(ctx.serving_team_match_data, ctx.court_side_for(ctx.serving_team),
		ctx.receiving_team_match_data, ctx.court_side_for(ctx.receiving_team))
	var velocity: Vector3 = VectorData.from_variant(outcome.metadata.get("projected_velocity", {}))
	var screen := Screening.check(ctx.ball_position, velocity, float(outcome.metadata.get("gravity_scale", 1.0)),
		players["screeners"], players["receivers"])
	if ctx.tracing:
		RallyTrace.note_after(ctx, RallyTrace.CHECK, "serve", ctx.serving_team, ctx.server, "screening (12.5): %s" % [
			"the receivers couldn't see the serve" if bool(screen["screened"]) else "none"])
	if not bool(screen["screened"]):
		return
	outcome.success = false
	outcome.service_error = true
	outcome.terminal = true
	outcome.point_winner = ctx.team_with_ball
	outcome.metadata["result"] = AttemptResults.SERVE_FAULT
	outcome.metadata["fault_kind"] = "screening"
	outcome.metadata["rule"] = "12.6.2.3"
	outcome.metadata["screened_receivers"] = screen["receivers"]
	outcome.metadata["screeners"] = screen["screeners"]
	outcome.metadata.erase("net_cord")
	ctx.incoming_flight = {}

## Positional faults as the server hits (rule 7.5, M6): the serving team is judged
## first (12.7.1), then the receivers. A fault ends the rally before the serve, with the
## point to the other team; the player out of position is the fault's actor.
static func positional_fault(engine: RallyEngine, ctx: RallyState) -> bool:
	for serving in [true, false]:
		var team: TeamData = ctx.serving_team if serving else ctx.receiving_team
		var match_data: TeamMatchData = ctx.serving_team_match_data if serving else ctx.receiving_team_match_data
		if match_data == null:
			continue
		var faults := RotationOverlap.team_faults(match_data, ctx.court_side_for(team), serving)
		if ctx.tracing:
			RallyTrace.note(ctx, RallyTrace.CHECK, "serve", team, null, "rotation order at the serve (7.5): %s" % [
				"legal" if faults.is_empty() else "out of position"])
		if faults.is_empty():
			continue
		var fault: Dictionary = faults[0]
		var offender: AthleteData = match_data.court_players[int(fault["positions"][1]) - 1]
		var other: TeamData = ctx.receiving_team if serving else ctx.serving_team
		RallyRecorder.record_rule_fault(engine, ctx, offender, AttemptResults.FAULT_POSITIONAL, str(fault["rule"]), team, other, "serve",
			{"positions": fault["positions"], "overlap": fault["kind"]})
		return true
	return false

## Attack-hit faults (M6): a back-row player whose take-off is in front of the attack
## line and who hits the ball above the net (13.3.3), and any attack above the net off a
## libero's overhand finger set from the front zone (19.3.1.4, 13.3.6). Contact is always above the
## net for a spike, so the height test only matters once M3 adds attacks below it.
static func attack_rule_fault(engine: RallyEngine, ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null:
		return false
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	if bool(ctx.chosen_set_option.get("libero_front_zone_overhand_set", false)):
		RallyRecorder.record_rule_fault(engine, ctx, attacker, AttemptResults.FAULT_LIBERO_SET_ATTACK, "19.3.1.4",
			ctx.team_with_ball, ctx.team_without_ball, "attack", {"also_rule": "13.3.6"})
		return true
	if CourtCoordinateSystem.is_front_court(int(attacker.rotation_position)):
		return false
	var contact_distance: float = CourtGeometry.to_team_relative(contact, side).x
	var share: float = float(ctx.chosen_set_option.get("horizontal_share", SpikeJump.BACK_HORIZONTAL_SHARE))
	var takeoff: float = SpikeJump.takeoff_distance(attacker, contact_distance, share)
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.CHECK, "attack", ctx.team_with_ball, attacker, "back-row take-off (13.3.3): %.2f m from the net, %s" % [
			takeoff, "legal" if takeoff >= ctx.court().attack_line - BACK_ROW_TAKEOFF_TOLERANCE else "in front of the attack line"])
	if takeoff >= ctx.court().attack_line - BACK_ROW_TAKEOFF_TOLERANCE:
		return false
	RallyRecorder.record_rule_fault(engine, ctx, attacker, AttemptResults.FAULT_BACK_ROW_ATTACK, "13.3.3",
		ctx.team_with_ball, ctx.team_without_ball, "attack", {"takeoff_distance": takeoff})
	return true

## A hitter touching the net or crossing the centre line (M6b), from how tight the set
## was: the blocking team wins the point.
static func hitter_net_fault(engine: RallyEngine, ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null:
		return false
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO:
		return false
	var distance := absf(CourtGeometry.to_team_relative(contact, ctx.court_side_for(ctx.team_with_ball)).x)
	var chances := NetFaults.hitter_chances(attacker, distance, str(ctx.chosen_set_option.get("set_quality", "")) == "imperfect" \
		or float(ctx.chosen_set_option.get("set_difficulty", 0.0)) > 0.6)
	var fault := _net_fault_roll(engine, ctx, chances, "attack", ctx.team_with_ball, attacker)
	if fault.is_empty():
		return false
	RallyRecorder.record_rule_fault(engine, ctx, attacker, fault, _net_rule(fault), ctx.team_with_ball, ctx.team_without_ball, "attack",
		{"tightness": chances["tightness"]})
	return true

## A block's faults (M6b): a back-row player or a libero who completes a block (14.6.2,
## 14.6.3), then the blocker touching the net or crossing the centre line, more likely
## after a long move along the net. The attacking team wins the point.
static func block_rule_fault(engine: RallyEngine, ctx: RallyState, blocker: AthleteData, outcome: AttemptOutcome) -> bool:
	if blocker == null:
		return false
	var touched := str(outcome.metadata.get("result", "")) != AttemptResults.BLOCK_NO_TOUCH
	var blocking_data := ctx.team_without_ball_match_data
	if touched and blocking_data != null and (blocking_data.is_libero(blocker) \
			or not CourtCoordinateSystem.is_front_court(int(blocker.rotation_position))):
		RallyRecorder.record_rule_fault(engine, ctx, blocker, AttemptResults.FAULT_ILLEGAL_BLOCK,
			"14.6.3" if blocking_data.is_libero(blocker) else "14.6.2", ctx.team_without_ball, ctx.team_with_ball, "block", {})
		return true
	if str(outcome.metadata.get("reason", "")) == "no_reachable_blocker":
		return false  # nobody jumped
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var moved := 0.0
	for blocker_plan in ctx.defensive_positioning_plan.get("blockers", []):
		if blocker_plan.get("athlete") == blocker:
			var start: Vector3 = blocker_plan.get("start_position", contact)
			moved = absf(start.z - contact.z)
	var chances := NetFaults.blocker_chances(moved)
	var fault := _net_fault_roll(engine, ctx, chances, "block", ctx.team_without_ball, blocker)
	if fault.is_empty():
		return false
	RallyRecorder.record_rule_fault(engine, ctx, blocker, fault, _net_rule(fault), ctx.team_without_ball, ctx.team_with_ball, "block",
		{"moved_along_net": moved})
	return true

## M6b, reaching beyond the net: an overpass attacked before it has crossed (13.3.1, the
## attackers' fault), or a set so tight that the blocker plays it in the hitters' space
## before the attack hit (14.6.1, the blockers' fault). Returns true if the rally ended.
static func reaches_beyond_net(engine: RallyEngine, ctx: RallyState, attacker: AthleteData) -> bool:
	if bool(ctx.chosen_set_option.get("reached_over", false)):
		RallyRecorder.record_rule_fault(engine, ctx, attacker, AttemptResults.FAULT_ATTACK_BEYOND_NET, "13.3.1", ctx.team_with_ball, ctx.team_without_ball,
			"attack", {"also_rule": "11.4.1"})
		return true
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	var distance: float = _closest_set_approach(ctx, contact)
	var blocking: TeamStrategy = ctx.strategy_for(ctx.team_without_ball)
	var chance: float = NetFaults.early_block_chance(distance, blocking.block_commit_tendency if blocking != null else 1.0) * engine.net_fault_scale
	if chance <= 0.0:
		return false
	var early_roll: float = engine.rng.randf()
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.CHECK, "block", ctx.team_without_ball, ctx.chosen_blocker, "reaches over the net too early (14.6.1)? %s" % [
			"yes" if early_roll < chance else "no"], [RallyTrace.against(early_roll, chance), "the set came within %.2f m of the net" % distance])
	if early_roll >= chance:
		return false
	var blocker: AthleteData = ctx.chosen_blocker
	if blocker == null:
		blocker = SetPlayAnalysis.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	if blocker == null or not CourtCoordinateSystem.is_front_court(int(blocker.rotation_position)):
		return false
	RallyRecorder.record_rule_fault(engine, ctx, blocker, AttemptResults.FAULT_BLOCK_BEYOND_NET, "14.6.1", ctx.team_without_ball, ctx.team_with_ball,
		"block", {"also_rule": "14.3", "contact_distance": distance})
	return true

## How close to the net (metres, on the attackers' side) the ball came between the set and
## the hitter's contact while high enough over the tape for a blocker to reach over for it:
## the set's path for a set, else the contact itself.
static func _closest_set_approach(ctx: RallyState, contact: Vector3) -> float:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var closest: float = CourtGeometry.to_team_relative(contact, side).x
	var set_outcome: AttemptOutcome = null if ctx.event_log.events.is_empty() else ctx.event_log.events.back()
	if set_outcome == null or str(set_outcome.metadata.get("action", "")) != "set" or not set_outcome.metadata.has("projected_velocity"):
		return closest
	var flight := RallyRescues.set_flight(set_outcome)
	var t: float = 0.0
	while t <= float(flight["duration"]):
		var point: Vector3 = BallFlight.position_at(flight["origin"], flight["velocity"], t, 1.0)
		if point.y >= ctx.rules.net_height + REACH_OVER_MIN_HEIGHT:
			closest = minf(closest, CourtGeometry.to_team_relative(point, side).x)
		t += SetAttempt.CONTACT_SAMPLE_STEP
	return closest

## Whether a ball sent over crosses the net's plane outside the antennae (8.4.3).
static func crossed_outside_antennae(ctx: RallyState, flight: Dictionary) -> bool:
	if flight.is_empty():
		return false
	var crossing: Dictionary = BallFlight.net_crossing(flight["origin"], flight["velocity"], ctx.rules.net_height, float(flight["gravity_scale"]))
	return not crossing.is_empty() and not BallFlight.inside_antennae(crossing["position"], ctx.court())

## One roll for both net faults: "" for none.
static func _net_fault_roll(engine: RallyEngine, ctx: RallyState, chances: Dictionary, phase: String, team: TeamData, athlete: AthleteData) -> String:
	var roll := engine.rng.randf()
	var net := float(chances["net"]) * engine.net_fault_scale
	if ctx.tracing:
		var centre := float(chances["centre_line"]) * engine.net_fault_scale
		RallyTrace.note(ctx, RallyTrace.CHECK, phase, team, athlete, "net and centre line (11.4): %s" % [
			"touches the net" if roll < net else ("crosses the centre line" if roll < net + centre else "clear")],
			["rolled %.4f: under %.4f touches the net, under %.4f crosses the line" % [roll, net, net + centre]])
	if roll < net:
		return AttemptResults.FAULT_NET_TOUCH
	if roll < net + float(chances["centre_line"]) * engine.net_fault_scale:
		return AttemptResults.FAULT_CENTRE_LINE
	return ""

static func _net_rule(fault: String) -> String:
	return "11.4.4" if fault == AttemptResults.FAULT_NET_TOUCH else "11.4.3"

## The touch-rule fault the next contact by `actor` would commit, or "" if it is legal.
static func touch_fault_for(ctx: RallyState, actor: AthleteData) -> String:
	if ctx.team_touches >= RallyEngine.MAX_TEAM_TOUCHES:
		return "four_touches"
	if actor != null and actor == ctx.last_toucher:
		return "double_contact"
	return ""
