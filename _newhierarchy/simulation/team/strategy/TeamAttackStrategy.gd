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
	"middle": Vector3(3.5, 0.0, 0.0),
	"opposite_front": Vector3(4.1, 0.0, -2.65),
	"back_left": Vector3(6.7, 0.0, 1.6),
	"back_middle": Vector3(6.9, 0.0, 0.0),
	"back_right": Vector3(6.7, 0.0, -1.6)
}

## Where each attacking job contacts the ball.
const ATTACK_CONTACT_BY_ROLE := {
	"outside_left": Vector3(1.1, 0.0, 4.05),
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

## M14.1: the centre lanes follow the setter. A quick is hit in front of the setter's target
## (towards position 4) by QUICK_FROM_SETTER along the net, and the pipe PIPE_FROM_QUICK on
## the other side of the quick's lane (behind the setter, deep), so the middle's and the pipe
## hitter's approaches run apart and the quick isn't hit on the setter's spot. The tables above keep the other lanes; their
## centre entries are only the fallback with no setter target.
const QUICK_FROM_SETTER: float = 1.0
const PIPE_FROM_QUICK: float = 1.6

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
func choose_attacker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteData:
	var players := team_strategy.players_for(team_match_data)
	var setter := team_strategy.setting_strategy.choose_setter(team_match_data)
	for rotation_position in OUTLET_ATTACK_ORDER:
		for player in players:
			if player == setter or not can_attack(player, team_match_data):
				continue
			if int(player.rotation_position) == rotation_position:
				return player
	return players[0] if not players.is_empty() else null

## Whether the player is an attack option from where they stand: their resolved
## `attack_lane` (front lane in the front row, back lane in the back row) isn't NONE.
static func can_attack(athlete: AthleteData, team_match_data: TeamMatchData = null) -> bool:
	return int(RoleResolver.behaviours_for(team_match_data, athlete).attack_lane) != PlayerRoleDefinition.Lane.NONE

## The attacking spot a player has this rotation, from their resolved attack lane
## (M5f): front row left/middle/right are `outside_left`, `middle` and `opposite_front`;
## back row by lane. A player with no attack lane waits on the lane of their own court
## position.
func attack_role_bucket(athlete: AthleteData, team_match_data: TeamMatchData = null) -> String:
	if athlete == null:
		return "back_middle"
	var instructions := RoleResolver.behaviours_for(team_match_data, athlete)
	var lane := int(instructions.attack_lane)
	if lane == PlayerRoleDefinition.Lane.NONE:
		lane = PlayerRoleDefinition.lane_for_position(int(instructions.physical_position))
	if instructions.is_front_row:
		return FRONT_BUCKETS.get(lane, "middle")
	return BACK_BUCKETS.get(lane, "back_middle")

func attack_transition_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	# P2: kept with the role behaviours it follows from (TeamMatchData.kept_answer).
	var kept: Variant = team_match_data.kept_answer(athlete, TeamMatchData.KeptAnswer.ATTACK_TRANSITION) \
		if team_match_data != null else null
	if kept != null:
		return kept
	var bucket := attack_role_bucket(athlete, team_match_data)
	var spot: Vector3 = _in_lane(bucket, ATTACK_TRANSITION_BY_ROLE.get(bucket, ATTACK_TRANSITION_BY_ROLE["back_middle"]))
	if team_match_data != null:
		team_match_data.keep_answer(athlete, TeamMatchData.KeptAnswer.ATTACK_TRANSITION, spot)
	return spot

func attack_contact_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var bucket := attack_role_bucket(athlete, team_match_data)
	return _in_lane(bucket, ATTACK_CONTACT_BY_ROLE.get(bucket, ATTACK_CONTACT_BY_ROLE["back_middle"]))

## The quick's and the pipe's lane across the court (team-relative z), from the setter's
## target (M14.1); null for any other job.
func centre_lane_z(bucket: String) -> Variant:
	if team_strategy == null or (bucket != "middle" and bucket != "back_middle"):
		return null
	var quick_z: float = team_strategy.setter_target_local().z + QUICK_FROM_SETTER
	return quick_z if bucket == "middle" else quick_z - PIPE_FROM_QUICK

func _in_lane(bucket: String, spot: Vector3) -> Vector3:
	var lane: Variant = centre_lane_z(bucket)
	return spot if lane == null else Vector3(spot.x, spot.y, clampf(float(lane), -4.15, 4.15))

## Where a player waits during the attack when they are not the hitter: at least
## 3.7 m off the net in the front row and 6.3 m in the back row, pulled towards the
## centre.
func attack_cover_base_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var transition := attack_transition_local(athlete, team_match_data)
	var cover_x: float = max(transition.x, 3.7)
	if not CourtCoordinateSystem.is_front_court(int(athlete.rotation_position)):
		cover_x = max(transition.x, 6.3)
	return Vector3(cover_x, 0.0, transition.z * 0.65)

## Where the approach starts for a contact point: further back for higher jumpers,
## between 4.4 and 8.3 m from the net.
func attack_runup_start_local(contact_local: Vector3, athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	if athlete == null:
		return contact_local
	if contact_local == Vector3.ZERO:
		return attack_transition_local(athlete, team_match_data)
	return Vector3(
		min(max(contact_local.x + 4.4 + float(athlete.vertical_jump) * 0.9, 4.4), 8.3),
		0.0,
		clamp(contact_local.z, -4.15, 4.15)
	)

## Seconds to run from `from_local` to the run-up start, plus the time the jump takes.
func attack_approach_time(from_local: Vector3, runup_start_local: Vector3, athlete: AthleteData) -> float:
	if athlete == null:
		return 0.0
	var jump_buffer: float = 0.24 + max(float(athlete.vertical_jump), 0.0) * 0.12
	return MovementModel.cover_time(athlete, from_local.distance_to(runup_start_local)) + jump_buffer

## Where a non-hitter covers once the attack is chosen: an offset from the contact
## point by the coverer's resolved `cover_slot` and row (M5g). A player with no cover job
## stays at their base spot. Front-row coverers stay at least 2.7 m off the net.
func attack_cover_local(athlete: AthleteData, team_side: float, chosen_option: Dictionary, team_match_data: TeamMatchData = null) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if chosen_option.is_empty():
		return attack_cover_base_local(athlete, team_match_data)

	var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
	if contact_local == Vector3.ZERO:
		return attack_cover_base_local(athlete, team_match_data)

	var cover_key := _cover_role_bucket(athlete, team_match_data)
	if cover_key.is_empty():
		return attack_cover_base_local(athlete, team_match_data)
	var offset: Vector3 = ATTACK_COVER_OFFSETS.get(cover_key, ATTACK_COVER_OFFSETS["back_middle"])
	var cover_target := Vector3(
		min(contact_local.x + offset.x, 8.2),
		0.0,
		clamp(contact_local.z + offset.z, -4.15, 4.15)
	)
	if CourtCoordinateSystem.is_front_court(athlete.rotation_position):
		cover_target.x = max(cover_target.x, 2.7)
	return cover_target

## The cover offset for the player's resolved cover slot in their row, or "" for no
## cover job.
func _cover_role_bucket(athlete: AthleteData, team_match_data: TeamMatchData = null) -> String:
	if athlete == null:
		return "back_middle"
	# P2: kept with the role behaviours it follows from (TeamMatchData.kept_answer).
	var kept: Variant = team_match_data.kept_answer(athlete, TeamMatchData.KeptAnswer.COVER_BUCKET) \
		if team_match_data != null else null
	if kept != null:
		return kept
	var bucket := _cover_role_bucket_now(athlete, team_match_data)
	if team_match_data != null:
		team_match_data.keep_answer(athlete, TeamMatchData.KeptAnswer.COVER_BUCKET, bucket)
	return bucket

func _cover_role_bucket_now(athlete: AthleteData, team_match_data: TeamMatchData) -> String:
	var instructions := RoleResolver.behaviours_for(team_match_data, athlete)
	var row := "front_" if instructions.is_front_row else "back_"
	var slot := int(instructions.cover_slot)
	if slot == PlayerRoleDefinition.DefensiveSlot.LEFT:
		return row + "left"
	if slot == PlayerRoleDefinition.DefensiveSlot.MIDDLE:
		return row + "middle"
	if slot == PlayerRoleDefinition.DefensiveSlot.RIGHT:
		return row + "right"
	return ""
