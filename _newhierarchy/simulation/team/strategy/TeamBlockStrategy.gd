extends RefCounted
class_name TeamBlockStrategy

## Defending against an attack: where front-row players start their block, where the
## back row defends, and who blocks when no planned blocker can reach the attack.
##
## The defensive positioning plan itself (who blocks which lane, where the back row
## digs) is built by `SetPlayAnalysis`; this module maps a player onto it. Who blocks,
## in which lane, and where each player digs come from their resolved role in the
## defence phase (M5g): `block_lane`, `block_can_shift_to`, `drop_off_net` and
## `defensive_slot`. The spot tables are keyed by court position and read through
## `PlayerRoleDefinition.position_for_lane`, so a player switched to a lane uses that
## lane's spot.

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

## Where a front-row player who doesn't block digs, when their role drops them off the
## net: this far from the net, in line with their own lane's block spot.
const DROP_OFF_DEPTH := 3.5

## Each rotation slot's base defensive spot, used where nothing more specific applies.
const DEFENSIVE_HOME_BY_ROTATION := {
	1: Vector3(7.3, 0.0, -2.55),
	2: Vector3(0.9, 0.0, -2.65),
	3: Vector3(0.7, 0.0, 0.0),
	4: Vector3(0.9, 0.0, 2.65),
	5: Vector3(7.1, 0.0, 2.55),
	6: Vector3(7.5, 0.0, 0.0)
}

## P2: the default for a plan with no blockers or back court, shared rather than a new
## empty array at every question (the planner asks for every player at most contacts).
const NO_PLANS: Array = []

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Fallback when no planned blocker can reach the attack: a front-row blocker whose role
## moves them to help in other lanes (the middle), else the front-row blocker in the
## centre, then the right and left sides. Back-row players and liberos may not block, so
## there may be nobody.
func choose_blocker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteData:
	var blockers: Array[AthleteData] = []
	for player in team_strategy.players_for(team_match_data):
		if blocks(player, team_match_data):
			blockers.append(player)
	for player in blockers:
		if shifts(player, team_match_data):
			return player
	for rotation_position in FALLBACK_BLOCK_ORDER:
		for player in blockers:
			if int(player.rotation_position) == rotation_position:
				return player
	return null

## Whether the player blocks: front row, with a resolved block lane (the rules filter
## clears it for the back row and liberos).
static func blocks(athlete: AthleteData, team_match_data: TeamMatchData = null) -> bool:
	return int(_defence(athlete, team_match_data).block_lane) != PlayerRoleDefinition.Lane.NONE

## Whether the player's role moves them to help block in other lanes (the middle's pull).
static func shifts(athlete: AthleteData, team_match_data: TeamMatchData = null) -> bool:
	return blocks(athlete, team_match_data) and not (_defence(athlete, team_match_data).block_can_shift_to as Array).is_empty()

## A player's spot in the defensive positioning plan from `SetPlayAnalysis`: their
## block start if they block, their dig spot if they defend the back court, and their
## role's defence-phase spot if the plan doesn't mention them.
func defensive_plan_local_target(athlete: AthleteData, team_side: float, positioning_plan: Dictionary, team_match_data: TeamMatchData = null) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	for blocker_plan_variant in positioning_plan.get("blockers", NO_PLANS):
		var blocker_plan: Dictionary = blocker_plan_variant
		if blocker_plan.get("athlete") == athlete:
			if blocker_plan.has("start_position"):
				return CourtGeometry.to_team_relative(blocker_plan["start_position"], team_side)
			return block_start_local(athlete, team_match_data)
	for backcourt_plan_variant in positioning_plan.get("backcourt", NO_PLANS):
		var backcourt_plan: Dictionary = backcourt_plan_variant
		if backcourt_plan.get("athlete") == athlete:
			if backcourt_plan.has("target_position"):
				return CourtGeometry.to_team_relative(backcourt_plan["target_position"], team_side)
			return backcourt_defence_local(athlete, team_match_data)
	return block_phase_local(athlete, team_match_data)

## Where a player goes when the other team is about to attack: a blocker to their block
## start; a front-row non-blocker to a dig spot off the net if their role drops off,
## else to their block spot (they stay at the net without jumping); the back row to
## their dig spot.
func block_phase_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var defence := _defence(athlete, team_match_data)
	if not defence.is_front_row:
		return backcourt_defence_local(athlete, team_match_data)
	if int(defence.block_lane) == PlayerRoleDefinition.Lane.NONE and bool(defence.drop_off_net):
		var own := _block_spot(PlayerRoleDefinition.lane_for_position(int(defence.physical_position)), athlete)
		return Vector3(DROP_OFF_DEPTH, 0.0, own.z)
	return block_start_local(athlete, team_match_data)

## The block start at the net for the player's block lane (their own lane if they don't
## block). Back-row players have no block start; they get their defensive home.
func block_start_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var defence := _defence(athlete, team_match_data)
	if not defence.is_front_row:
		return defensive_home_local(athlete)
	var lane := int(defence.block_lane)
	if lane == PlayerRoleDefinition.Lane.NONE:
		lane = PlayerRoleDefinition.lane_for_position(int(defence.physical_position))
	return _block_spot(lane, athlete)

## The back-court dig spot for the player's defensive slot. Front-row players, and
## players with no defensive slot, use their defensive home.
func backcourt_defence_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	# P2: kept with the role behaviours it follows from (TeamMatchData.kept_answer).
	var kept: Variant = team_match_data.kept_answer(athlete, TeamMatchData.KeptAnswer.BACKCOURT_DEFENCE) \
		if team_match_data != null else null
	if kept != null:
		return kept
	var spot := _backcourt_defence_now(athlete, team_match_data)
	if team_match_data != null:
		team_match_data.keep_answer(athlete, TeamMatchData.KeptAnswer.BACKCOURT_DEFENCE, spot)
	return spot

func _backcourt_defence_now(athlete: AthleteData, team_match_data: TeamMatchData) -> Vector3:
	var defence := _defence(athlete, team_match_data)
	var slot := int(defence.defensive_slot)
	if defence.is_front_row or slot == PlayerRoleDefinition.DefensiveSlot.NONE:
		return defensive_home_local(athlete)
	return BACKCOURT_DEFENCE_BY_ROTATION.get(PlayerRoleDefinition.position_for_lane(false, slot), defensive_home_local(athlete))

## The spot of the player's own court position when nothing more specific applies.
func defensive_home_local(athlete: AthleteData) -> Vector3:
	return DEFENSIVE_HOME_BY_ROTATION.get(int(clamp(athlete.rotation_position, 1, 6)), Vector3(6.4, 0.0, 0.0))

func _block_spot(lane: int, athlete: AthleteData) -> Vector3:
	match PlayerRoleDefinition.position_for_lane(true, lane):
		4:
			return BLOCK_START_BY_ROLE["left_front"]
		3:
			return BLOCK_START_BY_ROLE["middle_front"]
		2:
			return BLOCK_START_BY_ROLE["right_front"]
	return defensive_home_local(athlete)

static func _defence(athlete: AthleteData, team_match_data: TeamMatchData) -> Dictionary:
	return RoleResolver.behaviours_for(team_match_data, athlete, PlayerRoleException.Phase.DEFENCE)
