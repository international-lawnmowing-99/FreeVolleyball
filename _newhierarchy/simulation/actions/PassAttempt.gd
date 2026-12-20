class_name PassAttempt
extends Attempt

## Every first contact (M2d): serve reception, a dig off an attack or a block, a cover off
## our own block, a free ball or an overpass. It is one action because what differs is
## how hard the incoming ball is, and that is a continuum, so difficulty comes from the
## ball (`RallyState.incoming_flight`), not from the action type:
##   speed       how fast it arrives (launch speed less drag, BallFlight.arrival_speed)
##   time        how long the player has had to read it since it became predictable
##   readability a serve's toss or a hitter's arm read cleanly; a block deflection or a
##               net cord changes the ball's path late, and a float wobbles
##   spin        topspin dives (gravity scale above 1)
## The athlete meets speed and spin with handling (`reception`) and time and readability
## with reading (`game_read`), blended by how much of each the ball asks for.
##
## Two steps. First, can the player get to it? Their reach is a lunge plus how far they
## can run in the time left after reacting. A ball they can't reach comes down (the
## engine lands it). Then the contact is graded: the pass misses its aim by a distance
## from the skill-vs-difficulty margin, in a random direction (misses towards the net
## shortened, since players play the ball up rather than over), and where it ends up
## decides the result (M2b outcome set):
##   perfect    within the target tolerance of the aim
##   playable   on our side and reachable
##   shank      so far off our team can't play it: it lands and we lose the point
##   fault      a ball-handling fault on the contact (lift, double): the rally ends now
##   attackable_overpass / free_ball_overpass / overpass_out
##              over the net: close to it and high enough to hit, deeper, or out
##   not_reached  the player couldn't get to it (no contact)
## The aim and the tolerance follow difficulty: an easy ball is passed precisely to the
## setter, while on a hard ball "up and playable" in the middle of the court is success.
##
## The record says "receive" for the first contact after a serve and "dig" for every
## other first contact, so the box score keeps reception and dig lines apart.

const GRAVITY: float = BallFlight.GRAVITY
const PASS_TOPSPIN: float = 1.0
## Target tolerance for "perfect": precise on an easy ball, loose on the hardest.
const PERFECT_DISTANCE: float = 0.25
const HARD_PERFECT_DISTANCE: float = 1.5
## Box-score grade "good" (rather than "poor") for a playable pass this close to the aim.
const GOOD_PASS_DISTANCE: float = 1.5
const HARD_GOOD_PASS_DISTANCE: float = 3.0
## On a hard ball the aim moves from the setter's spot to "up in the middle": this far off
## the net, fully so from SAFE_AIM_FULL difficulty.
const SAFE_AIM_DEPTH: float = 3.0
const SAFE_AIM_START: float = 0.3
const SAFE_AIM_FULL: float = 0.7
## Margin (skill roll minus difficulty rating) at or above which the pass hits the aim.
const PERFECT_MARGIN: float = 20.0
## Metres of miss per point of margin below PERFECT_MARGIN (before the random spread).
const MISS_PER_MARGIN_POINT: float = 0.055
## Misses towards the net are scaled by this.
const TOWARD_NET_SCALE: float = 0.35
const SHANK_DISTANCE: float = 5.5
## How far outside the court lines a ball can still be chased down and played.
const PLAYABLE_OVERRUN: float = 2.5
## A ball this close to the net on the far side can be attacked by the opponents.
const ATTACKABLE_OVERPASS_DEPTH: float = 2.0
## A pass that crosses the net keeps travelling: its depth on the far side is the
## overshoot past the net times this.
const OVERPASS_CARRY: float = 3.0
const OVERPASS_CONTACT_HEIGHT: float = 1.0
const PLAYABLE_PASS_HEIGHT: float = 2.5
const FAULT_CHANCE_GOOD_MARGIN: float = 0.003
const FAULT_CHANCE_BAD_MARGIN: float = 0.01

