class_name RallyRescues
extends RefCounted

## Keeping a ball alive that went wrong: balls out of the net, balls chased outside the
## antennae, bad sets the hitter can't reach, and the free ball sent over when nothing better
## is left (M3, M6b).

## M6b (10.3): a ball in the net drops just on the team's own side, where it is played
## from about this height.
const NET_REBOUND_DEPTH: float = 0.4
const NET_SAVE_HEIGHT: float = 0.6
## A ball played back up (out of the net, back through the external space) goes to about
## here in the team's own court, rising this far above where it was played.
const PLAY_BACK_DEPTH: float = 3.5
const PLAY_BACK_HEIGHT: float = 1.2
const PLAY_BACK_RISE: float = 2.5
## 10.1.2: the chaser plays the ball at this height, after running round the post.
const EXTERNAL_PLAY_HEIGHT: float = 0.8
const POST_CLEARANCE: float = 1.0
## Decision 40(b): a fallback player who needs more of a lunge than this plays the second
## ball over as a free ball instead of setting; a free ball goes this far into the other
## court, this far over the tape.
const FREE_BALL_LUNGE: float = 0.75
const FREE_BALL_DEPTH: float = 6.0
const FREE_BALL_CLEARANCE: float = 1.5
## Decision 40(e): a hitter more than this late for the best point of a bad set can't make
## it up in the air (a jump drifts about half a metre), so someone else plays it.
const BAD_SET_LATE_TOLERANCE: float = 0.5
## Reaction and a small hop before a down ball or a free ball off a bad set.
const RESCUE_REACTION: float = 0.3
const RESCUE_HOP: float = 0.15
## A down ball is hit standing or with a small jump: no higher than the jump-set reach, and
## at least this far above the tape to be hit over.
const DOWN_BALL_CLEARANCE: float = 0.1
## How much of a player's spike a down ball off a bad set keeps.
const DOWN_BALL_SKILL: float = 0.7
## Lowest point anyone plays a bad set over from.
const RESCUE_FLOOR: float = 0.4

