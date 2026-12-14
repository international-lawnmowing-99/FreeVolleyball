extends RefCounted
class_name TeamReceiveStrategy

## Serve receive: the receive formation, who passes a serve, where the pass is aimed,
## and where everyone moves once the pass is made.
##
## The formations are `TeamStrategy.default_receive_rotations` (manager data; the legacy
## receive editor reads it too). Who receives and what non-receivers do come from each
## player's resolved role (`RoleResolver`, M5d): `receive_priority`, `receive_zone` and
## `receive_preparation`.

## Thirds of the court width for `receive_zone`, in team-relative z (+z is the left).
const ZONE_EDGE := 1.5

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## The receiver is whoever in the reception formation covers the spot the serve lands
## on: the nearest of `receiver_candidates_for_ball`. When two of them are about equally
## near, the rally engine lets them call it between them (ReceiverCall, M3c).
func choose_passer_for_ball(team_match_data: TeamMatchData, ball_position: Vector3, team_side: float) -> AthleteData:
	var candidates: Array = receiver_candidates_for_ball(team_match_data, ball_position, team_side)
	if candidates.is_empty():
		var players := team_strategy.players_for(team_match_data)
		return players[0] if not players.is_empty() else null
	var passer: AthleteData = candidates[0]["athlete"]
	var shortest: float = INF
	for candidate in candidates:
		if float(candidate["distance"]) < shortest:
			shortest = float(candidate["distance"])
			passer = candidate["athlete"]
	return passer

## The players who may take a serve landing at `ball_position`, each with their distance
## (metres) from their spot in the reception formation: [{"athlete", "distance"}, ...].
## Only players with the highest receive priority on court take part
## (`TeamMatchData.get_serve_receive_candidates`), and a receiver assigned a zone covers
## only that third of the court, unless no receiver covers the landing spot's third.
func receiver_candidates_for_ball(team_match_data: TeamMatchData, ball_position: Vector3, team_side: float) -> Array:
	var players := team_strategy.players_for(team_match_data)
	if players.is_empty() or team_match_data == null or ball_position == Vector3.ZERO:
		return []
	var landing_local := CourtGeometry.to_team_relative(ball_position, team_side)
	var receivers: Array[AthleteData] = _covering_zone(team_match_data, team_match_data.get_serve_receive_candidates(), landing_local)
	if receivers.is_empty():
		receivers = players
	var candidates: Array = []
	for player in receivers:
		var player_local := CourtGeometry.to_team_relative(
			team_match_data.get_phase_position_for_player(player, "receive", team_side),
			team_side
		)
		candidates.append({
			"athlete": player,
			"distance": Vector2(landing_local.x, landing_local.z).distance_to(Vector2(player_local.x, player_local.z)),
		})
	return candidates

## The receivers whose zone covers the landing spot (`ANY` covers everything), or all
## of them if none does.
static func _covering_zone(team_match_data: TeamMatchData, receivers: Array[AthleteData], landing_local: Vector3) -> Array[AthleteData]:
	var zone := zone_for(landing_local)
	var covering: Array[AthleteData] = []
	for receiver in receivers:
		var receiver_zone := int(RoleResolver.behaviours_for(team_match_data, receiver, PlayerRoleException.Phase.RECEIVE).receive_zone)
		if receiver_zone == PlayerRoleDefinition.ReceiveZone.ANY or receiver_zone == zone:
			covering.append(receiver)
	return covering if not covering.is_empty() else receivers

## The third of the court a team-relative spot is in.
static func zone_for(local: Vector3) -> int:
	if local.z >= ZONE_EDGE:
		return PlayerRoleDefinition.ReceiveZone.LEFT
	if local.z <= -ZONE_EDGE:
		return PlayerRoleDefinition.ReceiveZone.RIGHT
	return PlayerRoleDefinition.ReceiveZone.MIDDLE

## Where the team aims its pass, in world space.
func reception_target_for_side(team_side: float) -> Vector3:
	return CourtGeometry.to_world(team_strategy.setter_target_local(), team_side)

## A player's spot in the receive formation, chosen by where the setter is.
func receive_layout_local(team_match_data: TeamMatchData, athlete: AthleteData) -> Vector3:
	var layouts: Array = team_strategy.default_receive_rotations
	var setter_rotation: int = team_strategy.setting_strategy.setter_rotation_position(team_match_data)
	var rotation_index: int = int(clamp(formation_index_for_setter(setter_rotation), 0, layouts.size() - 1))
	var layout: Array = layouts[rotation_index]
	var athlete_index: int = int(clamp(athlete.rotation_position - 1, 0, layout.size() - 1))
	if athlete_index < layout.size():
		# The receive layouts are already in real metres.
		return layout[athlete_index]
	return CourtCoordinateSystem.ROTATION_ANCHORS.get(int(clamp(athlete.rotation_position, 1, 6)), Vector3(6.0, 0.0, 0.0))

## The formations follow the order the team rotates through: setter in 1, then 6, 5,
## 4, 3 and 2.
static func formation_index_for_setter(setter_rotation_position: int) -> int:
	return (7 - setter_rotation_position) % 6

## Where a player moves once the first ball is played, by their resolved
## `receive_preparation`: SET_SECOND_BALL releases to the setting window; NONE stays in
## the back court, shaded towards the pass (the libero); ATTACK goes to the attack spot,
## or straight to the run-up if the chosen set arrives too soon to wait. Digs move
## players the same way; `phase` picks which exceptions apply.
func receive_transition_local(
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	team_side: float,
	pass_target_world: Vector3 = Vector3.ZERO,
	chosen_option: Dictionary = {},
	phase: int = PlayerRoleException.Phase.RECEIVE
) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	var preparation := int(RoleResolver.behaviours_for(team_match_data, athlete, phase).receive_preparation)
	if preparation == PlayerRoleDefinition.Preparation.SET_SECOND_BALL:
		return team_strategy.setting_strategy.setter_window_local(team_match_data, athlete)
	if preparation == PlayerRoleDefinition.Preparation.NONE:
		var libero_base := team_strategy.block_strategy.backcourt_defence_local(athlete, team_match_data)
		return shade_toward_ball(libero_base, CourtGeometry.to_team_relative(pass_target_world, team_side), 0.18, 7.5)

	var attack := team_strategy.attack_strategy
	var transition := attack.attack_transition_local(athlete, team_match_data)
	# Only the chosen hitter heads for the chosen set's run-up (M14: everyone else used to,
	# and they all met there).
	if not chosen_option.is_empty() and chosen_option.get("attacker", null) == athlete:
		var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
		var runup_start := attack.attack_runup_start_local(contact_local, athlete, team_match_data)
		var approach_time := attack.attack_approach_time(transition, runup_start, athlete)
		var set_time := float(chosen_option.get("set_time", 0.0))
		if contact_local != Vector3.ZERO and set_time <= approach_time + 0.18:
			return runup_start

	return transition

## Moves `base_position` a fraction `weight` of the way towards the ball (clamped into
## the court), never deeper than `max_x`. A zero ball position means "unknown".
static func shade_toward_ball(base_position: Vector3, ball_local: Vector3, weight: float, max_x: float) -> Vector3:
	if ball_local == Vector3.ZERO:
		return base_position
	return Vector3(
		min(lerp(base_position.x, clamp(ball_local.x, 1.2, max_x), weight), max_x),
		0.0,
		lerp(base_position.z, clamp(ball_local.z, -4.1, 4.1), weight)
	)