## Difficulty, 0 (a slow, clean, early-read ball) to 1. Weights of the four inputs.
const SPEED_WEIGHT: float = 0.2
const TIME_WEIGHT: float = 0.3
const UNREADABLE_WEIGHT: float = 0.45
const SPIN_WEIGHT: float = 0.05
## Speeds (m/s) between which speed goes from no difficulty to full.
const EASY_SPEED: float = 8.0
const HARD_SPEED: float = 30.0
## Read time (seconds, scaled by readability) at or above which time adds no difficulty,
## and the span below it over which it adds all of it.
const AMPLE_READ_TIME: float = 1.0
const READ_TIME_SPAN: float = 0.7
## Difficulty 0..1 as a rating on the skill scale (ratings are roughly 0-100).
const DIFFICULTY_RATING_SCALE: float = 120.0
## game_read (0-1) on the 0-100 skill scale.
const READING_PER_GAME_READ: float = 90.0
## Reaching the ball (MovementModel, M12): react, move, then lunge. A lunge costs the
## touch: the full lunge adds this much difficulty.
const LUNGE_DIFFICULTY: float = 0.15
const MIN_TOUCH_CHANCE: float = 0.03
## The touch chance falls from certain to none as the distance goes from the first share
## of the player's reach to the second. A served ball floats and can be met anywhere on its
## way down; a spike has to be met where it is, so the lunge's last stretch rarely gets a
## platform under it (M10b: one band of 0.7 to 1.5 let a lunge reach nearly every spike, so
## defences dug 70 % of the attacks that beat the block, and aces were twice the real rate).
## M15: the second band was 0.3 to 0.9 while a digger's moves before the ball came were
## counted twice; measured once, it takes 0.4 to 1.0 for as many digs.
const TOUCH_RATIOS := {"serve": Vector2(0.9, 1.7), "default": Vector2(0.4, 1.0)}
const MAX_TOUCH_CHANCE: float = 0.98
## How readable each kind of incoming ball is, 1 = completely.
const READABILITY := {"serve": 1.0, "attack": 0.6, "block": 0.3, "free_ball": 1.0, "net_cord": 0.0}

## Metres the player must move to the ball. The engine fills it in from tracking.
var reach_distance: float = 0.0
## Set by the engine when the rally has hit its length cap: the ball goes down.
var forced_miss: bool = false
## Added to the ball's difficulty, e.g. after two receivers collide (ReceiverCall).
var extra_difficulty: float = 0.0

