extends RefCounted
class_name TeamReceiveStrategy

## Serve receive: the receive formation, who passes a serve, where the pass is aimed,
## and where everyone moves once the pass is made.
##
## The formations are `TeamStrategy.defaultReceiveRotations` (manager data; the legacy
## receive editor reads it too). M5d replaces the candidate list with `ReceiveServe`
## behaviours.

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## The receiver is whoever in the reception formation covers the spot the serve lands
## on. Players without a receiving job (setter, middles) stay out of it.
func choose_passer_for_ball(team_match_data: TeamMatchData, ball_position: Vector3, team_side: float) -> AthleteStats:
	var players := team_strategy.players_for(team_match_data)
	if players.is_empty() or team_match_data == null or ball_position == Vector3.ZERO:
		return players[0] if not players.is_empty() else null

	var receivers: Array[AthleteStats] = team_match_data.get_serve_receive_candidates()
	if receivers.is_empty():
		receivers = players
	var landing_local := CourtGeometry.to_team_relative(ball_position, team_side)
	var passer: AthleteStats = receivers[0]
	var shortest_distance: float = INF
	for player in receivers:
		var player_local := CourtGeometry.to_team_relative(
			team_match_data.get_phase_position_for_player(player, "receive", team_side),
			team_side
		)
		var distance := Vector2(landing_local.x, landing_local.z).distance_squared_to(Vector2(player_local.x, player_local.z))
		if distance < shortest_distance:
			shortest_distance = distance
			passer = player
	return passer

## Where the team aims its pass, in world space.
func reception_target_for_side(team_side: float) -> Vector3:
	return CourtGeometry.to_world(team_strategy.reception_target_local, team_side)

## A player's spot in the receive formation, chosen by where the setter is.
func receive_layout_local(team_match_data: TeamMatchData, athlete: AthleteStats) -> Vector3:
	var layouts: Array = team_strategy.defaultReceiveRotations
	var setter_rotation: int = team_strategy.setting_strategy.setter_rotation_position(team_match_data)
	var rotation_index: int = int(clamp(formation_index_for_setter(setter_rotation), 0, layouts.size() - 1))
	var layout: Array = layouts[rotation_index]
	var athlete_index: int = int(clamp(athlete.rotationPosition - 1, 0, layout.size() - 1))
	if athlete_index < layout.size():
		# The receive layouts are already in real metres.
		return layout[athlete_index]
	return CourtCoordinateSystem.ROTATION_ANCHORS.get(int(clamp(athlete.rotationPosition, 1, 6)), Vector3(6.0, 0.0, 0.0))

## The formations follow the order the team rotates through: setter in 1, then 6, 5,
## 4, 3 and 2.
static func formation_index_for_setter(setter_rotation_position: int) -> int:
	return (7 - setter_rotation_position) % 6

## Where a player moves once the pass is made: the setter to the setting window, the
## libero to the back court (shaded towards the pass), and attackers to their attack
## spot, or straight to their run-up if the chosen set arrives too soon to wait.
func receive_transition_local(
	team_match_data: TeamMatchData,
	athlete: AthleteStats,
	team_side: float,
	pass_target_world: Vector3 = Vector3.ZERO,
	chosen_option: Dictionary = {}
) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if athlete.role == SimEnums.Role.Setter:
		return team_strategy.setting_strategy.setter_window_local(team_match_data, athlete)
	if athlete.role == SimEnums.Role.Libero:
		var libero_base := team_strategy.block_strategy.backcourt_defence_local(athlete)
		return shade_toward_ball(libero_base, CourtGeometry.to_team_relative(pass_target_world, team_side), 0.18, 7.5)

	var attack := team_strategy.attack_strategy
	var transition := attack.attack_transition_local(athlete)
	if not chosen_option.is_empty():
		var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
		var runup_start := attack.attack_runup_start_local(contact_local, athlete)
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
