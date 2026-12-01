extends RefCounted
class_name TeamAttackStrategy

## Attacking: where each player waits to attack and contacts the ball, the run-up and
## its timing, cover behind the hitter, and the setter's bail-out when the set analysis
## finds no option.
##
## Positions are team-relative (see AGENTS.md). M5f replaces the role buckets with
## `AttackOption` behaviours.

## Rotation positions tried, in order, when the setter has to bail out to someone.
const OUTLET_ATTACK_ORDER: Array[int] = [4, 2, 3, 1, 6, 5]

## Where each attacking job waits for the set (after the pass, before the run-up).
const ATTACK_TRANSITION_BY_ROLE := {
	"outside_left": Vector3(4.7, 0.0, 3.55),
	"outside_right": Vector3(4.7, 0.0, -3.55),
	"middle": Vector3(3.5, 0.0, 0.0),
	"opposite_front": Vector3(4.1, 0.0, -2.65),
	"back_left": Vector3(6.7, 0.0, 1.6),
	"back_middle": Vector3(6.9, 0.0, 0.0),
	"back_right": Vector3(6.7, 0.0, -1.6)
}

## Where each attacking job contacts the ball.
const ATTACK_CONTACT_BY_ROLE := {
	"outside_left": Vector3(1.1, 0.0, 4.05),
	"outside_right": Vector3(1.1, 0.0, -4.05),
	"middle": Vector3(0.9, 0.0, 0.0),
	"opposite_front": Vector3(1.3, 0.0, -3.15),
	"back_left": Vector3(5.5, 0.0, 2.4),
	"back_middle": Vector3(5.9, 0.0, 0.0),
	"back_right": Vector3(5.5, 0.0, -2.4)
}

## Cover spots relative to the attacker's contact point, by the coverer's rotation slot.
const ATTACK_COVER_OFFSETS := {
	"front_left": Vector3(2.5, 0.0, 0.95),
	"front_middle": Vector3(2.1, 0.0, 0.0),
	"front_right": Vector3(2.5, 0.0, -0.95),
	"back_left": Vector3(5.1, 0.0, 1.45),
	"back_middle": Vector3(5.6, 0.0, 0.0),
	"back_right": Vector3(5.1, 0.0, -1.45)
}

const FRONT_BUCKETS := {
	PlayerRoleDefinition.Lane.LEFT: "outside_left",
	PlayerRoleDefinition.Lane.MIDDLE: "middle",
	PlayerRoleDefinition.Lane.RIGHT: "opposite_front",
}
const BACK_BUCKETS := {
	PlayerRoleDefinition.Lane.LEFT: "back_left",
	PlayerRoleDefinition.Lane.MIDDLE: "back_middle",
	PlayerRoleDefinition.Lane.RIGHT: "back_right",
}

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Fallback when the set analysis found no option: the setter bails out to the high
## outside ball (position 4), then the right side, then the middle, then back row.
## Never the setter, nor anyone whose role (or the libero rules) gives no attack.
func choose_attacker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var players := team_strategy.players_for(team_match_data)
	var setter := team_strategy.setting_strategy.choose_setter(team_match_data)
	for rotation_position in OUTLET_ATTACK_ORDER:
		for player in players:
			if player == setter or not can_attack(player, team_match_data):
				continue
			if int(player.rotationPosition) == rotation_position:
				return player
	return players[0] if not players.is_empty() else null

## Whether the player is an attack option from where they stand: their resolved
## `attack_lane` (front lane in the front row, back lane in the back row) isn't NONE.
static func can_attack(athlete: AthleteStats, team_match_data: TeamMatchData = null) -> bool:
	return int(RoleResolver.behaviours_for(team_match_data, athlete).attack_lane) != PlayerRoleDefinition.Lane.NONE

