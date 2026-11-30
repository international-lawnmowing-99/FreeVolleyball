extends RefCounted
class_name CourtGeometry

## The one place for court dimensions and for converting between world and
## team-relative coordinates.
##
## World space: the net is the plane x = 0, y is up, z runs across the court.
## A team's side is -1.0 or +1.0 (RallyState.court_side_for).
##
## Team-relative space: +x is distance from the net into the team's own half,
## and +z is the team's LEFT as its players face the net (position 4 is +z,
## position 2 is -z). Converting is a 180-degree rotation about the vertical
## axis through the centre of the net, so both x and z flip with the side.
## Never flip only one of them: that would swap a team's left and right when
## it changes ends.

## Distance from the net to the end line.
const HALF_LENGTH := 4.5
## Distance from the centre line to each sideline.
const HALF_WIDTH := 4.5
## Distance from the net to the attack (3 m) line, scaled with HALF_LENGTH.
const ATTACK_LINE := HALF_LENGTH / 3.0

static func to_world(team_relative: Vector3, team_side: float) -> Vector3:
	return Vector3(team_relative.x * team_side, team_relative.y, team_relative.z * team_side)

static func to_team_relative(world: Vector3, team_side: float) -> Vector3:
	# The rotation is its own inverse because team_side is +-1.
	return Vector3(world.x * team_side, world.y, world.z * team_side)

## Converts a direction or velocity (same rotation as positions).
static func direction_to_world(team_relative: Vector3, team_side: float) -> Vector3:
	return to_world(team_relative, team_side)

static func is_on_side(world: Vector3, team_side: float) -> bool:
	return world.x * team_side >= 0.0

static func is_in_court(world: Vector3, margin: float = 0.0) -> bool:
	return absf(world.x) <= HALF_LENGTH + margin and absf(world.z) <= HALF_WIDTH + margin
