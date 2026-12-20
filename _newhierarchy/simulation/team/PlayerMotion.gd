class_name PlayerMotion
extends RefCounted

## Where a player's plans have them at any time (M15): an ordered list of pieces (a run, a
## slide to a stop, a jump), each starting where the one before has the player. A new plan
## keeps the pieces up to the moment it takes over and adds its own, so a plan can't begin
## anywhere but where the player is: that is what keeps the replay free of jumps from spot to
## spot. Before the first piece and after the last the player stands still.
##
## Pieces never change once made, so motions and their copies share them.

enum Kind { MOVE, BRAKE, JUMP }

class Piece extends RefCounted:
	var kind: int
	var start: float
	## When the player is at `to` (a move's arrival, a jump's landing, the end of a slide).
	var end: float
	var from: Vector3
	var to: Vector3
	## MOVE: metres to cover, the corner to run round on the way (a post) with the metres to
	## it, the speed already carried in this direction, and the footwork.
	var distance: float
	var corner: Vector3
	var to_corner: float = -1.0
	var carried: float = -1.0
	var shuffles: bool
	var athlete: AthleteData
	## BRAKE: the velocity they start the slide with, and the braking on it.
	var velocity: Vector3
	var braking: Vector3
	## JUMP: the top of it (feet's floor position), when, and how high.
	var apex: Vector3
	var apex_time: float
	var height: float

	func at(time: float) -> Vector3:
		if time >= end:
			return to
		if time <= start:
			return from
		match kind:
			Kind.BRAKE:
				var elapsed: float = time - start
				var slid: Vector3 = from + velocity * elapsed + braking * (0.5 * elapsed * elapsed)
				# A slide that would cross the net or leave the free zone stops at its edge.
				return Vector3(_between(slid.x, from.x, to.x), 0.0, _between(slid.z, from.z, to.z))
			Kind.JUMP:
				var spot: Vector3
				if time <= apex_time:
					spot = from.lerp(apex, (time - start) / maxf(apex_time - start, 0.0001))
				else:
					spot = apex.lerp(to, (time - apex_time) / maxf(end - apex_time, 0.0001))
				var off_apex: float = time - apex_time
				spot.y = maxf(height - 0.5 * BallFlight.GRAVITY * off_apex * off_apex, 0.0)
				return spot
		var covered: float = MovementModel.carried_after(athlete, carried, distance, time - start) if carried >= 0.0 \
			else MovementModel.covered_with(athlete, distance, time - start, shuffles)
		if to_corner >= 0.0:
			return from.move_toward(corner, covered) if covered <= to_corner else corner.move_toward(to, covered - to_corner)
		return from.move_toward(to, covered)

	## Ground velocity at `time` (from just before it: what the player is doing as it comes).
	func velocity_at(time: float) -> Vector3:
		if time <= start or time > end or (time >= end and kind != Kind.JUMP):
			return Vector3.ZERO
		var before: float = maxf(time - 0.02, start)
		var moved: Vector3 = at(time) - at(before)
		return Vector3(moved.x, 0.0, moved.z) / (time - before)

	static func _between(value: float, a: float, b: float) -> float:
		return clampf(value, minf(a, b), maxf(a, b))

## Where they stand if there are no pieces.
var origin: Vector3
var pieces: Array[Piece] = []

static func standing(at_point: Vector3) -> PlayerMotion:
	var motion := PlayerMotion.new()
	motion.origin = Vector3(at_point.x, 0.0, at_point.z)
	return motion

func at(time: float) -> Vector3:
	var index: int = pieces.size() - 1
	while index >= 0:
		var piece: Piece = pieces[index]
		if time >= piece.start:
			return piece.at(time)
		index -= 1
	return pieces[0].from if not pieces.is_empty() else origin

func velocity_at(time: float) -> Vector3:
	var index: int = pieces.size() - 1
	while index >= 0:
		var piece: Piece = pieces[index]
		if time > piece.start:
			return piece.velocity_at(time)
		index -= 1
	return Vector3.ZERO

## When nothing more happens: they stand from then on.
func end_time() -> float:
	return pieces.back().end if not pieces.is_empty() else -INF

## The jump in the air at `time`, or taken off for by `by`, that hasn't landed; null if none.
func jump_under_way(time: float, by: float = -INF) -> Piece:
	for piece in pieces:
		if piece.kind == Kind.JUMP and piece.end > time and piece.start <= maxf(time, by):
			return piece
	return null