## M6b (rule 10.3): a ball driven into the net drops off it, and while the team still has a
## touch left a team-mate (not the player who drove it there) may play it out of the net.
## The rebound is damped: it falls almost straight down just on the team's own side. The
## save is played up if two touches are left (and a third player sends it over as a free
## ball), else straight over as a free ball. Returns true if the ball was saved.
static func ball_out_of_net(engine: RallyEngine, ctx: RallyState, attacker: AthleteData, outcome: AttemptOutcome) -> bool:
	if outcome.success or str(outcome.metadata.get("error_kind", "")) != "net" or ctx.team_touches >= RallyEngine.MAX_TEAM_TOUCHES:
		return false
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var at_net: Vector3 = VectorData.from_dict(outcome.metadata.get("projected_target_position", {}), ctx.ball_position)
	if at_net.y < NET_SAVE_HEIGHT or not BallFlight.inside_antennae(at_net, ctx.court()):
		return false
	var rebound: Vector3 = CourtGeometry.to_world(Vector3(NET_REBOUND_DEPTH, NET_SAVE_HEIGHT, CourtGeometry.to_team_relative(at_net, side).z), side)
	var drop: float = sqrt(2.0 * (at_net.y - NET_SAVE_HEIGHT) / BallFlight.GRAVITY)
	var available: float = float(outcome.metadata.get("projected_flight_time", 0.0)) + drop
	var saver: AthleteData = _first_to(ctx, rebound, available, [attacker])
	if ctx.tracing:
		RallyTrace.note_after(ctx, RallyTrace.INTENTION, "dig", ctx.team_with_ball, saver, "play the ball out of the net" if saver != null \
			else "nobody can get to the ball dropping off the net", ["it drops to %s, %.2f s after the hit" % [RallyTrace.at(rebound), available]])
	if saver == null:
		return false
	outcome.terminal = false
	outcome.point_winner = null
	outcome.metadata["result"] = AttemptResults.SPIKE_INTO_NET
	outcome.metadata["rule"] = "10.3"
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(engine, ctx, outcome, "attack", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(engine, ctx, "INTO THE NET", outcome, ctx.team_with_ball)
	ctx.ball_time += drop
	ctx.ball_position = rebound
	ctx.chosen_set_option = {}
	_play_back_up(engine, ctx, saver, rebound, "out_of_net")
	return true

## Plays a ball that can't be set normally back up into the team's own court (a dig out of
## the net, a ball chased back through the external space), then over as a free ball: by
## `player` straight away if it is the team's last touch, else by the nearest team-mate.
static func _play_back_up(engine: RallyEngine, ctx: RallyState, player: AthleteData, from: Vector3, kind: String) -> void:
	if ctx.team_touches + 1 >= RallyEngine.MAX_TEAM_TOUCHES:
		play_free_ball(engine, ctx, player, from, kind)
		return
	if RallyFaults.touch_fault(engine, ctx, player, "dig"):
		return
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var target: Vector3 = CourtGeometry.to_world(Vector3(PLAY_BACK_DEPTH, PLAY_BACK_HEIGHT, 0.0), side)
	var over := Vector3(lerpf(from.x, target.x, 0.5), maxf(from.y, PLAY_BACK_HEIGHT) + PLAY_BACK_RISE, lerpf(from.z, target.z, 0.5))
	var velocity: Vector3 = BallFlight.velocity_through(from, over, target, 1.0)
	var time: float = BallFlight.time_to_descend_to(from, velocity, PLAY_BACK_HEIGHT, 1.0)
	var lifted := AttemptOutcome.new()
	lifted.actor = player
	lifted.success = true
	lifted.terminal = false
	lifted.metadata["action"] = "dig"
	lifted.metadata["result"] = AttemptResults.PASS_PLAYABLE
	lifted.metadata[kind] = true
	lifted.metadata["flight_origin"] = VectorData.to_dict(from)
	lifted.metadata["gravity_scale"] = 1.0
	lifted.metadata["projected_topspin"] = 1.0
	lifted.metadata["projected_velocity"] = VectorData.to_dict(velocity)
	lifted.metadata["projected_target_position"] = VectorData.to_dict(target)
	lifted.metadata["projected_flight_time"] = time
	ctx.event_log.add(lifted)
	RallyRecorder.record_ball_touch(engine, ctx, lifted, "dig", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(engine, ctx, "PLAYED BACK UP", lifted, ctx.team_with_ball)
	var next: AthleteData = _first_to(ctx, target, time, [player])
	if next == null:
		next = _nearest_to(ctx, target, [player])
	play_free_ball(engine, ctx, next, target, kind)

## The team-mate (not in `excluding`) who can get to `point` soonest, if any can within
## `time` seconds (running after reacting, then a lunge).
static func _first_to(ctx: RallyState, point: Vector3, time: float, excluding: Array) -> AthleteData:
	var best: AthleteData = null
	var best_gap: float = 0.0
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or excluding.has(athlete):
			continue
		var from: Vector3 = _tracked_position(ctx, athlete)
		var distance := Vector2(point.x - from.x, point.z - from.z).length()
		var gap: float = distance - MovementModel.distance_in(athlete, time - MovementModel.reaction_time(athlete)) - MovementModel.LUNGE_REACH
		if gap <= 0.0 and (best == null or gap < best_gap):
			best = athlete
			best_gap = gap
	return best

static func _nearest_to(ctx: RallyState, point: Vector3, excluding: Array) -> AthleteData:
	var best: AthleteData = null
	var best_distance: float = INF
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or excluding.has(athlete):
			continue
		var from: Vector3 = _tracked_position(ctx, athlete)
		var distance := Vector2(point.x - from.x, point.z - from.z).length()
		if distance < best_distance:
			best = athlete
			best_distance = distance
	return best

## M6b (10.1.2): a first-hit ball gone over outside the antennae may be chased into the
## opponents' free zone, round the post, and played back through the external space on
## the same side; the team then plays it over properly. Returns true if someone got to it.
static func chase_through_external_space(engine: RallyEngine, ctx: RallyState, outcome: AttemptOutcome) -> bool:
	if ctx.team_touches >= RallyEngine.MAX_TEAM_TOUCHES:
		return false
	var flight: Dictionary = ctx.incoming_flight
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var played_at: float = BallFlight.time_to_descend_to(flight["origin"], flight["velocity"], EXTERNAL_PLAY_HEIGHT, float(flight["gravity_scale"]))
	if played_at <= 0.0:
		return false
	var point: Vector3 = BallFlight.position_at(flight["origin"], flight["velocity"], played_at, float(flight["gravity_scale"]))
	var point_local: Vector3 = CourtGeometry.to_team_relative(point, side)
	var post_local := Vector3(0.0, 0.0, signf(point_local.z) * (ctx.court().half_width + POST_CLEARANCE))
	var chaser: AthleteData = null
	var best_gap: float = INF
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or athlete == outcome.actor:
			continue
		var from_local: Vector3 = CourtGeometry.to_team_relative(_tracked_position(ctx, athlete), side)
		var path: float = Vector2(from_local.x, from_local.z).distance_to(Vector2(post_local.x, post_local.z)) \
			+ Vector2(post_local.x, post_local.z).distance_to(Vector2(point_local.x, point_local.z))
		var gap: float = path - MovementModel.distance_in(athlete, played_at - MovementModel.reaction_time(athlete)) - MovementModel.LUNGE_REACH
		if gap <= 0.0 and gap < best_gap:
			chaser = athlete
			best_gap = gap
	if ctx.tracing:
		RallyTrace.note_after(ctx, RallyTrace.INTENTION, "dig", ctx.team_with_ball, chaser, "chase it round the post (10.1.2)" if chaser != null \
			else "outside the antennae, and nobody can chase it down", ["it comes down at %s after %.2f s" % [RallyTrace.at(point), played_at]])
	if chaser == null:
		return false
	# The ball's record ends where the chaser plays it.
	outcome.metadata["projected_target_position"] = VectorData.to_dict(point)
	outcome.metadata["projected_flight_time"] = played_at
	var snapshot: Dictionary = outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = VectorData.to_dict(point)
	ctx.ball_position = point
	ctx.incoming_flight = {}
	ctx.chosen_set_option = {}
	_play_back_up(engine, ctx, chaser, point, "external_space")
	return true

## A second ball nobody can set (decision 40(b)): played high and soft into the middle of
## the other court, which plays it as a free ball.
## `from` is where it is played (default: where the pass went); `rescue` marks a free ball
## off a set the hitter couldn't reach ("free_ball", decision 40(e)), or one played out of
## the net or back through the external space ("out_of_net", "external_space", M6b).
static func play_free_ball(engine: RallyEngine, ctx: RallyState, player: AthleteData, from: Vector3 = Vector3.ZERO, rescue: String = "") -> RallyState:
	RallyRecorder.log_phase(engine, ctx, "set", "Free ball over.", ctx.team_with_ball, player)
	if RallyFaults.touch_fault(engine, ctx, player, "set"):
		return ctx
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "set", ctx.team_with_ball, player, "play a free ball high into the middle of the other court",
			[] if rescue.is_empty() else ["because: %s" % RallyTrace.plain(rescue)])
	var origin: Vector3 = from if from != Vector3.ZERO else (ctx.last_pass_target if ctx.last_pass_target != Vector3.ZERO else ctx.ball_position)
	var target: Vector3 = CourtGeometry.to_world(Vector3(FREE_BALL_DEPTH, 0.0, 0.0), ctx.court_side_for(ctx.team_without_ball))
	var over := Vector3(0.0, ctx.rules.net_height + FREE_BALL_CLEARANCE, lerpf(origin.z, target.z, 0.5))
	var velocity: Vector3 = BallFlight.velocity_through(origin, over, target, 1.0)
	var flight: Dictionary = BallFlight.judge(origin, velocity, 1.0, ctx.rules.net_height, AttackAttempt.DIG_CONTACT_HEIGHT, ctx.court())
	var outcome := AttemptOutcome.new()
	outcome.actor = player
	outcome.success = true
	outcome.terminal = false
	outcome.metadata["action"] = "set"
	outcome.metadata["result"] = AttemptResults.SET_FREE_BALL_OVER
	outcome.metadata["technique"] = "forearm"
	outcome.metadata["gravity_scale"] = 1.0
	outcome.metadata["projected_topspin"] = 1.0
	outcome.metadata["projected_velocity"] = VectorData.to_dict(velocity)
	outcome.metadata["projected_target_position"] = VectorData.to_dict(flight["end"])
	outcome.metadata["projected_flight_time"] = float(flight["end_time"])
	if rescue == "free_ball":
		outcome.metadata["bad_set_rescue"] = rescue
	elif rescue != "":
		# M6b: "out_of_net" or "external_space".
		outcome.metadata[rescue] = true
	ctx.event_log.add(outcome)
	ctx.second_ball = {}
	# It counts towards the rally's safety cap like an attack, so free balls back and forth
	# can't go on for ever.
	ctx.attack_count += 1
	RallyRecorder.record_ball_touch(engine, ctx, outcome, "set", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(engine, ctx, "FREE BALL", outcome, ctx.team_with_ball)
	ctx.incoming_flight = engine._flight_from_record(origin, outcome, ctx.team_with_ball)
	engine._send_over_as_free_ball(ctx)
	return ctx

## Whether the last set came out so badly that the planned hitter can't get to it.
static func hitter_misses_set(ctx: RallyState) -> bool:
	if ctx.event_log.events.is_empty() or bool(ctx.chosen_set_option.get("dump", false)):
		return false
	var set_outcome: AttemptOutcome = ctx.event_log.events.back()
	if str(set_outcome.metadata.get("action", "")) != "set" or str(set_outcome.metadata.get("set_quality", "")) != "imperfect":
		return false
	var adjustment := str(set_outcome.metadata.get("contact_adjustment", ""))
	return adjustment == "scramble" or (adjustment == "adjusted" and float(set_outcome.metadata.get("hitter_late_by", 0.0)) > BAD_SET_LATE_TOLERANCE)

## Decision 40(e): the planned hitter can't reach the bad set. Another hitter who can get to
## it in time attacks it; else whoever can get to it highest enough rolls or pushes it over
## (a down ball); else whoever can reach it plays a free ball over; else the nearest player
## does, at full stretch.
static func rescue_bad_set(engine: RallyEngine, ctx: RallyState, planned: AthleteData) -> RallyState:
	var set_outcome: AttemptOutcome = ctx.event_log.events.back()
	var flight := set_flight(set_outcome)
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var players: Array[AthleteData] = []
	for athlete in match_data.court_players:
		if athlete != null and athlete != ctx.last_toucher:
			players.append(athlete)
	var rows: Variant = ctx.trace_rows()
	# Another hitter.
	var best: Dictionary = {}
	for athlete in players:
		if athlete == planned or match_data.is_libero(athlete):
			continue
		var back_row := not CourtCoordinateSystem.is_front_court(athlete.rotation_position)
		var contact: Dictionary = SetAttempt.choose_contact(flight["origin"], flight["velocity"], athlete, side, back_row, _tracked_position(ctx, athlete))
		if rows != null:
			rows.append(RallyTrace.player_row(ctx, ctx.team_with_ball, athlete, "%s as another hitter: %s, %.2f m late" % [
				RallyTrace.name_of(athlete), str(contact["adjustment"]).replace("_", " "), float(contact.get("late_by", 0.0))]))
		if str(contact["adjustment"]) != "adjusted" or float(contact.get("late_by", 0.0)) > BAD_SET_LATE_TOLERANCE:
			continue
		if best.is_empty() or float(contact["late_by"]) < float(best["contact"]["late_by"]):
			best = {"athlete": athlete, "contact": contact, "back_row": back_row}
	if not best.is_empty():
		var contact: Dictionary = best["contact"]
		_move_set_end(ctx, set_outcome, flight, contact["position"])
		ctx.chosen_set_option["attacker"] = best["athlete"]
		ctx.chosen_set_option["attacker_name"] = RallyRecorder.athlete_name(best["athlete"])
		ctx.chosen_set_option["contact_position"] = contact["position"]
		ctx.chosen_set_option["horizontal_share"] = float(contact["share"])
		ctx.chosen_set_option["court_bucket"] = "back" if bool(best["back_row"]) else "front"
		ctx.chosen_set_option["bad_set_rescue"] = "other_hitter"
		if ctx.tracing:
			RallyTrace.note(ctx, RallyTrace.INTENTION, "attack", ctx.team_with_ball, best["athlete"], "take the bad set that %s can't reach" % RallyTrace.name_of(planned), rows)
		RallyRecorder.log_phase(engine, ctx, "attack", "Another hitter takes the bad set.", ctx.team_with_ball, best["athlete"])
		return engine._play_attack(ctx, best["athlete"])
	# A down ball: rolled or pushed over from as high as they can get to it.
	var down: Dictionary = {}
	for athlete in players:
		if match_data.is_libero(athlete):
			continue
		var back_row := not CourtCoordinateSystem.is_front_court(athlete.rotation_position)
		var point: Dictionary = _rescue_point(ctx, flight, athlete, side, ctx.rules.net_height + DOWN_BALL_CLEARANCE,
			maxf(float(athlete.jump_set_height), ctx.rules.net_height + DOWN_BALL_CLEARANCE), CourtGeometry.ATTACK_LINE if back_row else 0.0, true)
		if not point.is_empty() and (down.is_empty() or float(point["position"].y) > float(down["point"]["position"].y)):
			down = {"athlete": athlete, "point": point}
	if not down.is_empty():
		var position: Vector3 = down["point"]["position"]
		_move_set_end(ctx, set_outcome, flight, position)
		ctx.chosen_set_option["attacker"] = down["athlete"]
		ctx.chosen_set_option["attacker_name"] = RallyRecorder.athlete_name(down["athlete"])
		ctx.chosen_set_option["contact_position"] = position
		ctx.chosen_set_option["horizontal_share"] = 0.0
		ctx.chosen_set_option["bad_set_rescue"] = "down_ball"
		if ctx.tracing:
			RallyTrace.note(ctx, RallyTrace.INTENTION, "attack", ctx.team_with_ball, down["athlete"], "roll the bad set over from %.2f m: %s can't reach it" % [position.y, RallyTrace.name_of(planned)], rows)
		RallyRecorder.log_phase(engine, ctx, "attack", "Down ball off a bad set.", ctx.team_with_ball, down["athlete"])
		return engine._play_attack(ctx, down["athlete"], AttackAttempt.TYPE_CONTROLLED, DOWN_BALL_SKILL * float(down["athlete"].spike))
	# A free ball: whoever gets to it, at any playable height; the nearest at full stretch.
	var free: Dictionary = {}
	for athlete in players:
		var point: Dictionary = _rescue_point(ctx, flight, athlete, side, RESCUE_FLOOR, maxf(float(athlete.standing_set_height), 2.0), 0.0, true)
		if not point.is_empty() and (free.is_empty() or float(point["position"].y) > float(free["point"]["position"].y)):
			free = {"athlete": athlete, "point": point}
	if free.is_empty():
		for athlete in players:
			var point: Dictionary = _rescue_point(ctx, flight, athlete, side, RESCUE_FLOOR, 2.5, 0.0, false)
			if not point.is_empty() and (free.is_empty() or float(point["gap"]) < float(free["point"]["gap"])):
				free = {"athlete": athlete, "point": point}
	if free.is_empty():
		return engine._play_attack(ctx, planned)
	var from: Vector3 = free["point"]["position"]
	_move_set_end(ctx, set_outcome, flight, from)
	ctx.chosen_set_option = {}
	return play_free_ball(engine, ctx, free["athlete"], from, "free_ball")

## The best point on the set's path (on our side, `min_depth` or more off the net, between
## `low` and `high`) that `athlete` gets to from where they are: the highest one in time, or
## with `in_time` false the one they are nearest to. {} if there is none.
## Returns {"position", "gap"} (gap: metres short of getting there, 0 when in time).
static func _rescue_point(ctx: RallyState, flight: Dictionary, athlete: AthleteData, side: float, low: float, high: float,
		min_depth: float, in_time: bool) -> Dictionary:
	var origin: Vector3 = flight["origin"]
	var velocity: Vector3 = flight["velocity"]
	var from: Vector3 = _tracked_position(ctx, athlete)
	var end_time: float = BallFlight.time_to_descend_to(origin, velocity, low, 1.0)
	var best: Dictionary = {}
	var t: float = 0.1
	while t <= end_time:
		var point: Vector3 = BallFlight.position_at(origin, velocity, t, 1.0)
		var local: Vector3 = CourtGeometry.to_team_relative(point, side)
		if point.y <= high and point.y >= low and local.x >= min_depth and absf(local.z) <= ctx.court().half_width + 1.0:
			var distance := Vector2(point.x - from.x, point.z - from.z).length()
			var gap: float = maxf(distance - MovementModel.distance_in(athlete, t - RESCUE_REACTION - RESCUE_HOP) - MovementModel.LUNGE_REACH, 0.0)
			if in_time and gap <= 0.0 and (best.is_empty() or point.y > float(best["position"].y)):
				best = {"position": point, "gap": 0.0}
			elif not in_time and (best.is_empty() or gap < float(best["gap"])):
				best = {"position": point, "gap": gap}
		t += SetAttempt.CONTACT_SAMPLE_STEP
	return best

## The set's flight from its record: where it left the setter and its velocity.
static func set_flight(set_outcome: AttemptOutcome) -> Dictionary:
	var velocity: Vector3 = VectorData.from_dict(set_outcome.metadata.get("projected_velocity", {}), Vector3.ZERO)
	var duration: float = float(set_outcome.metadata.get("projected_flight_time", 0.0))
	var arrival: Vector3 = VectorData.from_dict(set_outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
	var origin: Vector3 = arrival - velocity * duration - Vector3(0.0, -0.5 * BallFlight.GRAVITY * duration * duration, 0.0)
	return {"origin": origin, "velocity": velocity, "duration": duration}

## Ends the set's record where the ball is now played, and moves the rally clock with it.
static func _move_set_end(ctx: RallyState, set_outcome: AttemptOutcome, flight: Dictionary, point: Vector3) -> void:
	var velocity: Vector3 = flight["velocity"]
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var travelled := Vector2(point.x - flight["origin"].x, point.z - flight["origin"].z).length()
	var time: float = travelled / horizontal if horizontal > 0.01 else float(flight["duration"])
	set_outcome.metadata["projected_target_position"] = VectorData.to_dict(point)
	set_outcome.metadata["projected_flight_time"] = time
	var snapshot: Dictionary = set_outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = VectorData.to_dict(point)
	ctx.ball_time += time - float(flight["duration"])
	ctx.ball_position = point

## Where a player of the team with the ball is now (tracked), else their receive spot.
static func _tracked_position(ctx: RallyState, athlete: AthleteData) -> Vector3:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var key: String = "%s::%s" % [match_data.team.team_name, match_data.player_key_for_athlete(athlete)]
	if ctx.player_tracking_states.has(key):
		return (ctx.player_tracking_states[key] as PlayerTrack).position
	return match_data.get_phase_position_for_player(athlete, "receive", ctx.court_side_for(ctx.team_with_ball))
