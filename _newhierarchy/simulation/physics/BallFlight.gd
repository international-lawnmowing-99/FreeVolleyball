class_name BallFlight
extends RefCounted

## Pure ball-flight maths for the rally sim (M2c). Static functions only: no autoloads,
## no RNG (callers perturb inputs with their injected RNG), world space throughout.
##
## A flight is a drag-free parabola under an effective gravity, `GRAVITY * gravity_scale`.
## Topspin is modelled as gravity_scale > 1 (as legacy did); a float is 1. The replay
## animates touches with the same velocity and gravity scale, so a recorded velocity
## lands where the sim says it does. Air drag is not integrated: it is represented by
## `arrival_speed()`, a calibrated speed loss over distance, which reception difficulty
## can read. Keeping the flight a parabola keeps every solve closed-form and exact.

const GRAVITY: float = 9.8
const BALL_RADIUS: float = 0.105
## Fraction of speed lost per metre travelled, so a jump serve keeps about two thirds of
## its speed over the ~16 m to the receiver.
const DRAG_LOSS_PER_METRE: float = 0.021
## The net plane (CourtGeometry: the net is x = 0).
const NET_X: float = 0.0

## Position after `time` seconds.
static func position_at(origin: Vector3, velocity: Vector3, time: float, gravity_scale: float = 1.0) -> Vector3:
	var g: float = GRAVITY * gravity_scale
	return origin + velocity * time + Vector3(0.0, -0.5 * g * time * time, 0.0)

static func velocity_at(velocity: Vector3, time: float, gravity_scale: float = 1.0) -> Vector3:
	return velocity + Vector3(0.0, -GRAVITY * gravity_scale * time, 0.0)

## Time until the ball is at `height` on the way down, or -1 if it never gets there.
static func time_to_descend_to(origin: Vector3, velocity: Vector3, height: float, gravity_scale: float = 1.0) -> float:
	var g: float = GRAVITY * gravity_scale
	var discriminant: float = velocity.y * velocity.y + 2.0 * g * (origin.y - height)
	if discriminant < 0.0:
		return -1.0
	var time: float = (velocity.y + sqrt(discriminant)) / g
	return time if time >= 0.0 else -1.0

## Time until the ball reaches the vertical plane x = plane_x, or -1 if it never does.
static func time_to_plane_x(origin: Vector3, velocity: Vector3, plane_x: float) -> float:
	if absf(velocity.x) < 1e-6:
		return -1.0
	var time: float = (plane_x - origin.x) / velocity.x
	return time if time >= 0.0 else -1.0

## Where the ball crosses the net plane: {"time", "position", "clearance"} where clearance
## is the gap between the bottom of the ball and the tape (negative: it hits the net), or
## an empty dictionary if the flight never reaches the net.
static func net_crossing(origin: Vector3, velocity: Vector3, net_height: float, gravity_scale: float = 1.0) -> Dictionary:
	var time: float = time_to_plane_x(origin, velocity, NET_X)
	if time < 0.0:
		return {}
	var position: Vector3 = position_at(origin, velocity, time, gravity_scale)
	return {
		"time": time,
		"position": position,
		"clearance": position.y - BALL_RADIUS - net_height,
	}

## True when the ball passes between the antennae (they stand on the sidelines of
## `court`; the standard court when null).
static func inside_antennae(crossing_position: Vector3, court: CourtGeometry = null) -> bool:
	return absf(crossing_position.z) + BALL_RADIUS <= CourtGeometry.or_standard(court).half_width

## True when a ball landing at this point is in on `court` (the standard court when
## null): touching the line counts.
static func lands_in(landing: Vector3, court: CourtGeometry = null) -> bool:
	return CourtGeometry.or_standard(court).contains(landing, BALL_RADIUS)

## The parabola through three points in the vertical plane of the flight: start, a point
## over the net, and the target. Fit y(s) = a·s² + b·s + c along horizontal distance s;
## then the horizontal speed is sqrt(-g / (2a)) and the initial vertical speed is b times
## that. Returns Vector3.ZERO when impossible (a >= 0: the middle point is not above the
## straight line, so no downward-curving parabola fits).
static func velocity_through(start: Vector3, middle: Vector3, target: Vector3, gravity_scale: float = 1.0) -> Vector3:
	var direction := Vector2(target.x - start.x, target.z - start.z)
	var s2: float = direction.length()
	if s2 < 1e-4:
		return Vector3.ZERO
	direction /= s2
	var s1: float = Vector2(middle.x - start.x, middle.z - start.z).dot(direction)
	if s1 <= 1e-4 or s1 >= s2 - 1e-4:
		return Vector3.ZERO
	var y0: float = start.y
	# Solve a·s1² + b·s1 = y1 - y0 and a·s2² + b·s2 = y2 - y0.
	var d1: float = middle.y - y0
	var d2: float = target.y - y0
	var a: float = (d2 / s2 - d1 / s1) / (s2 - s1)
	var b: float = d1 / s1 - a * s1
	if a >= 0.0:
		return Vector3.ZERO
	var horizontal_speed: float = sqrt(-GRAVITY * gravity_scale / (2.0 * a))
	return Vector3(direction.x * horizontal_speed, b * horizontal_speed, direction.y * horizontal_speed)

