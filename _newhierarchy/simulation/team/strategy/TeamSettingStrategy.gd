extends RefCounted
class_name TeamSettingStrategy

## The second ball: who sets, where they release to, and how much the team likes
## setting each attacker.
##
## Reads `preferred_setter_system`, `fixed_setter_position`, `reception_target_local`
## and the `prefer_*_sets` weights from `TeamStrategy`. M5e replaces the label checks
## with `SetSecondBall` priorities and a reach check.

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Who takes the second ball. Movement and the rally both ask here, so the player who
## runs to the setting window is the one who sets. With two setters on court, the
## back-row one sets so all three front-row players can attack (6-2). A fixed-position
## system uses whoever stands in that slot. With no setter on court, the best setter
## by attributes does it.
func choose_setter(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var players: Array[AthleteStats] = team_strategy.players_for(team_match_data)
	if players.is_empty():
		return null
	if team_strategy.preferred_setter_system == TeamStrategy.SetterSystem.FIXED_POSITION_SETTER:
		return players[int(clamp(team_strategy.fixed_setter_position - 1, 0, players.size() - 1))]

	var front_row_setter: AthleteStats = null
	for athlete in players:
		if athlete.role != SimEnums.Role.Setter:
			continue
		if not CourtCoordinateSystem.is_front_court(athlete.rotationPosition):
			return athlete
		if front_row_setter == null:
			front_row_setter = athlete
	if front_row_setter != null:
		return front_row_setter
	return team_strategy.lineup_strategy.best_player_for_role(players, "setter")

## The setter's rotation position (1 if there is no setter), which picks the receive
## formation and the side of the setting window.
func setter_rotation_position(team_match_data: TeamMatchData) -> int:
	var setter: AthleteStats = choose_setter(team_match_data)
	if setter != null:
		return int(clamp(setter.rotationPosition, 1, 6))
	return 1

## The spot the setter releases to. It sits at the reception target, shaded towards
## the side the setter comes from so they arrive facing the left-side attacker.
func setter_window_local(team_match_data: TeamMatchData, athlete: AthleteStats) -> Vector3:
	var window: Vector3 = team_strategy.reception_target_local
	var setter_rotation: int = setter_rotation_position(team_match_data)
	var z_bias: float = 0.0
	if setter_rotation in [1, 2, 6]:
		z_bias = -0.55
	elif setter_rotation in [4, 5]:
		z_bias = 0.55
	elif athlete != null and int(athlete.rotationPosition) <= 3:
		z_bias = -0.25
	else:
		z_bias = 0.25
	return Vector3(window.x, 0.0, z_bias)

## Multiplier on how often the setter picks this attacker, from the manager's
## front/back-court and middle/pin preferences. Never below 0.05, so nobody is
## completely ignored.
func setting_preference_weight_for_attacker(attacker: AthleteStats) -> float:
	if attacker == null:
		return 1.0

	var weight: float = 1.0
	var is_front_row := CourtCoordinateSystem.is_front_court(attacker.rotationPosition)
	weight *= team_strategy.prefer_front_court_sets if is_front_row else team_strategy.prefer_back_court_sets

	if attacker.role == SimEnums.Role.Middle:
		weight *= team_strategy.prefer_middle_sets
	elif attacker.role == SimEnums.Role.Outside or attacker.role == SimEnums.Role.Opposite:
		weight *= team_strategy.prefer_outside_sets

	return max(weight, 0.05)