func resolve() -> AttemptOutcome:
	var outcome: AttemptOutcome = AttemptOutcome.new()
	var ball: Dictionary = describe_incoming(ctx.incoming_flight, ctx.ball_velocity)
	var lunge: float = 0.0 if actor == null else MovementModel.lunge_share(actor, reach_distance,
		float(ball.get("read_time", AMPLE_READ_TIME)), float(ball.get("readability", 1.0)))
	var difficulty: float = clampf(difficulty_for(ball) + extra_difficulty + LUNGE_DIFFICULTY * lunge, 0.0, 1.0)
	var touch_chance: float = 0.0 if forced_miss or actor == null else touch_chance_for(actor, ball, reach_distance)
	var touch_roll: float = rng.randf()

	outcome.actor = actor
	outcome.metadata["action"] = "receive" if str(ball["source"]) == "serve" else "dig"
	outcome.metadata["cover"] = ctx.dig_is_cover
	outcome.metadata["incoming_source"] = str(ball["source"])
	outcome.metadata["incoming_speed"] = float(ball["speed"])
	outcome.metadata["read_time"] = float(ball["read_time"])
	outcome.metadata["readability"] = float(ball["readability"])
	outcome.metadata["difficulty"] = difficulty
	outcome.metadata["reach_distance"] = reach_distance
	outcome.metadata["lunge"] = lunge
	outcome.metadata["touch_chance"] = touch_chance
	outcome.metadata["incoming_ball"] = _serialise_ball_state(ctx.ball_position, ctx.ball_velocity, ctx.ball_topspin)
	if forced_miss:
		outcome.metadata["rally_cap"] = true

	if ctx.tracing:
		RallyTrace.roll(ctx, "gets to it from %.2f m away? %s" % [reach_distance, RallyTrace.against(touch_roll, touch_chance)],
			"" if touch_roll < touch_chance else "rolled %.2f, needing under %.2f to get to it" % [touch_roll, touch_chance])
	if touch_roll >= touch_chance:
		# No contact. Not a fault: the ball comes down and the engine records where it lands.
		outcome.success = false
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.DIG_NOT_REACHED
		outcome.metadata["reception_grade"] = "error"
		return outcome

	var rating: float = difficulty * DIFFICULTY_RATING_SCALE
	var skill: float = effective_skill(actor, ball)
	var pass_roll: float = rng.randf_range(0.0, skill)
	var margin: float = pass_roll - rating
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	outcome.metadata["effective_skill"] = skill
	outcome.metadata["pass_roll"] = pass_roll
	outcome.metadata["receive_difficulty_rating"] = rating
	outcome.metadata["roll_off_difference"] = margin

	var setter_target: Vector3 = _perfect_pass_target()
	var aim_local: Vector3 = aim_for(CourtGeometry.to_team_relative(setter_target, side), difficulty)
	var aim: Vector3 = CourtGeometry.to_world(aim_local, side)
	var tolerance: Dictionary = tolerance_for(difficulty)
	var spread: float = rng.randf_range(0.5, 1.5)
	var miss: float = miss_distance_for(margin) * spread
	var angle: float = rng.randf_range(-PI, PI)
	var offset := Vector2(cos(angle), sin(angle)) * miss
	if offset.x < 0.0:
		offset.x *= TOWARD_NET_SCALE
	var landing_local := Vector3(aim_local.x + offset.x, aim_local.y, aim_local.z + offset.y)
	if landing_local.x < 0.0:
		landing_local.x *= OVERPASS_CARRY
	var miss_from_target: float = offset.length()
	var fault_roll: float = rng.randf()
	var fault_chance: float = FAULT_CHANCE_GOOD_MARGIN if margin >= 0.0 else FAULT_CHANCE_BAD_MARGIN

	if ctx.tracing:
		RallyTrace.roll(ctx, "pass: rolled %.1f of %.1f against a difficulty of %.1f: margin %+.1f" % [pass_roll, skill, rating, margin],
			"rolled %.0f against a difficulty of %.0f" % [pass_roll, rating])
		RallyTrace.roll(ctx, "miss: %.2f m x a spread of %.2f at %.0f°, from an aim of %s" % [miss_distance_for(margin), spread, rad_to_deg(angle), RallyTrace.at(aim)])
		RallyTrace.roll(ctx, "handling fault? " + RallyTrace.against(fault_roll, fault_chance))
	var result: String = classify(landing_local, miss_from_target, fault_roll < fault_chance, float(tolerance["perfect"]), ctx.court())
	var reception_target: Vector3
	var ball_max_height: float
	match result:
		AttemptResults.PASS_PERFECT:
			reception_target = aim
			ball_max_height = _perfect_pass_max_height(reception_target)
		AttemptResults.PASS_PLAYABLE:
			landing_local.y = aim_local.y if miss_from_target < 1.0 else PLAYABLE_PASS_HEIGHT
			reception_target = CourtGeometry.to_world(landing_local, side)
			ball_max_height = _standard_pass_max_height(reception_target)
		AttemptResults.PASS_FAULT:
			reception_target = ctx.ball_position
			ball_max_height = ctx.ball_position.y
		AttemptResults.PASS_SHANK, AttemptResults.PASS_OVERPASS_OUT:
			landing_local.y = 0.0
			reception_target = CourtGeometry.to_world(landing_local, side)
			ball_max_height = _standard_pass_max_height(Vector3(0.0, maxf(ctx.ball_position.y, 1.0), 0.0))
		_:
			landing_local.y = OVERPASS_CONTACT_HEIGHT
			reception_target = CourtGeometry.to_world(landing_local, side)
			ball_max_height = maxf(_standard_pass_max_height(reception_target), ctx.rules.net_height + 0.5)

	# The ball must rise off the platform, however high the contact.
	ball_max_height = maxf(ball_max_height, ctx.ball_position.y + 0.3)
	var result_velocity: Vector3 = Vector3.ZERO
	if result != AttemptResults.PASS_FAULT:
		result_velocity = _find_well_behaved_parabola(ctx.ball_position, reception_target, ball_max_height)

	outcome.success = result in [AttemptResults.PASS_PERFECT, AttemptResults.PASS_PLAYABLE]
	# Only a ball-handling fault ends the rally at the contact. A shank or an overpass going
	# out is still in play until it lands (the engine follows it).
	outcome.terminal = result == AttemptResults.PASS_FAULT
	if outcome.terminal:
		outcome.point_winner = ctx.team_without_ball
	outcome.metadata["result"] = result
	outcome.metadata["miss_distance"] = miss_from_target
	outcome.metadata["perfect_tolerance"] = float(tolerance["perfect"])
	outcome.metadata["reception_grade"] = reception_grade_for(result, miss_from_target, float(tolerance["good"]))
	outcome.metadata["reception_target"] = VectorData.to_dict(reception_target)
	outcome.metadata["projected_target_position"] = VectorData.to_dict(reception_target)
	outcome.metadata["ball_max_height"] = ball_max_height
	outcome.metadata["projected_velocity"] = VectorData.to_dict(result_velocity)
	outcome.metadata["projected_topspin"] = PASS_TOPSPIN
	outcome.metadata["projected_flight_time"] = _time_till_ball_at_position(ctx.ball_position, result_velocity, reception_target)

	return outcome

