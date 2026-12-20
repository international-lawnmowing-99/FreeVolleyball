extends Attempt
class_name SetAttempt

const GRAVITY: float = BallFlight.GRAVITY
const SET_TOPSPIN: float = 0.35
const MAX_SET_SPEED: float = 10.0
## Hitter's read of a bad set (choose_contact).
const REACTION_TIME: float = 0.3
const HEIGHT_LOSS_COST: float = 3.0
const DISTANCE_COST: float = 1.0
const LATE_COST: float = 4.0
const CONTACT_SAMPLE_STEP: float = 0.02
## The most a hitter who can't get to a point counts as late for it (metres).
const OUT_OF_REACH: float = 10.0
## Lowest point on the set's path a hitter considers.
const CONTACT_FLOOR: float = 1.5
## Where the other team plays a set that drifts over the net.
const OVER_NET_CONTACT_HEIGHT: float = 1.0
## A libero in the front zone sets with the forearms (M6): an overhand set from there
## can't be attacked above the net (13.3.6), so the libero gives up the cleaner finger
## set. A forearm set can't be a lift or double contact but is less accurate: it is
## judged as if the setting skill were this fraction of the libero's.
const FOREARM_SET_SKILL_FACTOR: float = 0.75
## M6d: a libero in the front zone sometimes keeps the finger set anyway (the real rule
## allows it; only an attack completed above the net off it is a fault, 19.3.1.4). The
## chance rises with the libero's setting: first guesses for M10b.
## The share of set skill lost at the full lunge (decision 40(a)).
const LUNGE_PENALTY: float = 0.3
const LIBERO_FINGER_SET_BASE: float = 0.1
const LIBERO_FINGER_SET_PER_SKILL: float = 0.25

