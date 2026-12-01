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

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Fallback when the set analysis found no option: the setter bails out to the high
## outside ball (position 4), then the right side, then the middle, then back row.
## Never the setter or a libero.
func choose_attacker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var players := team_strategy.players_for(team_match_data)
	var setter := team_strategy.setting_strategy.choose_setter(team_match_data)
	for rotation_position in OUTLET_ATTACK_ORDER:
		for player in players:
			if player == setter or player.role == SimEnums.Role.Libero:
				continue
			if int(player.rotationPosition) == rotation_position:
				return player
	return players[0] if not players.is_empty() else null

## The attacking job a player has this rotation: middles always attack the middle;
## other front-row players attack from the right if they are the opposite or stand in
## position 2, otherwise from the left (outsides always swing left); back-row players
## attack from their back-row zone.
func attack_role_bucket(athlete: AthleteStats) -> String:
	if athlete == null:
		return "back_middle"

	var rotation_position: int = int(clamp(athlete.rotationPosition, 1, 6))
	if athlete.role == SimEnums.Role.Middle:
		return "middle"
	if CourtCoordinateSystem.is_front_court(rotation_position):
		if athlete.role == SimEnums.Role.Opposite or rotation_position == 2:
			return "opposite_front"
		return "outside_left" if rotation_position == 4 or athlete.role == SimEnums.Role.Outside else "outside_right"

	match rotation_position:
		5:
			return "back_left"
		1:
			return "back_right"
		_:
			return "back_middle"

func attack_transition_local(athlete: AthleteStats) -> Vector3:
	return ATTACK_TRANSITION_BY_ROLE.get(attack_role_bucket(athlete), ATTACK_TRANSITION_BY_ROLE["back_middle"])

func attack_contact_local(athlete: AthleteStats) -> Vector3:
	return ATTACK_CONTACT_BY_ROLE.get(attack_role_bucket(athlete), ATTACK_CONTACT_BY_ROLE["back_middle"])

## Where a player waits during the attack when they are not the hitter: at least
## 3.7 m off the net in the front row and 6.3 m in the back row, pulled towards the
## centre.
func attack_cover_base_local(athlete: AthleteStats) -> Vector3:
	var transition := attack_transition_local(athlete)
	var cover_x: float = max(transition.x, 3.7)
	if not CourtCoordinateSystem.is_front_court(int(athlete.rotationPosition)):
		cover_x = max(transition.x, 6.3)
	return Vector3(cover_x, 0.0, transition.z * 0.65)

## Where the approach starts for a contact point: further back for higher jumpers,
## between 4.4 and 8.3 m from the net.
func attack_runup_start_local(contact_local: Vector3, athlete: AthleteStats) -> Vector3:
	if athlete == null:
		return contact_local
	if contact_local == Vector3.ZERO:
		return attack_transition_local(athlete)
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
func attack_cover_local(athlete: AthleteStats, team_side: float, chosen_option: Dictionary) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if chosen_option.is_empty():
		return attack_cover_base_local(athlete)

	var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
	if contact_local == Vector3.ZERO:
		return attack_cover_base_local(athlete)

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