## The launch velocity at a given speed that reaches the target: the low (flat) or high
## (lofted) solution. Returns Vector3.ZERO if the speed is too low to get there.
static func velocity_for_speed(start: Vector3, target: Vector3, speed: float, high: bool, gravity_scale: float = 1.0) -> Vector3:
	var g: float = GRAVITY * gravity_scale
	var flat := Vector2(target.x - start.x, target.z - start.z)
	var distance: float = flat.length()
	var rise: float = target.y - start.y
	if distance < 1e-4:
		return Vector3.ZERO
	var speed_squared: float = speed * speed
	var discriminant: float = speed_squared * speed_squared - g * (g * distance * distance + 2.0 * rise * speed_squared)
	if discriminant < 0.0:
		return Vector3.ZERO
	var root: float = sqrt(discriminant)
	var tangent: float = (speed_squared + root) / (g * distance) if high else (speed_squared - root) / (g * distance)
	var angle: float = atan(tangent)
	flat /= distance
	var horizontal: float = speed * cos(angle)
	return Vector3(flat.x * horizontal, speed * sin(angle), flat.y * horizontal)

## The slowest speed that reaches the target at all (at the optimal angle).
static func minimum_speed(start: Vector3, target: Vector3, gravity_scale: float = 1.0) -> float:
	var g: float = GRAVITY * gravity_scale
	var distance: float = Vector2(target.x - start.x, target.z - start.z).length()
	var rise: float = target.y - start.y
	return sqrt(g * (rise + sqrt(rise * rise + distance * distance)))

## The launch velocity that reaches the target in exactly `time` seconds.
static func velocity_for_time(start: Vector3, target: Vector3, time: float, gravity_scale: float = 1.0) -> Vector3:
	var t: float = maxf(time, 0.01)
	var velocity: Vector3 = (target - start) / t
	velocity.y += 0.5 * GRAVITY * gravity_scale * t
	return velocity

## The same velocity turned and scaled: `elevation` and `azimuth` in radians (azimuth
## about the vertical axis), `speed_scale` multiplies the speed. Used for execution error.
static func perturbed(velocity: Vector3, elevation: float, azimuth: float, speed_scale: float) -> Vector3:
	var flat := Vector2(velocity.x, velocity.z)
	var horizontal: float = flat.length()
	var speed: float = velocity.length() * speed_scale
	var angle: float = atan2(velocity.y, horizontal) + elevation
	var heading: float = atan2(flat.y, flat.x) + azimuth
	var new_horizontal: float = speed * cos(angle)
	return Vector3(cos(heading) * new_horizontal, speed * sin(angle), sin(heading) * new_horizontal)

## A ball already over the net (after a net cord, say): where it can be played (at
## contact_height on the way down) and where it lands. Same keys as judge(), no fault.
static func follow(origin: Vector3, velocity: Vector3, gravity_scale: float, contact_height: float,
		court: CourtGeometry = null) -> Dictionary:
	var landing_time: float = time_to_descend_to(origin, velocity, 0.0, gravity_scale)
	var landing: Vector3 = position_at(origin, velocity, maxf(landing_time, 0.0), gravity_scale)
	var result: Dictionary = _landing_summary(landing, landing_time, court)
	var contact_time: float = time_to_descend_to(origin, velocity, contact_height, gravity_scale)
	if contact_time > 0.0:
		result["end"] = position_at(origin, velocity, contact_time, gravity_scale)
		result["end_time"] = contact_time
	return result

static func _landing_summary(landing: Vector3, landing_time: float, court: CourtGeometry = null) -> Dictionary:
	var lands_inside: bool = lands_in(landing, court)
	return {
		"landing": landing,
		"landing_time": maxf(landing_time, 0.0),
		"lands_in": lands_inside,
		"out_kind": "" if lands_inside else ("long" if absf(landing.x) > CourtGeometry.or_standard(court).half_length else "wide"),
		"fault": "",
		"end": landing,
		"end_time": maxf(landing_time, 0.0),
	}

