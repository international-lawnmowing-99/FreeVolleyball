class_name Screening
extends RefCounted

## Screening (rule 12.5, M6c). The serving team must not hide the server's hit, or the
## ball's flight up to the net, from the receivers. A screen is two or more serving-team
## players standing grouped across the receivers' sight lines. If a receiver can see
## either the hit or any part of the flight before the net, there is no screen for them
## (12.5.2). A screened serve that passes over the screen is a serve fault: point and
## service to the receiving team (12.6.2.3).
##
## Geometry, in world space: each receiver looks from eye height to the contact point and
## to points sampled along the flight. Points of the flight just before the net can never
## be hidden by players standing behind them, so "the flight up to the net" is read as
## the flight until the ball has passed over the screen (the referees' reading of 12.5:
## the receivers must be able to follow the ball from the hit). A serving player blocks
## a sight line when, seen from above, the line passes within BODY_HALF_WIDTH of them
## and the line is below the top of their head there. Hands stay down (12.5.3: the sim
## never raises them), so a screen needs players close to the line and tall enough
## relative to it; with a serve struck above head height that is rare, which matches the
## rule's emphasis on arm waving and jumping, neither of which the sim does.

const BODY_HALF_WIDTH: float = 0.3
## Eye height as a share of standing height.
const EYE_HEIGHT_FACTOR: float = 0.93
## Players this close to each other (seen from above) stand grouped.
const GROUP_DISTANCE: float = 1.2
## The serve passes over the screen when its path, seen from above, comes this close to
## a screening player.
const OVER_SCREEN_DISTANCE: float = 1.0
## Points sampled along the flight from the hit to the net plane.
const FLIGHT_SAMPLES: int = 10
## Height used for a player with no recorded height.
const DEFAULT_HEIGHT: float = 1.9

## Whether this serve is screened. `screeners` and `receivers` are arrays of
## {"athlete": AthleteStats, "position": Vector3 (world, on the floor)}; the server is
## not among the screeners. Returns {"screened": bool, "receivers": [athlete keys
## screened], "screeners": [athlete keys in the screen]}.
static func check(contact: Vector3, velocity: Vector3, gravity_scale: float,
		screeners: Array, receivers: Array) -> Dictionary:
	var result := {"screened": false, "receivers": [], "screeners": []}
	var targets := sight_targets(contact, velocity, gravity_scale)
	var screen_keys := {}
	for receiver in receivers:
		var athlete: AthleteStats = receiver["athlete"]
		var eye: Vector3 = receiver["position"]
		eye.y = _height(athlete) * EYE_HEIGHT_FACTOR
		var blockers := _screen_for(eye, targets, screeners)
		if blockers.is_empty() or not _grouped(blockers):
			continue
		if not _passes_over(contact, targets, blockers):
			continue
		result["receivers"].append(MatchStatsRecorder.athlete_key(athlete))
		for blocker in blockers:
			screen_keys[MatchStatsRecorder.athlete_key(blocker["athlete"])] = true
	result["screened"] = not result["receivers"].is_empty()
	result["screeners"] = screen_keys.keys()
	return result

## The contact point and points along the flight up to the net plane (x = 0).
static func sight_targets(contact: Vector3, velocity: Vector3, gravity_scale: float) -> Array[Vector3]:
	var targets: Array[Vector3] = [contact]
	var to_net: float = BallFlight.time_to_plane_x(contact, velocity, BallFlight.NET_X)
	if to_net <= 0.0 or is_inf(to_net) or is_nan(to_net):
		return targets
	for i in range(1, FLIGHT_SAMPLES + 1):
		targets.append(BallFlight.position_at(contact, velocity, to_net * float(i) / float(FLIGHT_SAMPLES), gravity_scale))
	return targets

## The players who hide the hit from `eye` and, between them, every point of the flight
## until the ball is over them; [] if the receiver can see the hit or the ball before it
## passes over.
static func _screen_for(eye: Vector3, targets: Array[Vector3], screeners: Array) -> Array:
	var involved: Array = []
	for screener in screeners:
		if _blocks(eye, targets[0], screener):
			involved.append(screener)
	if involved.is_empty():
		return []
	# The ball is over the screen once it is nearer the net than any screening player.
	var screen_front: float = INF
	for screener in involved:
		screen_front = minf(screen_front, absf(float(screener["position"].x)))
	for i in range(1, targets.size()):
		var target: Vector3 = targets[i]
		if absf(target.x) < screen_front:
			break
		var hidden := false
		for screener in screeners:
			if _blocks(eye, target, screener):
				hidden = true
				if not involved.has(screener):
					involved.append(screener)
		if not hidden:
			return []
	return involved

## Whether `screener` stands across the line from `eye` to `target`.
static func _blocks(eye: Vector3, target: Vector3, screener: Dictionary) -> bool:
	var spot: Vector3 = screener["position"]
	var a := Vector2(eye.x, eye.z)
	var b := Vector2(target.x, target.z)
	var p := Vector2(spot.x, spot.z)
	var ab := b - a
	var length_squared := ab.length_squared()
	if length_squared < 0.0001:
		return false
	var t := clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
	if t <= 0.0 or t >= 1.0:
		return false
	if (a + ab * t).distance_to(p) > BODY_HALF_WIDTH:
		return false
	var line_height: float = lerpf(eye.y, target.y, t)
	return line_height < _height(screener["athlete"])

## Two or more of the players stand grouped: each within GROUP_DISTANCE of another.
static func _grouped(blockers: Array) -> bool:
	if blockers.size() < 2:
		return false
	for i in range(blockers.size()):
		var near := false
		for j in range(blockers.size()):
			if i != j and _floor_distance(blockers[i]["position"], blockers[j]["position"]) <= GROUP_DISTANCE:
				near = true
				break
		if not near:
			return false
	return true

static func _passes_over(contact: Vector3, targets: Array[Vector3], blockers: Array) -> bool:
	for blocker in blockers:
		var spot: Vector3 = blocker["position"]
		var previous := contact
		for target in targets:
			if _segment_distance(Vector2(previous.x, previous.z), Vector2(target.x, target.z), Vector2(spot.x, spot.z)) <= OVER_SCREEN_DISTANCE:
				return true
			previous = target
	return false

static func _segment_distance(a: Vector2, b: Vector2, p: Vector2) -> float:
	var ab := b - a
	if ab.length_squared() < 0.0001:
		return a.distance_to(p)
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (a + ab * t).distance_to(p)

static func _floor_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))

static func _height(athlete: AthleteStats) -> float:
	return float(athlete.height) if athlete != null and athlete.height > 0.0 else DEFAULT_HEIGHT

## The serving team's players (not the server) and the receivers, where they stand as
## the serve is hit, in the form check() takes.
static func line_up(serving: TeamMatchData, serving_side: float, receiving: TeamMatchData, receiving_side: float) -> Dictionary:
	var screeners: Array = []
	var server := serving.get_server()
	for athlete in serving.court_players:
		if athlete == server:
			continue
		screeners.append({"athlete": athlete,
			"position": serving.get_phase_position_for_player(athlete, "serve_hit", serving_side)})
	var receivers: Array = []
	for athlete in receiving.court_players:
		receivers.append({"athlete": athlete,
			"position": receiving.get_phase_position_for_player(athlete, "receive", receiving_side)})
	return {"screeners": screeners, "receivers": receivers}