## The incoming ball as the player meets it: {"source", "speed", "read_time",
## "readability", "spin"}. `flight` is RallyState.incoming_flight; with none (an unknown
## ball) it is treated as a clean, readable ball at the given velocity.
static func describe_incoming(flight: Dictionary, fallback_velocity: Vector3 = Vector3.ZERO) -> Dictionary:
	if flight.is_empty():
		return {"source": "free_ball", "speed": fallback_velocity.length(), "read_time": AMPLE_READ_TIME, "readability": 1.0, "spin": 1.0}
	var gravity_scale: float = float(flight.get("gravity_scale", 1.0))
	var now: float = float(flight.get("now", 0.0))
	var origin: Vector3 = flight.get("origin", Vector3.ZERO)
	var velocity: Vector3 = flight.get("velocity", Vector3.ZERO)
	var at_contact: Vector3 = BallFlight.velocity_at(velocity, now, gravity_scale)
	var travelled: float = Vector2(velocity.x, velocity.z).length() * now
	var source: String = str(flight.get("source", "free_ball"))
	return {
		"source": source,
		"speed": BallFlight.arrival_speed(at_contact.length(), travelled),
		"read_time": float(flight.get("read_time", now)),
		"readability": float(flight.get("readability", READABILITY.get(source, 1.0))),
		"spin": gravity_scale,
	}

## 0 (easy) to 1 (as hard as a ball gets).
static func difficulty_for(ball: Dictionary) -> float:
	var terms: Dictionary = difficulty_terms(ball)
	return clampf(
		SPEED_WEIGHT * float(terms["speed"]) + TIME_WEIGHT * float(terms["time"])
			+ UNREADABLE_WEIGHT * float(terms["unreadable"]) + SPIN_WEIGHT * float(terms["spin"]),
		0.0, 1.0)

## Each input as 0..1.
static func difficulty_terms(ball: Dictionary) -> Dictionary:
	var readability: float = clampf(float(ball.get("readability", 1.0)), 0.0, 1.0)
	var useful_time: float = float(ball.get("read_time", AMPLE_READ_TIME)) * readability
	return {
		"speed": clampf((float(ball.get("speed", 0.0)) - EASY_SPEED) / (HARD_SPEED - EASY_SPEED), 0.0, 1.0),
		"time": clampf((AMPLE_READ_TIME - useful_time) / READ_TIME_SPAN, 0.0, 1.0),
		"unreadable": 1.0 - readability,
		"spin": clampf((float(ball.get("spin", 1.0)) - 1.0) / 2.0, 0.0, 1.0),
	}

