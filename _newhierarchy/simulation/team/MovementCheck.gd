class_name MovementCheck
extends RefCounted

## The movement system's failure conditions (M15). A player's plan says where they will be at
## the end of each phase of the rally, from their speed and vertical jump; this checks that
## they are, independently of the planner's own sums, and reports an error when they aren't.
## A fault here is a bug in the planner or the engine, never bad luck in the rally: push_error
## makes the tests fail, and `RallyState.movement_faults` keeps the facts. It changes nothing.
##
## - missed_position: not where the last plan said at the moment it ends;
## - jumped_place: a new plan begins somewhere else than the player is;
## - too_fast: more ground than their top speed covers in the window;
## - too_high: a jump above their vertical jump;
## - no_landing: off the ground again before they could have balanced;
## - missed_ball: playing a ball further from the body than they can stretch;
## - too_low: hitting or blocking a ball above their hands.

const TOLERANCE: float = 0.02
## Room over the top speed for sampling at the ends of a window (metres).
const GROUND_ROOM: float = 0.05
const HAND_ROOM: float = 0.12

## At a window's start: the player is where their last plan put them by now.
static func arrived(ctx: RallyState, athlete: AthleteData, state: PlayerTrack, time: float) -> void:
	var off: float = PlayerMovementPlanner.motion_of(state).at(time).distance_to(state.position)
	if off > TOLERANCE:
		_fault(ctx, "missed_position", athlete, "%.2f m from where they planned to be at %.2f s (%s)" % [off, time, state.movement_state])

## Once the window is planned: the plan starts where the player was, and asks nothing of them
## that they can't do.
static func window(ctx: RallyState, athlete: AthleteData, state: PlayerTrack) -> void:
	var start: float = ctx.window_start
	var begins: Vector3 = state.motion.at(start)
	var was: Vector3 = state.window_motion.at(start)
	if begins.distance_to(was) > TOLERANCE:
		_fault(ctx, "jumped_place", athlete, "the plan \"%s\" starts %.2f m from where they are" % [state.movement_state, begins.distance_to(was)])
	var time: float = maxf(ctx.movement_time - start, 0.0)
	var ends: Vector3 = state.position
	var covered: float = Vector2(ends.x - begins.x, ends.z - begins.z).length()
	if covered > MovementModel.top_speed(athlete) * time + GROUND_ROOM:
		_fault(ctx, "too_fast", athlete, "%.2f m in %.2f s (%s)" % [covered, time, state.movement_state])
	var landed: float = -INF
	for piece in state.motion.pieces:
		if piece.kind != PlayerMotion.Kind.JUMP:
			continue
		if piece.height > float(athlete.vertical_jump) + TOLERANCE:
			_fault(ctx, "too_high", athlete, "jumps %.2f m; their vertical jump is %.2f m" % [piece.height, float(athlete.vertical_jump)])
		if piece.start < landed + MovementModel.LANDING_RECOVERY - 0.001:
			_fault(ctx, "no_landing", athlete, "off the ground %.2f s after landing" % (piece.start - landed))
		landed = piece.end

## At a touch: the body is close enough to the ball, and a hitter's hand is up to it.
static func contact(ctx: RallyState, athlete: AthleteData, ball: Vector3, kind: String) -> void:
	var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if state == null:
		return
	var body: Vector3 = PlayerMovementPlanner.motion_of(state).at(ctx.movement_time)
	var gap: float = Vector2(body.x - ball.x, body.z - ball.z).length()
	var stretch: float = MovementModel.LUNGE_REACH
	var hands: float = INF
	if kind == "attack":
		hands = PlayerMovementPlanner.hitting_reach(athlete) + body.y
		if body.y > 0.0:
			stretch = PlayerMovementPlanner.HITTING_ARM
	elif kind == "block":
		hands = PlayerMovementPlanner.blocking_reach(athlete) + body.y + BallFlight.BALL_RADIUS
		gap = absf(body.z - ball.z)
		stretch = PlayerMovementPlanner.BLOCK_SPAN
	if gap > stretch + TOLERANCE:
		_fault(ctx, "missed_ball", athlete, "plays (%s) a ball %.2f m away; they stretch %.2f m" % [kind, gap, stretch])
	if ball.y > hands + HAND_ROOM:
		_fault(ctx, "too_low", athlete, "plays (%s) a ball at %.2f m with their hands at %.2f m" % [kind, ball.y, hands])

static func _fault(ctx: RallyState, rule: String, athlete: AthleteData, text: String) -> void:
	var who := RallyRecorder.athlete_name(athlete)
	ctx.movement_faults.append({"rule": rule, "athlete": MatchStatsRecorder.athlete_key(athlete), "time": ctx.movement_time,
		"window_start": ctx.window_start, "touch": ctx.touch_count, "text": text})
	push_error("MovementCheck: %s in rally %d, touch %d: %s %s" % [rule, ctx.rally_number, ctx.touch_count, who, text])