func resolve() -> SetOutcome:
	var outcome := SetOutcome.new()
	var chosen_option: Dictionary = ctx.chosen_set_option
	var set_origin: Vector3 = ctx.last_pass_target if ctx.last_pass_target != Vector3.ZERO else ctx.ball_position
	var desired_target: Vector3 = chosen_option.get("contact_position", Vector3.ZERO)
	var desired_velocity: Vector3 = chosen_option.get("set_velocity", Vector3.ZERO)
	var difficulty: float = float(chosen_option.get("set_difficulty", 0.45))
	var technique := technique_for(ctx, actor, set_origin)
	var libero_finger_set := false
	if technique == "forearm":
		var finger_roll: float = rng.randf()
		var finger_chance: float = LIBERO_FINGER_SET_BASE + LIBERO_FINGER_SET_PER_SKILL * clampf(float(actor.set) / 100.0, 0.0, 1.0)
		if ctx.tracing:
			RallyTrace.roll(ctx, "libero in the front zone; sets with the fingers anyway? " + RallyTrace.against(finger_roll, finger_chance))
		if finger_roll < finger_chance:
			technique = "overhand"
			libero_finger_set = true
	var set_skill: float = float(actor.set) * (FOREARM_SET_SKILL_FACTOR if technique == "forearm" else 1.0)
	# A set played at the end of a lunge or a dive is a worse one (decision 40(a)).
	set_skill *= 1.0 - LUNGE_PENALTY * float(ctx.second_ball.get("lunge", 0.0)) if ctx.second_ball.get("player") == actor else 1.0
	var error_threshold: float = 0.0 if technique == "forearm" else 100.0 * pow((set_skill / 100.0 - 1.0), 8.0)
	var perfect_threshold: float = 100.0 - 100.0 / (1.0 + pow(2.71828, -((set_skill / 100.0) - 0.5) / 0.1))
	ctx.chosen_set_option["libero_front_zone_overhand_set"] = libero_finger_set
	var set_execution: float = rng.randf_range(0.0, 100.0)
	if ctx.tracing:
		RallyTrace.roll(ctx, "set: rolled %.1f of 100 with a skill of %.1f: over %.1f is perfect, under %.4f is a fault" % [
			set_execution, set_skill, perfect_threshold, error_threshold], "rolled %.0f, needing over %.0f to be perfect" % [set_execution, perfect_threshold])
	var projected_velocity: Vector3 = desired_velocity
	var actual_target: Vector3 = desired_target
	var set_quality: String = "perfect"

	outcome.actor = actor
	outcome.success = true
	outcome.metadata["roll"] = set_execution
	outcome.metadata["action"] = "set"
	outcome.metadata["set_difficulty"] = difficulty
	outcome.metadata["target_attacker_name"] = str(chosen_option.get("attacker_name", ""))
	outcome.metadata["set_time"] = float(chosen_option.get("set_time", 0.0))
	outcome.metadata["set_lane"] = str(chosen_option.get("attack_lane", ""))
	outcome.metadata["set_court_bucket"] = str(chosen_option.get("court_bucket", ""))
	outcome.metadata["error_threshold"] = error_threshold
	outcome.metadata["perfect_threshold"] = perfect_threshold
	outcome.metadata["technique"] = technique
	if libero_finger_set:
		outcome.metadata["libero_front_zone_overhand_set"] = true

	var side: float = ctx.court_side_for(ctx.team_with_ball)
	if desired_target == Vector3.ZERO:
		# No option was read: the setter bails out with a high ball to the left side.
		desired_target = CourtGeometry.to_world(Vector3(1.0, 3.0, 3.0), side)
		set_execution = minf(set_execution, perfect_threshold)

	# Only a ball-handling error (a lift or double contact) is a fault, and it happens at
	# the contact. A set that comes out badly is still in play; the hitter adapts to it.
	if set_execution < error_threshold:
		outcome.success = false
		outcome.terminal = true
		outcome.point_winner = ctx.team_without_ball
		set_quality = "error"
		outcome.metadata["result"] = AttemptResults.SET_FAULT
		outcome.metadata["fault_kind"] = "ball_handling"
		outcome.metadata["set_quality"] = set_quality
		return outcome

	var attacker: AthleteData = chosen_option.get("attacker", null)
	var back_row: bool = str(chosen_option.get("court_bucket", "")) == "back"
	var share: float = SpikeJump.BACK_HORIZONTAL_SHARE if back_row else SpikeJump.FRONT_HORIZONTAL_SHARE
	var perfect_velocity: Vector3 = Vector3.ZERO
	if set_execution > perfect_threshold:
		perfect_velocity = _perfect_set_velocity(set_origin, desired_target, desired_velocity)
	if perfect_velocity != Vector3.ZERO and perfect_velocity.length() <= MAX_SET_SPEED:
		projected_velocity = perfect_velocity
		actual_target = desired_target
		set_quality = "perfect"
	else:
		projected_velocity = _bad_set_velocity(set_origin, desired_target, desired_velocity, perfect_threshold, maxf(set_execution, 0.0))
		var contact: Dictionary = choose_contact(set_origin, projected_velocity, attacker, side, back_row, desired_target, _late_by(attacker))
		actual_target = contact["position"]
		share = float(contact["share"])
		set_quality = "imperfect"
		outcome.metadata["contact_adjustment"] = contact["adjustment"]
		outcome.metadata["hitter_late_by"] = float(contact.get("late_by", 0.0))

	var flight_time: float = _time_till_ball_at_position(set_origin, projected_velocity, actual_target)
	if set_quality == "perfect" and _late_by(attacker).is_valid():
		# M15: a good set for a hitter who won't be there (the least late of a late lot).
		outcome.metadata["hitter_late_by"] = float(_late_by(attacker).call(actual_target, flight_time))
	outcome.metadata["projected_velocity"] = VectorData.to_dict(projected_velocity)
	outcome.metadata["projected_topspin"] = SET_TOPSPIN
	outcome.metadata["projected_target_position"] = VectorData.to_dict(actual_target)
	outcome.metadata["projected_flight_time"] = flight_time
	outcome.metadata["set_quality"] = set_quality
	outcome.metadata["result"] = _result_for(set_quality, actual_target)

	# Carry the old project behaviour forward by letting an imperfect set move the attack contact.
	ctx.chosen_set_option["contact_position"] = actual_target
	ctx.chosen_set_option["set_velocity"] = projected_velocity
	ctx.chosen_set_option["set_speed"] = projected_velocity.length()
	ctx.chosen_set_option["set_time"] = float(outcome.metadata["projected_flight_time"])
	ctx.chosen_set_option["horizontal_share"] = share
	ctx.chosen_set_option["set_difficulty"] = clamp(
		float(ctx.chosen_set_option.get("set_difficulty", difficulty)) + (0.18 if set_quality == "imperfect" else 0.0),
		0.0,
		1.0
	)

	if outcome.success:
		outcome.terminal = false
	else:
		outcome.terminal = true
		outcome.point_winner = ctx.team_without_ball

	return outcome