## The athlete's skill against this ball: handling (reception) for pace and spin, reading
## (game_read) for time and readability, weighted by how much of each the ball demands.
static func effective_skill(athlete: AthleteData, ball: Dictionary) -> float:
	var handling: float = float(athlete.reception) if athlete != null else 0.0
	var reading: float = clampf(float(athlete.game_read) * READING_PER_GAME_READ, 0.0, 100.0) if athlete != null else 0.0
	var terms: Dictionary = difficulty_terms(ball)
	var pace_load: float = float(terms["speed"]) + float(terms["spin"])
	var read_load: float = float(terms["time"]) + float(terms["unreadable"])
	if pace_load + read_load < 0.01:
		return handling
	return (handling * pace_load + reading * read_load) / (pace_load + read_load)

## Chance the player gets to the ball at all: their reach in the ball's read time
## (MovementModel: react, move, lunge) against the distance.
static func touch_chance_for(athlete: AthleteData, ball: Dictionary, distance: float) -> float:
	var reach: float = MovementModel.reach_in(athlete, float(ball.get("read_time", AMPLE_READ_TIME)),
		float(ball.get("readability", 1.0)))
	var ratio: float = maxf(distance, 0.0) / reach
	if ratio > 1.001:
		# M15: past the end of the lunge there is no touch, whatever the band says.
		return 0.0
	var band: Vector2 = TOUCH_RATIOS.get(str(ball.get("source", "")), TOUCH_RATIOS["default"])
	return clampf(1.0 - smoothstep(band.x, band.y, ratio), MIN_TOUCH_CHANCE, MAX_TOUCH_CHANCE)

## Where the player aims, in team-relative space: the setter's spot on an easy ball,
## moving to "up in the middle", SAFE_AIM_DEPTH off the net, as the ball gets harder.
static func aim_for(setter_spot_local: Vector3, difficulty: float) -> Vector3:
	var safety: float = clampf((difficulty - SAFE_AIM_START) / (SAFE_AIM_FULL - SAFE_AIM_START), 0.0, 1.0)
	var safe := Vector3(maxf(setter_spot_local.x, SAFE_AIM_DEPTH), setter_spot_local.y, 0.0)
	return setter_spot_local.lerp(safe, safety)

## How close to the aim counts as perfect, and as good (box score), for this difficulty.
static func tolerance_for(difficulty: float) -> Dictionary:
	var d: float = clampf(difficulty, 0.0, 1.0)
	return {
		"perfect": lerpf(PERFECT_DISTANCE, HARD_PERFECT_DISTANCE, d),
		"good": lerpf(GOOD_PASS_DISTANCE, HARD_GOOD_PASS_DISTANCE, d),
	}

## Metres the pass misses its target by, before the random spread.
static func miss_distance_for(margin: float) -> float:
	return maxf(PERFECT_MARGIN - margin, 0.0) * MISS_PER_MARGIN_POINT

## The pass result for where the ball ends up, in the passing team's frame (+x from the
## net into its own half). A negative x is over the net.
static func classify(landing_local: Vector3, miss_from_target: float, faulted: bool, perfect_distance: float = PERFECT_DISTANCE,
		court: CourtGeometry = null) -> String:
	court = CourtGeometry.or_standard(court)
	if faulted:
		return AttemptResults.PASS_FAULT
	if landing_local.x < 0.0:
		var depth: float = -landing_local.x
		if depth > court.half_length or absf(landing_local.z) > court.half_width:
			return AttemptResults.PASS_OVERPASS_OUT
		if depth < ATTACKABLE_OVERPASS_DEPTH:
			return AttemptResults.PASS_ATTACKABLE_OVERPASS
		return AttemptResults.PASS_FREE_BALL_OVERPASS
	if miss_from_target > SHANK_DISTANCE \
			or landing_local.x > court.half_length + PLAYABLE_OVERRUN \
			or absf(landing_local.z) > court.half_width + PLAYABLE_OVERRUN:
		return AttemptResults.PASS_SHANK
	if miss_from_target < perfect_distance:
		return AttemptResults.PASS_PERFECT
	return AttemptResults.PASS_PLAYABLE

