extends RefCounted
class_name TeamSettingStrategy

## The second ball: who sets, where they release to, and how much the team likes
## setting each attacker.
##
## Reads `preferred_setter_system`, `fixed_setter_position`, `setter_target_local()` (the system's setter target, G4.2)
## and the `prefer_*_sets` weights from `TeamStrategy`. Who sets comes from each
## player's resolved `set_priority` (`RoleResolver.setter_for`, M5e).

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Who takes the second ball. Movement and the rally both ask here, so the player who
## runs to the setting window is the one who sets. The primary setter sets; with two on
## court, the back-row one, so all three front-row players can attack (6-2). If
## `first_contact` (whoever played the first ball) is the setter, the backup sets, else
## the best hands among the emergency setters. A fixed-position system uses whoever
## stands in that slot unless they played the first ball.
func choose_setter(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null, first_contact: AthleteData = null) -> AthleteData:
	var players: Array[AthleteData] = team_strategy.players_for(team_match_data)
	if players.is_empty():
		return null
	if team_strategy.preferred_setter_system == TeamStrategy.SetterSystem.FIXED_POSITION_SETTER:
		var fixed: AthleteData = players[int(clamp(team_strategy.fixed_setter_position - 1, 0, players.size() - 1))]
		if fixed != first_contact:
			return fixed
	return RoleResolver.setter_for(team_match_data, PlayerRoleException.Phase.RECEIVE, {"first_contact": first_contact}, players)

## The setter's rotation position (1 if there is no setter), which picks the receive
## formation and the side of the setting window.
func setter_rotation_position(team_match_data: TeamMatchData) -> int:
	var setter: AthleteData = choose_setter(team_match_data)
	if setter != null:
		return int(clamp(setter.rotation_position, 1, 6))
	return 1

## The spot the setter releases to. It sits at the reception target, shaded towards
## the side the setter comes from so they arrive facing the left-side attacker.
func setter_window_local(team_match_data: TeamMatchData, athlete: AthleteData) -> Vector3:
	var window: Vector3 = team_strategy.setter_target_local()
	var setter_rotation: int = setter_rotation_position(team_match_data)
	var z_bias: float = 0.0
	if setter_rotation in [1, 2, 6]:
		z_bias = -0.55
	elif setter_rotation in [4, 5]:
		z_bias = 0.55
	elif athlete != null and int(athlete.rotation_position) <= 3:
		z_bias = -0.25
	else:
		z_bias = 0.25
	return Vector3(window.x, 0.0, window.z + z_bias)

## Multiplier on how often the setter picks this attacker, from the manager's
## front/back-court and middle/pin preferences. Never below 0.05, so nobody is
## completely ignored.
func setting_preference_weight_for_attacker(attacker: AthleteData, team_match_data: TeamMatchData = null) -> float:
	if attacker == null:
		return 1.0

	var weight: float = 1.0
	var is_front_row := CourtCoordinateSystem.is_front_court(attacker.rotation_position)
	weight *= team_strategy.prefer_front_court_sets if is_front_row else team_strategy.prefer_back_court_sets

	# The kind of attacker the role makes them (M5f): middles, pins, or neither.
	match RoleResolver.attack_kind(team_match_data, attacker):
		"middle":
			weight *= team_strategy.prefer_middle_sets
		"outside":
			weight *= team_strategy.prefer_outside_sets

	return max(weight, 0.05)
