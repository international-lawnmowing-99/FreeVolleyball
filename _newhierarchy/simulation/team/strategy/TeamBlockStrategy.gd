extends RefCounted
class_name TeamBlockStrategy

## Defending against an attack: where front-row players start their block, where the
## back row defends, and who blocks when no planned blocker can reach the attack.
##
## The defensive positioning plan itself (who blocks which lane, where the back row
## digs) is built by `SetPlayAnalysis`; this module maps a player onto it. M5g replaces
## the rotation-position tables with `Block` and `Defend` behaviours.

## Front-row rotation positions tried, in order, when no planned blocker is available.
const FALLBACK_BLOCK_ORDER: Array[int] = [3, 2, 4]

## Team-relative block start spots at the net, by the blocker's front-row slot.
const BLOCK_START_BY_ROLE := {
	"left_front": Vector3(0.44, 0.0, 2.7),
	"middle_front": Vector3(0.36, 0.0, 0.0),
	"right_front": Vector3(0.44, 0.0, -2.7)
}

## Back-court digging spots when the other team attacks. Position 6 plays deep.
const BACKCOURT_DEFENCE_BY_ROTATION := {
	1: Vector3(6.4, 0.0, -2.5),
	5: Vector3(6.3, 0.0, 2.5),
	6: Vector3(7.3, 0.0, 0.0)
}

## Each rotation slot's base defensive spot, used where nothing more specific applies.
const DEFENSIVE_HOME_BY_ROTATION := {
	1: Vector3(7.3, 0.0, -2.55),
	2: Vector3(0.9, 0.0, -2.65),
	3: Vector3(0.7, 0.0, 0.0),
	4: Vector3(0.9, 0.0, 2.65),
	5: Vector3(7.1, 0.0, 2.55),
	6: Vector3(7.5, 0.0, 0.0)
}

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Fallback when no planned blocker can reach the attack: the front-row middle, who
## moves to every attack, else the front-row player in the centre, then the right and
## left sides. Back-row players and liberos may not block, so there may be nobody.
func choose_blocker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var front_row: Array[AthleteStats] = []
	for player in team_strategy.players_for(team_match_data):
		if CourtCoordinateSystem.is_front_court(player.rotationPosition) and player.role != SimEnums.Role.Libero:
			front_row.append(player)
	for player in front_row:
		if player.role == SimEnums.Role.Middle:
			return player
	for rotation_position in FALLBACK_BLOCK_ORDER:
		for player in front_row:
			if int(player.rotationPosition) == rotation_position:
				return player
	return null

## A player's spot in the defensive positioning plan from `SetPlayAnalysis`: their
## block start if they block, their dig spot if they defend the back court, and the
## rotation defaults if the plan doesn't mention them.
func defensive_plan_local_target(athlete: AthleteStats, team_side: float, positioning_plan: Dictionary) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	for blocker_plan_variant in positioning_plan.get("blockers", []):
		var blocker_plan: Dictionary = blocker_plan_variant
		if blocker_plan.get("athlete") == athlete:
			if blocker_plan.has("start_position"):
				return CourtGeometry.to_team_relative(blocker_plan["start_position"], team_side)
			return block_start_local(athlete)
	for backcourt_plan_variant in positioning_plan.get("backcourt", []):
		var backcourt_plan: Dictionary = backcourt_plan_variant
		if backcourt_plan.get("athlete") == athlete:
			if backcourt_plan.has("target_position"):
				return CourtGeometry.to_team_relative(backcourt_plan["target_position"], team_side)
			return backcourt_defence_local(athlete)
	return block_phase_local(athlete)

## Where a player goes when the other team is about to attack: the block start in the
## front row, the dig spot in the back row.
func block_phase_local(athlete: AthleteStats) -> Vector3:
	if CourtCoordinateSystem.is_front_court(athlete.rotationPosition):
		return block_start_local(athlete)
	return backcourt_defence_local(athlete)

func block_start_local(athlete: AthleteStats) -> Vector3:
	match int(clamp(athlete.rotationPosition, 1, 6)):
		4:
			return BLOCK_START_BY_ROLE["left_front"]
		3:
			return BLOCK_START_BY_ROLE["middle_front"]
		2:
			return BLOCK_START_BY_ROLE["right_front"]
		_:
			return defensive_home_local(athlete)

func backcourt_defence_local(athlete: AthleteStats) -> Vector3:
	return BACKCOURT_DEFENCE_BY_ROTATION.get(int(clamp(athlete.rotationPosition, 1, 6)), defensive_home_local(athlete))

func defensive_home_local(athlete: AthleteStats) -> Vector3:
	return DEFENSIVE_HOME_BY_ROTATION.get(int(clamp(athlete.rotationPosition, 1, 6)), Vector3(6.4, 0.0, 0.0))