## Speed on arrival after `distance` metres of drag.
static func arrival_speed(launch_speed: float, distance: float) -> float:
	return launch_speed * maxf(1.0 - DRAG_LOSS_PER_METRE * distance, 0.3)

## Follows a launch sent over the net and judges it. "fault" is a rule broken at the net,
## at the moment it happens: "net" (it doesn't get over) or "antenna" (it crosses outside
## the crossing space). Anything else is still in play, however it will land: "lands_in"
## says whether it would come down inside the court if nobody touches it, and "out_kind"
## is "long" or "wide" when it wouldn't. Landing out is only a fault once the ball lands,
## because until then the other team may play it. "end" is where the record leaves the
## ball: where a player would play it (at contact_height on the way down) for a ball over
## the net, otherwise where the fault happens.
static func judge(origin: Vector3, velocity: Vector3, gravity_scale: float, net_height: float, contact_height: float,
		court: CourtGeometry = null) -> Dictionary:
	var landing_time: float = time_to_descend_to(origin, velocity, 0.0, gravity_scale)
	var landing: Vector3 = position_at(origin, velocity, maxf(landing_time, 0.0), gravity_scale)
	var crossing: Dictionary = net_crossing(origin, velocity, net_height, gravity_scale)
	var result: Dictionary = _landing_summary(landing, landing_time, court)
	if crossing.is_empty() or (landing_time >= 0.0 and float(crossing["time"]) > landing_time):
		result["fault"] = "net"
		return result
	result["net_clearance"] = float(crossing["clearance"])
	if float(crossing["clearance"]) < 0.0:
		result["fault"] = "net"
		result["end"] = crossing["position"]
		result["end_time"] = float(crossing["time"])
		return result
	if not inside_antennae(crossing["position"], court):
		result["fault"] = "antenna"
		result["end"] = crossing["position"]
		result["end_time"] = float(crossing["time"])
		return result
	var contact_time: float = time_to_descend_to(origin, velocity, contact_height, gravity_scale)
	if contact_time > float(crossing["time"]):
		result["end"] = position_at(origin, velocity, contact_time, gravity_scale)
		result["end_time"] = contact_time
	return result

## The legacy serve solver (`Maths.CalculateBallOverNetVelocity`), kept as a function by
## decision 18 although `velocity_through()` supersedes it. It finds the
## parabola through the start, a point over the net at `height_over_net` and the target
## (on the ground), working backwards from the target: `theta` is the angle the ball
## arrives at, from fitting y = A·s + B·s² through the target (s = 0), the net point and
## the start. The net point is placed where the straight start-target line crosses x = 0,
## so start and target must be on opposite sides. Returns Vector3.ZERO when no
## downward-curving parabola fits (legacy printed a message instead). Two changes from
## legacy, neither affecting the result: the horizontal direction is the normalised
## start-target vector rather than a signed angle, and there is no autoload or print.
static func legacy_velocity_over_net(start: Vector3, target: Vector3, height_over_net: float, gravity_scale: float = 1.0) -> Vector3:
	var g: float = GRAVITY * gravity_scale
	var across: float = absf(start.x) + absf(target.x)
	if across < 1e-4:
		return Vector3.ZERO
	var distance_factor: float = absf(start.x) / across
	var net_pass: Vector3 = start + (target - start) * distance_factor
	net_pass.y = height_over_net
	var to_target: float = Vector2(start.x - target.x, start.z - target.z).length()
	var to_net: float = Vector2(target.x - net_pass.x, target.z - net_pass.z).length()
	if to_target < 1e-4 or to_net < 1e-4 or to_net >= to_target:
		return Vector3.ZERO
	var theta: float = atan((net_pass.y * to_target * to_target - start.y * to_net * to_net) / (to_net * to_target * to_target - to_target * to_net * to_net))
	var discriminant: float = g * to_net * to_target * (to_target - to_net) * (1.0 + tan(theta) * tan(theta)) / (2.0 * (to_target * net_pass.y - to_net * start.y))
	if discriminant < 0.0:
		return Vector3.ZERO
	var speed: float = sqrt(discriminant)
	var horizontal_speed: float = cos(theta) * speed
	var time: float = to_target / horizontal_speed
	var vertical_speed: float = -(sin(theta) * speed - g * time)
	var direction := Vector2(target.x - start.x, target.z - start.z).normalized()
	return Vector3(direction.x * horizontal_speed, vertical_speed, direction.y * horizontal_speed)
