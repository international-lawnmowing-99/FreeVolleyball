class_name RotationOverlap
extends RefCounted

## Positional faults at the moment of service (rules 7.4 and 7.5, M6). Each player must
## stand in their rotation order relative to their neighbours:
## - front/back: each back-row player farther from the net than the front-row player in
##   the same column (5 behind 4, 6 behind 3, 1 behind 2);
## - left/right: in each row, the left player left of the centre and the centre left of
##   the right (4–3–2 and 5–6–1).
## Both teams are judged as the server hits the ball (7.5.1); the server is exempt (7.4.3). Positions are judged in team-relative space
## (+X away from the net, +Z the team's left), so the check is the same on both ends.
##
## A real referee judges feet; the sim has one point per player, so "overlap" means the
## points are on the wrong side of each other by more than TOLERANCE (a player's foot
## only has to be partly level).

## Metres two players may be level by before it counts as an overlap.
const TOLERANCE: float = 0.05

## Pairs (rotation positions) where the first must be closer to the net than the second.
const FRONT_BACK_PAIRS: Array = [[4, 5], [3, 6], [2, 1]]
## Pairs where the first must be left of the second (+Z is left).
const LEFT_RIGHT_PAIRS: Array = [[4, 3], [3, 2], [5, 6], [6, 1]]

## The faults in a set of team-relative positions, keyed by rotation position (1..6).
## Positions missing from the dictionary (and the exempt server's) are skipped. Each
## fault is {"rule", "positions": [a, b], "kind": "front_back" | "left_right"}.
static func faults(positions: Dictionary, exempt_position: int = 0) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for pair in FRONT_BACK_PAIRS:
		if not _both(positions, pair, exempt_position):
			continue
		var front: Vector3 = positions[pair[0]]
		var back: Vector3 = positions[pair[1]]
		if back.x < front.x - TOLERANCE:
			found.append({"rule": "7.4.1", "positions": pair.duplicate(), "kind": "front_back"})
	for pair in LEFT_RIGHT_PAIRS:
		if not _both(positions, pair, exempt_position):
			continue
		var left: Vector3 = positions[pair[0]]
		var right: Vector3 = positions[pair[1]]
		if left.z < right.z - TOLERANCE:
			found.append({"rule": "7.4.2", "positions": pair.duplicate(), "kind": "left_right"})
	return found

## Team-relative positions of a team's six as they stand for the serve: the serving
## formation for the serving team, the reception formation for the receivers.
static func serve_positions(team_match_data: TeamMatchData, team_side: float, serving: bool) -> Dictionary:
	var positions := {}
	if team_match_data == null:
		return positions
	var server: AthleteData = team_match_data.get_server() if serving else null
	for athlete in team_match_data.court_players:
		var world: Vector3 = team_match_data.get_phase_position_for_player(
			athlete, "serve_hit" if serving else "receive", team_side,
			athlete if serving and athlete == server else null, serving and athlete == server)
		positions[int(athlete.rotation_position)] = CourtGeometry.to_team_relative(world, team_side)
	return positions

## The faults of a team as it lines up for this serve (the server exempt).
static func team_faults(team_match_data: TeamMatchData, team_side: float, serving: bool) -> Array[Dictionary]:
	return faults(serve_positions(team_match_data, team_side, serving), 1 if serving else 0)

static func _both(positions: Dictionary, pair: Array, exempt_position: int) -> bool:
	return positions.has(pair[0]) and positions.has(pair[1]) \
		and int(pair[0]) != exempt_position and int(pair[1]) != exempt_position