## RallyRescues.hitter_late_by for the hitter being set, or an invalid Callable in a rally
## whose players aren't tracked (some tests and tools).
func _late_by(attacker: AthleteData) -> Callable:
	if attacker == null or not ctx.tracking_by_athlete.has(attacker) or ctx.movement_time <= 0.0:
		return Callable()
	return RallyRescues.hitter_late_by.bind(ctx, attacker, true)

## How `setter` usually plays this set: "overhand", or "forearm" for a libero whose set
## would start in front of the attack line (M6, rules 13.3.6 and 19.3.1.4). `resolve()`
## sometimes keeps the libero's finger set there anyway (M6d).
static func technique_for(ctx: RallyState, setter: AthleteData, set_origin: Vector3) -> String:
	if setter == null or not RoleResolver.is_libero(ctx.team_with_ball_match_data, setter):
		return "overhand"
	var local := CourtGeometry.to_team_relative(set_origin, ctx.court_side_for(ctx.team_with_ball))
	return "forearm" if local.x < ctx.court().attack_line else "overhand"

## Where the hitter meets a set that didn't go where it was meant to (docs/spike-contact.md,
## "Adjusting to the set"). Samples the set's path from its apex down and scores each
## point the hitter could legally and safely reach: height lost below their reach costs
## most, then distance from their ideal contact, then running further than they can
## before they must jump. Returns {"position", "share", "adjustment"}; adjustment is
## "adjusted", "over_net" (no point on our side: it goes over) or "scramble" (nothing
## legal: the safest reachable point, for M3's off-system play); also "time", seconds into the
## flight. `late_by` (point, seconds into the set -> metres short) asks the movement planner
## how near the hitter gets from where they really are (M15); without it they are taken to
## stand at `planned`.
static func choose_contact(origin: Vector3, velocity: Vector3, attacker: AthleteData, side: float, back_row: bool, planned: Vector3,
		late_by := Callable()) -> Dictionary:
	var reach: float = maxf(float(attacker.spike_height), 2.2) if attacker != null else 3.0
	if back_row:
		reach = maxf(reach - 0.08, 2.25)
	var ideal: float = SpikeJump.ideal_contact_distance(attacker, back_row)
	var minimum: float = SpikeJump.min_contact_distance(attacker, back_row)
	var jump_time: float = SpikeJump.time_to_apex(float(attacker.vertical_jump) if attacker != null else SpikeJump.DEFAULT_JUMP)
	var planned_local: Vector3 = CourtGeometry.to_team_relative(planned, side)
	var apex_time: float = maxf(velocity.y / GRAVITY, 0.0)
	var end_time: float = BallFlight.time_to_descend_to(origin, velocity, CONTACT_FLOOR, 1.0)
	if end_time < apex_time:
		end_time = apex_time
	var best: Dictionary = {}
	var best_cost: float = INF
	var fallback: Dictionary = {}
	var fallback_cost: float = INF
	var crossed: bool = false
	var t: float = apex_time
	while t <= end_time + 1e-6:
		var point: Vector3 = BallFlight.position_at(origin, velocity, t, 1.0)
		var local: Vector3 = CourtGeometry.to_team_relative(point, side)
		if local.x < 0.0:
			crossed = true
		else:
			var late: float
			if late_by.is_valid():
				late = minf(late_by.call(point, t) if point.y <= reach + 1e-3 else 0.0, OUT_OF_REACH)
			else:
				var shift: float = Vector2(local.x - planned_local.x, local.z - planned_local.z).length()
				late = maxf(shift - MovementModel.distance_in(attacker, t - REACTION_TIME - jump_time), 0.0)
			var cost: float = maxf(reach - point.y, 0.0) * HEIGHT_LOSS_COST \
				+ absf(local.x - ideal) * DISTANCE_COST \
				+ late * LATE_COST
			var reachable: bool = point.y <= reach + 1e-3
			if reachable and local.x >= minimum and cost < best_cost:
				best_cost = cost
				best = {"position": point, "distance": local.x, "late_by": late, "time": t}
			if cost + absf(minf(local.x - minimum, 0.0)) * LATE_COST < fallback_cost:
				fallback_cost = cost + absf(minf(local.x - minimum, 0.0)) * LATE_COST
				fallback = {"position": point, "distance": local.x, "time": t}
		t += CONTACT_SAMPLE_STEP
	if not best.is_empty():
		return {"position": best["position"], "share": SpikeJump.usable_share(attacker, float(best["distance"]), back_row), "adjustment": "adjusted",
			"late_by": best["late_by"], "time": best["time"]}
	if crossed:
		var far_time: float = BallFlight.time_to_descend_to(origin, velocity, OVER_NET_CONTACT_HEIGHT, 1.0)
		var far_point: Vector3 = BallFlight.position_at(origin, velocity, maxf(far_time, 0.0), 1.0)
		if CourtGeometry.to_team_relative(far_point, side).x < 0.0:
			return {"position": far_point, "share": 0.0, "adjustment": "over_net", "time": maxf(far_time, 0.0)}
	if fallback.is_empty():
		return {"position": planned, "share": 0.0, "adjustment": "scramble", "time": end_time}
	return {"position": fallback["position"], "share": 0.0, "adjustment": "scramble", "time": fallback["time"]}