## The box score's reception grade (M9) for a pass result.
static func reception_grade_for(result: String, miss_from_target: float, good_distance: float = GOOD_PASS_DISTANCE) -> String:
	match result:
		AttemptResults.PASS_PERFECT:
			return "perfect"
		AttemptResults.PASS_PLAYABLE:
			return "good" if miss_from_target < good_distance else "poor"
		AttemptResults.PASS_ATTACKABLE_OVERPASS, AttemptResults.PASS_FREE_BALL_OVERPASS:
			return "poor"
	return "error"

func _perfect_pass_target() -> Vector3:
	var side_with_ball: float = ctx.court_side_for(ctx.team_with_ball)
	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	var jump_set_height: float = 2.8
	if setter != null:
		jump_set_height = float(setter.jump_set_height)

	if setter == actor:
		return Vector3(side_with_ball * 3.13, jump_set_height, 0.0)

	return Vector3(side_with_ball * 1.0, jump_set_height, 0.0)

func _perfect_pass_max_height(reception_target: Vector3) -> float:
	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	var setter_speed: float = 6.5
	if setter != null:
		setter_speed = max(float(setter.speed), 0.5)

	var setter_jump_set_time: float = 0.2 + 1.0 + reception_target.distance_to(ctx.ball_position) / setter_speed
	var height_difference_to_target: float = reception_target.y - ctx.ball_position.y
	var initial_y_velocity: float = (
		height_difference_to_target + 0.5 * GRAVITY * setter_jump_set_time * setter_jump_set_time
	) / max(setter_jump_set_time, 0.01)

	return initial_y_velocity * initial_y_velocity / (2.0 * GRAVITY) + ctx.ball_position.y

func _standard_pass_max_height(reception_target: Vector3) -> float:
	return rng.randf_range(reception_target.y + 0.5, reception_target.y + 3.5)

func _find_well_behaved_parabola(start_position: Vector3, end_position: Vector3, max_height: float) -> Vector3:
	if max_height <= start_position.y or max_height < end_position.y:
		return Vector3.ZERO

	var xz_distance: float = Vector3(start_position.x, 0.0, start_position.z).distance_to(Vector3(end_position.x, 0.0, end_position.z))
	var y_velocity: float = sqrt(2.0 * GRAVITY * (max_height - start_position.y))
	var time: float = y_velocity / GRAVITY + sqrt(2.0 * GRAVITY * (max_height - end_position.y)) / GRAVITY
	if time <= 0.0:
		return Vector3.ZERO

	var xz_velocity: float = xz_distance / time
	var xz_direction: Vector3 = Vector3(end_position.x - start_position.x, 0.0, end_position.z - start_position.z)
	if xz_direction.length() <= 0.0001:
		return Vector3(0.0, y_velocity, 0.0)

	xz_direction = xz_direction.normalized()
	return Vector3(xz_direction.x * xz_velocity, y_velocity, xz_direction.z * xz_velocity)

func _time_till_ball_at_position(position: Vector3, linear_velocity: Vector3, reception_target: Vector3) -> float:
	var ball_xz_velocity: float = Vector3(linear_velocity.x, 0.0, linear_velocity.z).length()
	if ball_xz_velocity <= 0.0:
		return 0.0

	var ball_xz_distance: float = Vector3(position.x - reception_target.x, 0.0, position.z - reception_target.z).length()
	return ball_xz_distance / ball_xz_velocity

func _serialise_ball_state(position: Vector3, velocity: Vector3, topspin: float) -> Dictionary:
	return {
		"position": VectorData.to_dict(position),
		"velocity": VectorData.to_dict(velocity),
		"topspin": topspin
	}
