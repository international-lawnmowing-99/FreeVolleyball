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

##
## F8.1: a court is also a value. Each match holds its own (from its `RulesProfile`,
## `RulesProfile.court()`), and the rally reads it through `RallyState.court()`. The
## constants below are the standard FIVB court: `standard()` holds them, and the static
## helpers that take no court still use them, so code that has no match keeps working.

## Distance from the net to the end line on the standard court.
const HALF_LENGTH := 9.0
## Distance from the centre line to each sideline on the standard court.
const HALF_WIDTH := 4.5
## Distance from the net to the attack (3 m) line on the standard court.
const ATTACK_LINE := 3.0
## The free zone round the court that players may use (rule 1.1: at least 3 m). The
## planner keeps every goal inside it.
const FREE_ZONE := 3.0

## This court's dimensions: from the net to the end line, from the centre line to each
## sideline, and from the net to the attack line.
var half_length: float = HALF_LENGTH
var half_width: float = HALF_WIDTH
var attack_line: float = ATTACK_LINE

static var _standard: CourtGeometry = null

func _init(_half_length: float = HALF_LENGTH, _half_width: float = HALF_WIDTH, _attack_line: float = ATTACK_LINE) -> void:
	half_length = _half_length
	half_width = _half_width
	attack_line = _attack_line

## The standard court (shared; never change it).
static func standard() -> CourtGeometry:
	if _standard == null:
		_standard = CourtGeometry.new()
	return _standard

## `court`, or the standard court when it is null (callers without a match).
static func or_standard(court: CourtGeometry) -> CourtGeometry:
	return court if court != null else standard()

func is_standard() -> bool:
	return half_length == HALF_LENGTH and half_width == HALF_WIDTH and attack_line == ATTACK_LINE

## How much shorter (positive) than the standard court each half is, and how much
## narrower each side of the centre line. Zero on the standard court, so values offset by
## them stay exactly as they were.
func length_shortfall() -> float:
	return HALF_LENGTH - half_length

func width_shortfall() -> float:
	return HALF_WIDTH - half_width

## True when a world point is on this court (lines included), widened by `margin`.
func contains(world: Vector3, margin: float = 0.0) -> bool:
	return absf(world.x) <= half_length + margin and absf(world.z) <= half_width + margin

## A world point moved, if it has to be, into the court and its free zone. A point already
## there comes back unchanged.
func keep_in_free_zone(world: Vector3) -> Vector3:
	var limit_x: float = half_length + FREE_ZONE
	var limit_z: float = half_width + FREE_ZONE
	if absf(world.x) <= limit_x and absf(world.z) <= limit_z:
		return world
	return Vector3(clampf(world.x, -limit_x, limit_x), world.y, clampf(world.z, -limit_z, limit_z))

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