## Set result for a ball that left the setter's hands cleanly. An imperfect set that comes
## down on the far side of the net is a free ball for the other team.
func _result_for(set_quality: String, actual_target: Vector3) -> String:
	if set_quality == "perfect":
		return AttemptResults.SET_PERFECT
	var local_target: Vector3 = CourtGeometry.to_team_relative(actual_target, ctx.court_side_for(ctx.team_with_ball))
	if local_target.x < 0.0:
		return AttemptResults.SET_IMPERFECT_OVER_NET
	return AttemptResults.SET_IMPERFECT_OWN_SIDE

func _perfect_set_velocity(set_origin: Vector3, desired_target: Vector3, desired_velocity: Vector3) -> Vector3:
	if desired_velocity != Vector3.ZERO and desired_velocity.length() <= MAX_SET_SPEED:
		return desired_velocity

	if desired_target.y <= set_origin.y:
		var downward_velocity: Variant = _find_downwards_parabola(set_origin, desired_target)
		return downward_velocity if downward_velocity != null else Vector3.ZERO

	var set_max_height: float = max(desired_target.y + 0.9, set_origin.y + 0.6)
	return _find_well_behaved_parabola(set_origin, desired_target, set_max_height)

func _bad_set_velocity(
	set_origin: Vector3,
	desired_target: Vector3,
	theoretical_velocity: Vector3,
	perfect_threshold: float,
	set_execution: float
) -> Vector3:
	# Work in the setting team's frame so the error model is the same on both
	# sides of the net (the angle below is measured from the +x axis).
	var team_side: float = ctx.court_side_for(ctx.team_with_ball)
	set_origin = CourtGeometry.to_team_relative(set_origin, team_side)
	desired_target = CourtGeometry.to_team_relative(desired_target, team_side)
	theoretical_velocity = CourtGeometry.to_team_relative(theoretical_velocity, team_side)
	var ideal_velocity: Vector3 = theoretical_velocity
	if ideal_velocity == Vector3.ZERO:
		ideal_velocity = _perfect_set_velocity(set_origin, desired_target, theoretical_velocity)

	var xz_length: float = Vector3(ideal_velocity.x, 0.0, ideal_velocity.z).length()
	if xz_length <= 0.001:
		return CourtGeometry.direction_to_world(ideal_velocity, team_side)

	var theoretical_xz_angle: float = _signed_angle(Vector3(1, 0, 0), Vector3(desired_target.x - set_origin.x, 0, desired_target.z - set_origin.z), Vector3.UP)
	var theoretical_y_angle: float = atan(ideal_velocity.y / xz_length)
	var difference: float = clamp((perfect_threshold - set_execution) / 100.0, 0.05, 1.0)
	var xz_error: float = rng.randf() * 0.35 * difference
	var y_error: float = rng.randf() * 0.45 * difference
	var speed_error: float = rng.randf() * 0.25 * difference

	var xz_angle: float = theoretical_xz_angle * (1.0 + _random_sign() * xz_error)
	var y_angle: float = theoretical_y_angle * (1.0 + y_error)
	var speed: float = min(MAX_SET_SPEED, ideal_velocity.length() * (1.0 + _random_sign() * speed_error))

	if ctx.tracing:
		RallyTrace.roll(ctx, "off target: direction %+.1f %%, loft %+.1f %%, speed %+.1f %%" % [
			100.0 * (xz_angle / theoretical_xz_angle - 1.0) if theoretical_xz_angle != 0.0 else 0.0,
			100.0 * y_error, 100.0 * (speed / ideal_velocity.length() - 1.0)])
	var y_velocity: float = speed * sin(y_angle)
	var xz_velocity: float = speed * cos(y_angle)
	var x_velocity: float = xz_velocity * cos(xz_angle)
	var z_velocity: float = xz_velocity * sin(-xz_angle)
	return CourtGeometry.direction_to_world(Vector3(x_velocity, y_velocity, z_velocity), team_side)

