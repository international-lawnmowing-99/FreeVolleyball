extends RefCounted
class_name TeamLineupStrategy

## Lineups: which six start, which slot of the team's system each plays, and which
## rotation the team starts in (M5h).
##
## Selection gives each of the system's six slots the athlete who fits its role best,
## maximising total fit (`RoleFit.best_lineup`). The lineup comes back in slot order
## (index = slot), which is also rotation order: slot 0 starts in position 1. Nothing is
## written onto the athletes; the match maps its own copies to slots
## (`TeamMatchData.role_slots`).

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## The rotation offset (0–5) whose lineup scores best on `score_rotation`.
func choose_starting_rotation() -> int:
	return choose_rotation_for(_default_six())

## Prefers a setter in the back row (1, 5 or 6), good passers in the back row and good
## hitters in the front row.
func score_rotation(rotation: int) -> float:
	return score_rotation_for(_default_six(), rotation)

## The rotation offset (0–5) that scores best for any six in position order. The match
## uses it at the start of every set (M7, SetReviewStage), passing its match data so
## slots come from the match. A fixed-position setter system instead turns the primary
## setter to `fixed_setter_position`.
func choose_rotation_for(six: Array[AthleteData], team_match_data: TeamMatchData = null) -> int:
	if six.size() < 6:
		return 0
	var setters := _primary_setters(six, team_match_data)
	if team_strategy.preferred_setter_system == TeamStrategy.SetterSystem.FIXED_POSITION_SETTER:
		for index in range(6):
			if setters[index]:
				# Offset r moves index i to position ((i - r) mod 6) + 1.
				return posmod(index - (team_strategy.fixed_setter_position - 1), 6)
		return 0

	var best_rotation := 0
	var best_score := -INF
	for rotation in range(6):
		var score := _score_rotation(six, setters, rotation)
		if score > best_score:
			best_score = score
			best_rotation = rotation
	return best_rotation

func score_rotation_for(six: Array[AthleteData], rotation: int, team_match_data: TeamMatchData = null) -> float:
	if six.size() < 6:
		return -INF
	return _score_rotation(six, _primary_setters(six, team_match_data), rotation)

func _score_rotation(six: Array[AthleteData], setters: Array[bool], rotation: int) -> float:
	var rotated: Array[AthleteData] = []
	var rotated_setters: Array[bool] = []
	for i in range(6):
		rotated.append(six[(i + rotation) % 6])
		rotated_setters.append(setters[(i + rotation) % 6])

	var score: float = 0.0
	if rotated_setters[0] or rotated_setters[4] or rotated_setters[5]:
		score += 1.0
	for i in [0, 4, 5]:
		score += rotated[i].reception * 0.2
	for i in [1, 2, 3]:
		score += rotated[i].spike * 0.2
	return score

## Which of the six play a primary-setter role: from the match's slots when there is
## match data, else from the team's system with the six in slot order.
func _primary_setters(six: Array[AthleteData], team_match_data: TeamMatchData) -> Array[bool]:
	var system := team_strategy.playing_system()
	var setters: Array[bool] = []
	for index in range(six.size()):
		var role: PlayerRoleDefinition = RoleResolver.role_of(team_match_data, six[index]) if team_match_data != null \
			else system.role_for_slot(index)
		setters.append(role.set_priority == PlayerRoleDefinition.SetPriority.PRIMARY)
	return setters

func _default_six() -> Array[AthleteData]:
	var team_data: TeamData = team_strategy.team_data
	return team_data.court_players if not team_data.court_players.is_empty() else team_data.match_players.slice(0, 6)

## The six from `players` who together fit the team's system best, in slot order.
## Fewer than six players are returned unchanged.
func select_starting_lineup(players: Array[AthleteData]) -> Array[AthleteData]:
	if players.size() < 6:
		return players.duplicate()
	# E5 (decision 59): a youth-minded manager gives prospects a start: up to
	# YOUTH_START_BONUS on their fit, by their growth room (potential − overall, 10 or more
	# counting in full).
	var bonus: Array = []
	if team_strategy.youth_lean > 0.0:
		for player in players:
			bonus.append(team_strategy.youth_lean * YOUTH_START_BONUS * clampf((player.potential - player.overall()) / 10.0, 0.0, 1.0))
	return RoleFit.best_lineup(players, team_strategy.playing_system(), bonus)

## The most a prospect's fit is raised for a fully youth-minded manager (fit points, on the
## ratings' scale).
const YOUTH_START_BONUS := 6.0

## The player in `players` who fits `role` best. Ties go to the earliest.
static func best_player_for(players: Array[AthleteData], role: PlayerRoleDefinition) -> AthleteData:
	var best: AthleteData = null
	var best_fit := -INF
	for player in players:
		var fit := RoleFit.fit(player, role)
		if fit > best_fit:
			best = player
			best_fit = fit
	return best