## The attacking spot a player has this rotation, from their resolved attack lane
## (M5f): front row left/middle/right are `outside_left`, `middle` and `opposite_front`;
## back row by lane. A player with no attack lane waits on the lane of their own court
## position.
func attack_role_bucket(athlete: AthleteStats, team_match_data: TeamMatchData = null) -> String:
	if athlete == null:
		return "back_middle"
	var instructions := RoleResolver.behaviours_for(team_match_data, athlete)
	var lane := int(instructions.attack_lane)
	if lane == PlayerRoleDefinition.Lane.NONE:
		lane = PlayerRoleDefinition.lane_for_position(int(instructions.physical_position))
	if instructions.is_front_row:
		# Legacy, removed in the next commit: a non-pin, non-middle attacker in position 3
		# (a front-row setter) used a second right-side spot.
		if int(instructions.physical_position) == 3 and RoleResolver.attack_kind(team_match_data, athlete) == "other":
			return "outside_right"
		return FRONT_BUCKETS.get(lane, "middle")
	# Legacy, removed in the next commit: a back-row middle waited at the front-row
	# middle spot.
	if RoleResolver.attack_kind(team_match_data, athlete) == "middle":
		return "middle"
	return BACK_BUCKETS.get(lane, "back_middle")

func attack_transition_local(athlete: AthleteStats, team_match_data: TeamMatchData = null) -> Vector3:
	return ATTACK_TRANSITION_BY_ROLE.get(attack_role_bucket(athlete, team_match_data), ATTACK_TRANSITION_BY_ROLE["back_middle"])

func attack_contact_local(athlete: AthleteStats, team_match_data: TeamMatchData = null) -> Vector3:
	return ATTACK_CONTACT_BY_ROLE.get(attack_role_bucket(athlete, team_match_data), ATTACK_CONTACT_BY_ROLE["back_middle"])

## Where a player waits during the attack when they are not the hitter: at least
## 3.7 m off the net in the front row and 6.3 m in the back row, pulled towards the
## centre.
func attack_cover_base_local(athlete: AthleteStats, team_match_data: TeamMatchData = null) -> Vector3:
	var transition := attack_transition_local(athlete, team_match_data)
	var cover_x: float = max(transition.x, 3.7)
	if not CourtCoordinateSystem.is_front_court(int(athlete.rotationPosition)):
		cover_x = max(transition.x, 6.3)
	return Vector3(cover_x, 0.0, transition.z * 0.65)

## Where the approach starts for a contact point: further back for higher jumpers,
## between 4.4 and 8.3 m from the net.
func attack_runup_start_local(contact_local: Vector3, athlete: AthleteStats, team_match_data: TeamMatchData = null) -> Vector3:
	if athlete == null:
		return contact_local
	if contact_local == Vector3.ZERO:
		return attack_transition_local(athlete, team_match_data)
	return Vector3(
		min(max(contact_local.x + 4.4 + float(athlete.verticalJump) * 0.9, 4.4), 8.3),
		0.0,
		clamp(contact_local.z, -4.15, 4.15)
	)

## Seconds to run from `from_local` to the run-up start, plus the time the jump takes.
func attack_approach_time(from_local: Vector3, runup_start_local: Vector3, athlete: AthleteStats) -> float:
	if athlete == null:
		return 0.0
	var speed: float = max(float(athlete.speed), 0.5)
	var jump_buffer: float = 0.24 + max(float(athlete.verticalJump), 0.0) * 0.12
	return from_local.distance_to(runup_start_local) / speed + jump_buffer

## Where a non-hitter covers once the attack is chosen: an offset from the contact
## point by the coverer's rotation slot. Front-row coverers stay at least 2.7 m off the
## net.
func attack_cover_local(athlete: AthleteStats, team_side: float, chosen_option: Dictionary, team_match_data: TeamMatchData = null) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if chosen_option.is_empty():
		return attack_cover_base_local(athlete, team_match_data)

	var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
	if contact_local == Vector3.ZERO:
		return attack_cover_base_local(athlete, team_match_data)

	var offset: Vector3 = ATTACK_COVER_OFFSETS.get(_cover_role_bucket(athlete), ATTACK_COVER_OFFSETS["back_middle"])
	var cover_target := Vector3(
		min(contact_local.x + offset.x, 8.2),
		0.0,
		clamp(contact_local.z + offset.z, -4.15, 4.15)
	)
	if CourtCoordinateSystem.is_front_court(athlete.rotationPosition):
		cover_target.x = max(cover_target.x, 2.7)
	return cover_target

func _cover_role_bucket(athlete: AthleteStats) -> String:
	if athlete == null:
		return "back_middle"
	match int(clamp(athlete.rotationPosition, 1, 6)):
		4:
			return "front_left"
		3:
			return "front_middle"
		2:
			return "front_right"
		5:
			return "back_left"
		1:
			return "back_right"
		_:
			return "back_middle"