func _signed_angle(from: Vector3, to: Vector3, up: Vector3) -> float:
	if from == to or from == up or up == to:
		return 0.001
	var cross_to: Vector3 = from.cross(to)
	var unsigned_angle: float = atan2(cross_to.length(), from.dot(to))
	var angle_sign: float = cross_to.dot(up)
	return -unsigned_angle if angle_sign < 0.0 else unsigned_angle

func _random_sign() -> int:
	return -1 if rng.randf() < 0.5 else 1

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

func _find_downwards_parabola(start_position: Vector3, end_position: Vector3) -> Variant:
	var y_distance: float = start_position.y - end_position.y
	if y_distance < 0.0:
		return null

	var xz_distance: float = Vector3(start_position.x, 0.0, start_position.z).distance_to(Vector3(end_position.x, 0.0, end_position.z))
	if xz_distance < 0.001:
		return Vector3.ZERO

	var xz_theta: float = _signed_angle(Vector3(1, 0, 0), Vector3(end_position.x - start_position.x, 0, end_position.z - start_position.z), Vector3.UP)
	var y_travel_time: float = sqrt(2.0 * y_distance / GRAVITY)
	var max_xz_travel_time: float = xz_distance / MAX_SET_SPEED

	if y_travel_time <= max_xz_travel_time:
		var horizontal_xz_velocity: float = xz_distance / y_travel_time
		return Vector3(horizontal_xz_velocity * cos(-xz_theta), 0.0, horizontal_xz_velocity * sin(-xz_theta))

	var discriminant: float = xz_distance * xz_distance + y_distance * y_distance
	if discriminant < 0.0:
		return null

	var tan_theta: float = (-y_distance + sqrt(discriminant)) / xz_distance
	var denominator: float = xz_distance * tan_theta + y_distance
	if denominator <= 1e-8:
		return null

	var velocity_squared: float = GRAVITY * xz_distance * xz_distance * (1.0 + tan_theta * tan_theta) / (2.0 * denominator)
	if velocity_squared <= 0.0:
		return null

	var speed: float = sqrt(velocity_squared)
	var cos_theta: float = 1.0 / sqrt(1.0 + tan_theta * tan_theta)
	var xz_speed: float = speed * cos_theta
	var y_speed: float = speed * tan_theta * cos_theta
	return Vector3(xz_speed * cos(-xz_theta), y_speed, xz_speed * sin(-xz_theta))

func _time_till_ball_reaches_height(position: Vector3, linear_velocity: Vector3, height: float, gravity_scale: float) -> Variant:
	var gravity: float = GRAVITY * gravity_scale
	var discriminant: float = linear_velocity.y * linear_velocity.y + 2.0 * gravity * (position.y - height)
	if discriminant < 0.0:
		return null

	var final_velocity: float = sqrt(discriminant)
	var remaining_time: float = (final_velocity + linear_velocity.y) / gravity
	if remaining_time < 0.0:
		return null
	return remaining_time

func _ball_position_at_given_height(position: Vector3, linear_velocity: Vector3, height: float, gravity_scale: float) -> Variant:
	var time_of_flight: Variant = _time_till_ball_reaches_height(position, linear_velocity, height, gravity_scale)
	if time_of_flight == null:
		return null

	var xz_position: Vector2 = Vector2(position.x, position.z)
	var xz_velocity: Vector2 = Vector2(linear_velocity.x, linear_velocity.z)
	var new_xz_position: Vector2 = xz_position + xz_velocity * float(time_of_flight)
	return Vector3(new_xz_position.x, height, new_xz_position.y)

func _time_till_ball_at_position(position: Vector3, linear_velocity: Vector3, reception_target: Vector3) -> float:
	var ball_xz_velocity: float = Vector3(linear_velocity.x, 0.0, linear_velocity.z).length()
	if ball_xz_velocity <= 0.0:
		return 0.0

	var ball_xz_distance: float = Vector3(position.x - reception_target.x, 0.0, position.z - reception_target.z).length()
	return ball_xz_distance / ball_xz_velocity