## The last jump, or null.
func last_jump() -> Piece:
	var index: int = pieces.size() - 1
	while index >= 0:
		if pieces[index].kind == Kind.JUMP:
			return pieces[index]
		index -= 1
	return null

## This motion up to `until`, without pieces that ended before `since` (nobody asks about
## them again, so a long rally doesn't carry every plan it ever made).
func until(until_time: float, since: float) -> PlayerMotion:
	var kept := PlayerMotion.new()
	kept.origin = origin
	for index in range(pieces.size()):
		var piece: Piece = pieces[index]
		if piece.start >= until_time:
			break
		if index + 1 < pieces.size() and pieces[index + 1].start <= since:
			continue
		kept.pieces.append(piece)
	if kept.pieces.is_empty():
		kept.origin = at(until_time)
	return kept

func add_move(athlete: AthleteData, from: Vector3, to: Vector3, start: float, carried: float = -1.0) -> Piece:
	var piece := Piece.new()
	piece.kind = Kind.MOVE
	piece.athlete = athlete
	piece.start = start
	piece.from = from
	piece.to = to
	piece.distance = from.distance_to(to)
	if carried >= 0.0:
		piece.carried = carried
		piece.end = start + MovementModel.carried_time(athlete, carried, piece.distance)
	else:
		piece.shuffles = MovementModel.footwork(athlete, piece.distance) == "shuffle"
		piece.end = start + MovementModel.cover_time(athlete, piece.distance)
	pieces.append(piece)
	return piece

## A run from standing round `corner` (the net post).
func add_move_round(athlete: AthleteData, from: Vector3, corner: Vector3, to: Vector3, start: float) -> Piece:
	var piece := add_move(athlete, from, to, start)
	piece.corner = corner
	piece.to_corner = from.distance_to(corner)
	piece.distance = piece.to_corner + corner.distance_to(to)
	piece.shuffles = MovementModel.footwork(athlete, piece.distance) == "shuffle"
	piece.end = start + MovementModel.cover_time(athlete, piece.distance)
	return piece

func add_brake(from: Vector3, velocity: Vector3, stop_at: Vector3, start: float) -> Piece:
	var piece := Piece.new()
	piece.kind = Kind.BRAKE
	piece.start = start
	piece.from = from
	piece.to = stop_at
	piece.velocity = velocity
	var speed: float = velocity.length()
	piece.braking = -velocity / speed * MovementModel.ACCELERATION
	piece.end = start + MovementModel.braking_time(speed)
	pieces.append(piece)
	return piece

## A jump `height` high at its top, over `apex` at `apex_time`.
func add_jump(from: Vector3, apex: Vector3, landing: Vector3, apex_time: float, height: float) -> Piece:
	var piece := Piece.new()
	piece.kind = Kind.JUMP
	piece.height = height
	piece.apex_time = apex_time
	var rise: float = SpikeJump.time_to_apex(height)
	piece.start = apex_time - rise
	piece.end = apex_time + rise
	piece.from = Vector3(from.x, 0.0, from.z)
	piece.apex = Vector3(apex.x, 0.0, apex.z)
	piece.to = Vector3(landing.x, 0.0, landing.z)
	pieces.append(piece)
	return piece

## Waypoints [time, x, y, z] from `from_time` to `to_time` for the replay: every `step`, closer
## together in the air, and at the moments a piece begins or ends (so a take-off, a landing and
## a stop are where they happen).
func waypoints(from_time: float, to_time: float, step: float) -> Array:
	var path: Array = []
	if to_time <= from_time:
		return path
	var times: Array[float] = [from_time, to_time]
	var time: float = from_time + step
	while time < to_time:
		times.append(time)
		time += step
	for piece in pieces:
		for moment in [piece.start, piece.end]:
			if moment > from_time and moment < to_time:
				times.append(moment)
		if piece.kind == Kind.JUMP:
			for i in range(1, 8):
				var moment: float = lerpf(piece.start, piece.end, i / 8.0)
				if moment > from_time and moment < to_time:
					times.append(moment)
	times.sort()
	var last: float = -INF
	for moment in times:
		if moment - last < 0.0001:
			continue
		var point: Vector3 = at(moment)
		path.append([moment, point.x, point.y, point.z])
		last = moment
	return path
