class_name PassAttempt
extends Attempt

## A first contact: serve reception, and through DigAttempt a dig (M2b outcome set).
##
## The pass aims at the setter's target. How far it misses comes from the skill-vs-
## difficulty margin, in a random direction; misses towards the net are shortened,
## since passers play the ball up and back rather than over. Where the ball ends up
## decides the result:
##   perfect    within 0.25 m of the target
##   playable   on the passing team's side and reachable
##   shank      so far off its own team can't play it: it lands and they lose the point
##   fault      a ball-handling fault on the contact (lift, double): the rally ends now
##   attackable_overpass / free_ball_overpass / overpass_out
##              over the net: close to it and high enough to hit, deeper, or out

const GRAVITY: float = 9.8
const PASS_TOPSPIN: float = 1.0
const PERFECT_DISTANCE: float = 0.25
## Margin (skill roll minus difficulty) at or above which the pass hits the target.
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
## Box-score grade for a playable pass this close to the target.
const GOOD_PASS_DISTANCE: float = 1.5

func resolve() -> AttemptOutcome:
	var outcome: AttemptOutcome = AttemptOutcome.new()
	var receive_difficulty_rating: float = _receive_difficulty_rating()
	var pass_roll: float = rng.randf_range(0.0, float(actor.reception))
	var margin: float = pass_roll - receive_difficulty_rating
	var side: float = ctx.court_side_for(ctx.team_with_ball)

	outcome.actor = actor
	outcome.metadata["action"] = "receive"
	outcome.metadata["pass_roll"] = pass_roll
	outcome.metadata["receive_difficulty_rating"] = receive_difficulty_rating
	outcome.metadata["roll_off_difference"] = margin
	outcome.metadata["incoming_ball"] = _serialise_ball_state(ctx.ball_position, ctx.ball_velocity, ctx.ball_topspin)

	var ideal_target: Vector3 = _perfect_pass_target()
	var ideal_local: Vector3 = CourtGeometry.to_team_relative(ideal_target, side)
	var miss: float = miss_distance_for(margin) * rng.randf_range(0.5, 1.5)
	var angle: float = rng.randf_range(-PI, PI)
	var offset := Vector2(cos(angle), sin(angle)) * miss
	if offset.x < 0.0:
		offset.x *= TOWARD_NET_SCALE
	var landing_local := Vector3(ideal_local.x + offset.x, ideal_local.y, ideal_local.z + offset.y)
	if landing_local.x < 0.0:
		landing_local.x *= OVERPASS_CARRY
	var miss_from_target: float = offset.length()
	var fault_roll: float = rng.randf()
	var fault_chance: float = FAULT_CHANCE_GOOD_MARGIN if margin >= 0.0 else FAULT_CHANCE_BAD_MARGIN

	var result: String = classify(landing_local, miss_from_target, fault_roll < fault_chance)
	var reception_target: Vector3
	var ball_max_height: float
	match result:
		AttemptResults.PASS_PERFECT:
			reception_target = ideal_target
			ball_max_height = _perfect_pass_max_height(reception_target)
		AttemptResults.PASS_PLAYABLE:
			landing_local.y = ideal_local.y if miss_from_target < 1.0 else PLAYABLE_PASS_HEIGHT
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
			ball_max_height = maxf(_standard_pass_max_height(reception_target), RallyEngine.NET_HEIGHT + 0.5)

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
	outcome.metadata["reception_grade"] = reception_grade_for(result, miss_from_target)
	outcome.metadata["reception_target"] = _serialise_vector3(reception_target)
	outcome.metadata["projected_target_position"] = _serialise_vector3(reception_target)
	outcome.metadata["ball_max_height"] = ball_max_height
	outcome.metadata["projected_velocity"] = _serialise_vector3(result_velocity)
	outcome.metadata["projected_topspin"] = PASS_TOPSPIN
	outcome.metadata["projected_flight_time"] = _time_till_ball_at_position(ctx.ball_position, result_velocity, reception_target)

	return outcome

## Metres the pass misses its target by, before the random spread.
static func miss_distance_for(margin: float) -> float:
	return maxf(PERFECT_MARGIN - margin, 0.0) * MISS_PER_MARGIN_POINT

## The pass result for where the ball ends up, in the passing team's frame (+x from the
## net into its own half). A negative x is over the net.
static func classify(landing_local: Vector3, miss_from_target: float, faulted: bool) -> String:
	if faulted:
		return AttemptResults.PASS_FAULT
	if landing_local.x < 0.0:
		var depth: float = -landing_local.x
		if depth > CourtGeometry.HALF_LENGTH or absf(landing_local.z) > CourtGeometry.HALF_WIDTH:
			return AttemptResults.PASS_OVERPASS_OUT
		if depth < ATTACKABLE_OVERPASS_DEPTH:
			return AttemptResults.PASS_ATTACKABLE_OVERPASS
		return AttemptResults.PASS_FREE_BALL_OVERPASS
	if miss_from_target > SHANK_DISTANCE \
			or landing_local.x > CourtGeometry.HALF_LENGTH + PLAYABLE_OVERRUN \
			or absf(landing_local.z) > CourtGeometry.HALF_WIDTH + PLAYABLE_OVERRUN:
		return AttemptResults.PASS_SHANK
	if miss_from_target < PERFECT_DISTANCE:
		return AttemptResults.PASS_PERFECT
	return AttemptResults.PASS_PLAYABLE

## The box score's reception grade (M9) for a pass result.
static func reception_grade_for(result: String, miss_from_target: float) -> String:
	match result:
		AttemptResults.PASS_PERFECT:
			return "perfect"
		AttemptResults.PASS_PLAYABLE:
			return "good" if miss_from_target < GOOD_PASS_DISTANCE else "poor"
		AttemptResults.PASS_ATTACKABLE_OVERPASS, AttemptResults.PASS_FREE_BALL_OVERPASS:
			return "poor"
	return "error"

func _receive_difficulty_rating() -> float:
	return float(clamp(ctx.serve_receive_difficulty, 0.05, 1.0) * 100.0)

func _perfect_pass_target() -> Vector3:
	var side_with_ball: float = ctx.court_side_for(ctx.team_with_ball)
	var setter: AthleteStats = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	var jump_set_height: float = 2.8
	if setter != null:
		jump_set_height = float(setter.jumpSetHeight)

	if setter == actor:
		return Vector3(side_with_ball * 3.13, jump_set_height, 0.0)

	return Vector3(side_with_ball * 1.0, jump_set_height, 0.0)

func _perfect_pass_max_height(reception_target: Vector3) -> float:
	var setter: AthleteStats = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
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
		"position": _serialise_vector3(position),
		"velocity": _serialise_vector3(velocity),
		"topspin": topspin
	}

func _serialise_vector3(value: Vector3) -> Dictionary:
	return {
		"x": value.x,
		"y": value.y,
		"z": value.z
	}
