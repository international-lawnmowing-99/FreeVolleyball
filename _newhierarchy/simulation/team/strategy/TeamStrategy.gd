extends Resource
class_name TeamStrategy
# Holds all the input the user/ai has generated to direct their team

const TeamLineupStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamLineupStrategy.gd")
const TeamServeStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamServeStrategy.gd")
const TeamReceiveStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamReceiveStrategy.gd")
const TeamSettingStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamSettingStrategy.gd")
const TeamAttackStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamAttackStrategy.gd")
const TeamBlockStrategyScript = preload("res://_newhierarchy/simulation/team/strategy/TeamBlockStrategy.gd")
const CourtCoordinates = preload("res://_newhierarchy/simulation/team/roles/CourtCoordinateSystem.gd")

var teamData: TeamData
var active_system: TeamSystem

func configure_system(system: TeamSystem) -> void:
	active_system = system

var lineup_strategy = null
var serve_strategy = null
var receive_strategy = null
var setting_strategy = null
var attack_strategy = null
var block_strategy = null

## Rotation positions tried, in order, when the setter has to bail out to someone.
const OUTLET_ATTACK_ORDER: Array[int] = [4, 2, 3, 1, 6, 5]
## Front-row rotation positions tried, in order, when no planned blocker is available.
const FALLBACK_BLOCK_ORDER: Array[int] = [3, 2, 4]

enum SetterSystem {
	ONE_SETTER,
	TWO_SETTER,
	FIXED_POSITION_SETTER
}

const ONE_SETTER_REQUIREMENTS := {
	"setter": 1,
	"middle": 2,
	"outside": 2,
	"opposite": 1
}

const TWO_SETTER_REQUIREMENTS := {
	"setter": 2,
	"middle": 2,
	"outside": 2,
	"opposite": 0
}

const ROLE_ATTRIBUTE_WEIGHTS := {
	"setter": {
		"set": 1.9,
		"reception": 0.7,
		"serve": 0.6,
		"gameRead": 0.8,
		"speed": 0.3,
		"stamina": 0.2
	},
	"middle": {
		"block": 1.6,
		"spike": 1.0,
		"spikeHeight": 0.8,
		"blockHeight": 1.0,
		"serve": 0.3,
		"speed": 0.2
	},
	"outside": {
		"spike": 1.2,
		"reception": 1.3,
		"serve": 0.8,
		"block": 0.4,
		"gameRead": 0.6,
		"stamina": 0.3
	},
	"opposite": {
		"spike": 1.6,
		"serve": 0.8,
		"block": 0.9,
		"spikeHeight": 0.8,
		"blockHeight": 0.6,
		"reception": 0.2
	},
	"libero": {
		"reception": 1.8,
		"set": 0.6,
		"speed": 0.5,
		"gameRead": 0.8,
		"stamina": 0.4
	}
}

const SYSTEM_ROLE_WEIGHT_MULTIPLIERS := {
	SetterSystem.ONE_SETTER: {
		"setter": {"set": 1.1},
		"outside": {"reception": 1.05}
	},
	SetterSystem.TWO_SETTER: {
		"setter": {"set": 1.2, "reception": 1.05},
		"outside": {"spike": 1.1},
		"opposite": {"spike": 0.95}
	},
	SetterSystem.FIXED_POSITION_SETTER: {
		"setter": {"set": 1.15, "reception": 1.1}
	}
}

const ROLE_POOL_LIMITS := {
	"setter": 2,
	"middle": 3,
	"outside": 3,
	"opposite": 2
}

@export var preferred_setter_system: SetterSystem = SetterSystem.ONE_SETTER
@export_range(1, 6) var fixed_setter_position: int = 1

# Team style weights for whole-lineup evaluation.
@export var lineup_component_weights := {
	"offence": 1.0,
	"defence": 1.0,
	"serve_pressure": 1.0,
	"passing_stability": 1.0,
	"blocking": 1.0,
	"role_fit": 1.0,
	"role_mismatch_penalty": 1.0
}
@export_range(0.0, 1.0) var set_distribution_preference: float = 0.55
@export_range(0.2, 2.5) var prefer_front_court_sets: float = 1.15
@export_range(0.2, 2.5) var prefer_back_court_sets: float = 0.9
@export_range(0.2, 2.5) var prefer_middle_sets: float = 1.0
@export_range(0.2, 2.5) var prefer_outside_sets: float = 1.0
@export_range(0.3, 1.7) var block_commit_tendency: float = 1.0

@export var defaultReceiveRotations =  [
	[#setter in 1
		Vector3(5.5, 0, -4), # pos 1
		Vector3(5.0, 0, -2.8), # pos 2
		Vector3(3, 0, 1.3), # etc...
		Vector3(3.5, 0, 4),
		Vector3(5.3, 0, 2.6),
		Vector3(6.5, 0, 0)
	],
	[#setter in 6
		Vector3(5.5, 0, -1),
		Vector3(3.0, 0, -3.8),
		Vector3(.5, 0, -2.5),
		Vector3(3.5, 0, 4),
		Vector3(5, 0, 1),
		Vector3(1, 0, 0)
	],
	[#setter in 5
		Vector3(5.5, 0, -3.25),
		Vector3(2.75, 0, -3.0),
		Vector3(5, 0, 2.5),
		Vector3(.5, 0, 4),
		Vector3(1.5, 0, 1.3),
		Vector3(6.5, 0, 0)
	],
	[#setter 4
		Vector3(5.5, 0, -4),
		Vector3(5.0, 0, 2.5),
		Vector3(2.75, 0, 3.25),
		Vector3(.5, 0, 4),
		Vector3(6.5, 0, 0),
		Vector3(5, 0, -3.5)
	],
	[#setter 3
		Vector3(5.5, 0, -2.75),
		Vector3(2.75, 0, -1),
		Vector3(0.5, 0, 0),
		Vector3(4.5, 0, 2.5),
		Vector3(6.5, 0, 0),
		Vector3(7.5, 0, -1.75)
	],
	[#setter in 2
		Vector3(5.5, 0, -3),
		Vector3(.5, 0, 0),
		Vector3(5, 0, 2.75),
		Vector3(1.5, 0, 3.75),
		Vector3(7.75, 0, .6),
		Vector3(6.5, 0, 0)
	]
]

@export var teamLineupWeightProfile = TeamLineupWeightProfile.new()
@export var freeBallTarget:Vector3 = Vector3(4.5, 0, 0)
@export var preferredSettingWeights:Array
@export var preferredReceptionWeights:Array
@export var receiveRotations = {
	"default" : defaultReceiveRotations
}
@export var servingTargets:Array
@export var substitutionTirednessThresholds:Array

@export var setOptionWeights:Array

@export var scheduledSubstitutions:Array

# Blocking options
@export var maxCommitDistanceFromNet = 2

@export var playerToLiberoServe = []
@export var playerToLiberoReceive = []

# need to store each player, each of their strategies against each known opposition, and a default, and whether this overrides all others
@export var servingStrategies:Dictionary = {}

const SERVE_TARGET_BOUNDS := {
	"min_x": 1.3,
	"max_x": 8.7,
	"min_z": -4.1,
	"max_z": 4.1
}

const DEFAULT_SERVE_TARGET_WEIGHTS := {
	"target_weakest_receiver": 1.5,
	"target_libero": 0.8,
	"target_strongest_receiver": 0.35,
	"target_middle_attacker": 1.0,
	"target_deep_middle": 0.9,
	"target_short_zone": 0.6,
	"target_seam": 1.1
}

const DEFAULT_SERVE_TYPE_WEIGHTS := {
	"underarm": 0.15,
	"float": 1.0,
	"jump": 0.8
}

const DEFAULT_SERVE_AGGRESSION_WEIGHTS := {
	"safety": 0.45,
	"moderate": 1.0,
	"aggressive": 0.75
}

const ROTATION_BASE_POSITIONS := CourtCoordinates.ROTATION_ANCHORS

const DEFENSIVE_HOME_BY_ROTATION := {
	1: Vector3(7.3, 0.0, -2.55),
	2: Vector3(0.9, 0.0, -2.65),
	3: Vector3(0.7, 0.0, 0.0),
	4: Vector3(0.9, 0.0, 2.65),
	5: Vector3(7.1, 0.0, 2.55),
	6: Vector3(7.5, 0.0, 0.0)
}

const SERVE_DEFENCE_SETUP_BY_ROTATION := {
	1: Vector3(7.9, 0.0, -2.15),
	2: Vector3(1.7, 0.0, -2.05),
	3: Vector3(1.5, 0.0, 0.0),
	4: Vector3(1.7, 0.0, 2.05),
	5: Vector3(7.5, 0.0, 2.15),
	6: Vector3(7.1, 0.0, 0.0)
}

const ATTACK_TRANSITION_BY_ROLE := {
	"outside_left": Vector3(4.7, 0.0, 3.55),
	"outside_right": Vector3(4.7, 0.0, -3.55),
	"middle": Vector3(3.5, 0.0, 0.0),
	"opposite_front": Vector3(4.1, 0.0, -2.65),
	"back_left": Vector3(6.7, 0.0, 1.6),
	"back_middle": Vector3(6.9, 0.0, 0.0),
	"back_right": Vector3(6.7, 0.0, -1.6)
}

const ATTACK_CONTACT_BY_ROLE := {
	"outside_left": Vector3(1.1, 0.0, 4.05),
	"outside_right": Vector3(1.1, 0.0, -4.05),
	"middle": Vector3(0.9, 0.0, 0.0),
	"opposite_front": Vector3(1.3, 0.0, -3.15),
	"back_left": Vector3(5.5, 0.0, 2.4),
	"back_middle": Vector3(5.9, 0.0, 0.0),
	"back_right": Vector3(5.5, 0.0, -2.4)
}

const BLOCK_START_BY_ROLE := {
	"left_front": Vector3(0.44, 0.0, 2.7),
	"middle_front": Vector3(0.36, 0.0, 0.0),
	"right_front": Vector3(0.44, 0.0, -2.7)
}

const BACKCOURT_DEFENCE_BY_ROTATION := {
	1: Vector3(6.4, 0.0, -2.5),
	5: Vector3(6.3, 0.0, 2.5),
	6: Vector3(7.3, 0.0, 0.0)
}

const ATTACK_COVER_OFFSETS := {
	"front_left": Vector3(2.5, 0.0, 0.95),
	"front_middle": Vector3(2.1, 0.0, 0.0),
	"front_right": Vector3(2.5, 0.0, -0.95),
	"back_left": Vector3(5.1, 0.0, 1.45),
	"back_middle": Vector3(5.6, 0.0, 0.0),
	"back_right": Vector3(5.1, 0.0, -1.45)
}

@export var reception_target_local: Vector3 = Vector3(1.7, 0.0, 0.0)

func _init(_teamData:TeamData = null) -> void:
	teamData = _teamData
	lineup_strategy = TeamLineupStrategyScript.new(self)
	serve_strategy = TeamServeStrategyScript.new(self)
	receive_strategy = TeamReceiveStrategyScript.new(self)
	setting_strategy = TeamSettingStrategyScript.new(self)
	attack_strategy = TeamAttackStrategyScript.new(self)
	block_strategy = TeamBlockStrategyScript.new(self)

func choose_starting_rotation() -> int:
	return lineup_strategy.choose_starting_rotation()

func _choose_starting_rotation_impl() -> int:
	var best_rotation := 0
	var best_score := -INF

	for rotation in range(6):
		var score := score_rotation(rotation)
		if score > best_score:
			best_score = score
			best_rotation = rotation

	return best_rotation

func phase_local_target(
	athlete: AthleteStats,
	team_match_data: TeamMatchData,
	phase: String,
	highlighted_player: AthleteStats = null,
	has_ball_control: bool = false
) -> Vector3:
	return receive_strategy.phase_local_target(athlete, team_match_data, phase, highlighted_player, has_ball_control)

func _phase_local_target_impl(
	athlete: AthleteStats,
	team_match_data: TeamMatchData,
	phase: String,
	highlighted_player: AthleteStats = null,
	has_ball_control: bool = false
) -> Vector3:
	if athlete == null:
		return Vector3.ZERO

	var rotation_position: int = int(clamp(athlete.rotationPosition, 1, 6))
	var base_local: Vector3 = ROTATION_BASE_POSITIONS.get(rotation_position, Vector3(6.0, 0.0, 0.0))
	var is_highlighted: bool = athlete == highlighted_player
	var is_front_row: bool = rotation_position >= 2 and rotation_position <= 4

	match phase:
		"serve":
			if is_highlighted:
				return Vector3(9.9, 0.0, clamp(base_local.z, -3.6, 3.6))
			return _serve_defence_setup_local(athlete)
		"receive":
			return _receive_layout_local(team_match_data, athlete)
		"set":
			if athlete.role == SimEnums.Role.Setter:
				return _setter_window_local(team_match_data, athlete)
			if is_highlighted:
				return _setter_window_local(team_match_data, athlete)
			return _attack_transition_local(athlete)
		"attack":
			if is_highlighted:
				return _attack_contact_local(athlete)
			return _attack_cover_base_local(athlete)
		"block":
			if is_front_row:
				return _block_start_local(athlete)
			return _backcourt_defence_local(athlete)

	if not has_ball_control and phase in ["receive", "set", "attack"]:
		base_local.x = min(base_local.x + 0.5, 8.7)
	return base_local

func reception_target_for_side(team_side: float) -> Vector3:
	return receive_strategy.reception_target_for_side(team_side)

func _reception_target_for_side_impl(team_side: float) -> Vector3:
	return CourtGeometry.to_world(reception_target_local, team_side)

func receive_transition_local(
	team_match_data: TeamMatchData,
	athlete: AthleteStats,
	team_side: float,
	pass_target_world: Vector3 = Vector3.ZERO,
	chosen_option: Dictionary = {}
) -> Vector3:
	return receive_strategy.receive_transition_local(team_match_data, athlete, team_side, pass_target_world, chosen_option)

func _receive_transition_local_impl(
	team_match_data: TeamMatchData,
	athlete: AthleteStats,
	team_side: float,
	pass_target_world: Vector3 = Vector3.ZERO,
	chosen_option: Dictionary = {}
) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if athlete.role == SimEnums.Role.Setter:
		return _setter_window_local(team_match_data, athlete)
	if athlete.role == SimEnums.Role.Libero:
		var libero_base := _backcourt_defence_local(athlete)
		return _shade_toward_ball(libero_base, CourtGeometry.to_team_relative(pass_target_world, team_side), 0.18, 7.5)

	var transition := _attack_transition_local(athlete)
	var pass_target_local := CourtGeometry.to_team_relative(pass_target_world, team_side)
	#match pass_band:
		#"good":
			#transition = _shade_toward_ball(transition, pass_target_local, 0.12, 3.55)
		#"poor", "error":
			#transition.x = max(transition.x, 2.55 if athlete.rotationPosition >= 2 and athlete.rotationPosition <= 4 else 3.2)
			#transition = _shade_toward_ball(transition, pass_target_local, 0.28, 3.85)

	if not chosen_option.is_empty():
		var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
		var runup_start := attack_runup_start_local(contact_local, athlete)
		var approach_time := attack_approach_time(transition, runup_start, athlete)
		var set_time := float(chosen_option.get("set_time", 0.0))
		if contact_local != Vector3.ZERO and set_time <= approach_time + 0.18:
			return runup_start

	return transition

func attack_runup_start_local(contact_local: Vector3, athlete: AthleteStats) -> Vector3:
	return attack_strategy.attack_runup_start_local(contact_local, athlete)

func _attack_runup_start_local_impl(contact_local: Vector3, athlete: AthleteStats) -> Vector3:
	if athlete == null:
		return contact_local
	if contact_local == Vector3.ZERO:
		return _attack_transition_local(athlete)
	return Vector3(
		min(max(contact_local.x + 4.4 + float(athlete.verticalJump) * 0.9, 4.4), 8.3),
		0.0,
		clamp(contact_local.z, -4.15, 4.15)
	)

func attack_approach_time(from_local: Vector3, runup_start_local: Vector3, athlete: AthleteStats) -> float:
	return attack_strategy.attack_approach_time(from_local, runup_start_local, athlete)

func _attack_approach_time_impl(from_local: Vector3, runup_start_local: Vector3, athlete: AthleteStats) -> float:
	if athlete == null:
		return 0.0
	var speed: float = max(float(athlete.speed), 0.5)
	var jump_buffer: float = 0.24 + max(float(athlete.verticalJump), 0.0) * 0.12
	return from_local.distance_to(runup_start_local) / speed + jump_buffer

func attack_cover_local(athlete: AthleteStats, team_side: float, chosen_option: Dictionary) -> Vector3:
	return attack_strategy.attack_cover_local(athlete, team_side, chosen_option)

func _attack_cover_local_impl(athlete: AthleteStats, team_side: float, chosen_option: Dictionary) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	if chosen_option.is_empty():
		return _attack_cover_base_local(athlete)

	var contact_local := CourtGeometry.to_team_relative(chosen_option.get("contact_position", Vector3.ZERO), team_side)
	if contact_local == Vector3.ZERO:
		return _attack_cover_base_local(athlete)

	var cover_key := _cover_role_bucket(athlete)
	var offset: Vector3 = ATTACK_COVER_OFFSETS.get(cover_key, ATTACK_COVER_OFFSETS["back_middle"])
	var cover_target := Vector3(
		min(contact_local.x + offset.x, 8.2),
		0.0,
		clamp(contact_local.z + offset.z, -4.15, 4.15)
	)
	if athlete.rotationPosition >= 2 and athlete.rotationPosition <= 4:
		cover_target.x = max(cover_target.x, 2.7)
	return cover_target

func defensive_plan_local_target(athlete: AthleteStats, team_side: float, positioning_plan: Dictionary) -> Vector3:
	return block_strategy.defensive_plan_local_target(athlete, team_side, positioning_plan)

func _defensive_plan_local_target_impl(athlete: AthleteStats, team_side: float, positioning_plan: Dictionary) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	for blocker_plan_variant in positioning_plan.get("blockers", []):
		var blocker_plan: Dictionary = blocker_plan_variant
		if blocker_plan.get("athlete") == athlete:
			if blocker_plan.has("start_position"):
				return CourtGeometry.to_team_relative(blocker_plan["start_position"], team_side)
			return _block_start_local(athlete)
	for backcourt_plan_variant in positioning_plan.get("backcourt", []):
		var backcourt_plan: Dictionary = backcourt_plan_variant
		if backcourt_plan.get("athlete") == athlete:
			if backcourt_plan.has("target_position"):
				return CourtGeometry.to_team_relative(backcourt_plan["target_position"], team_side)
			return _backcourt_defence_local(athlete)
	return _block_start_local(athlete) if athlete.rotationPosition >= 2 and athlete.rotationPosition <= 4 else _backcourt_defence_local(athlete)

func score_rotation(rotation:int) -> float:
	var six: Array[AthleteStats] = teamData.courtPlayers if not teamData.courtPlayers.is_empty() else teamData.matchPlayers.slice(0, 6)
	if six.size() < 6:
		return -INF

	var rotated: Array[AthleteStats] = []
	for i in range(6):
		rotated.append(six[(i + rotation) % 6])

	var score: float = 0.0

	if rotated[0].role == SimEnums.Role.Setter \
	or rotated[4].role == SimEnums.Role.Setter \
	or rotated[5].role == SimEnums.Role.Setter:
		score += 1.0

	for i in [0, 4, 5]:
		score += rotated[i].reception * 0.2

	for i in [1, 2, 3]:
		score += rotated[i].spike * 0.2

	return score

func select_starting_lineup(players: Array[AthleteStats]) -> Array[AthleteStats]:
	return lineup_strategy.select_starting_lineup(players)

func _select_starting_lineup_impl(players: Array[AthleteStats]) -> Array[AthleteStats]:
	if players.size() < 6:
		return players.duplicate()

	var requirements: Dictionary = _system_role_requirements(preferred_setter_system)
	var role_keys: Array[String] = []
	for key in requirements.keys():
		role_keys.append(key)

	var pools: Dictionary = _build_role_pools(players, requirements)
	var assignments: Array = []
	_generate_assignments(role_keys, 0, requirements, pools, {}, {}, assignments)

	if assignments.is_empty():
		var fallback: Array[AthleteStats] = players.slice(0, 6)
		_assign_roles_from_system(fallback)
		return fallback

	var best_assignment = assignments[0]
	var best_score: float = -INF

	for assignment in assignments:
		var candidate_lineup: Array[AthleteStats] = _assignment_to_lineup(assignment, role_keys)
		if candidate_lineup.size() != 6:
			continue

		_apply_assignment_roles(assignment)
		candidate_lineup = _apply_system_position_rules(candidate_lineup)
		var candidate_score: float = _score_lineup(candidate_lineup, assignment)

		if candidate_score > best_score:
			best_score = candidate_score
			best_assignment = assignment

	_apply_assignment_roles(best_assignment)
	var best_lineup: Array[AthleteStats] = _assignment_to_lineup(best_assignment, role_keys)
	return _apply_system_position_rules(best_lineup)

func choose_passer_for_ball(
	team_match_data: TeamMatchData,
	ball_position: Vector3,
	team_side: float
) -> AthleteStats:
	return receive_strategy.choose_passer_for_ball(team_match_data, ball_position, team_side)

func _choose_passer_for_ball_impl(
	team_match_data: TeamMatchData,
	ball_position: Vector3,
	team_side: float
) -> AthleteStats:
	var players := _resolve_players(team_match_data)
	if players.is_empty() or team_match_data == null or ball_position == Vector3.ZERO:
		return players[0] if not players.is_empty() else null

	# The receiver is whoever in the reception formation covers the spot the serve lands
	# on. Players without a receiving job (setter, middles) stay out of it.
	# M5d replaces the candidate list with ReceiveServe behaviours.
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

func choose_setter(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	return setting_strategy.choose_setter(team_match_data, _rng)

func _choose_setter_impl(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	return _current_setter_for_match_data(team_match_data)

func choose_attacker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	return attack_strategy.choose_attacker(team_match_data, _rng)

## Fallback when the set analysis found no option: the setter bails out to the high
## outside ball (position 4), then the right side, then the middle, then back row.
func _choose_attacker_impl(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var players := _resolve_players(team_match_data)
	var setter := _current_setter_for_match_data(team_match_data)
	for rotation_position in OUTLET_ATTACK_ORDER:
		for player in players:
			if player == setter or player.role == SimEnums.Role.Libero:
				continue
			if int(player.rotationPosition) == rotation_position:
				return player
	return players[0] if not players.is_empty() else null

func choose_blocker(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	return block_strategy.choose_blocker(team_match_data, _rng)

## Fallback when no planned blocker can reach the attack: the front-row middle, who
## moves to every attack, else the front-row player in the centre, then the right and
## left sides. Back-row players may not block, so there may be nobody.
func _choose_blocker_impl(team_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> AthleteStats:
	var front_row: Array[AthleteStats] = []
	for player in _resolve_players(team_match_data):
		if player.rotationPosition >= 2 and player.rotationPosition <= 4 and player.role != SimEnums.Role.Libero:
			front_row.append(player)
	for player in front_row:
		if player.role == SimEnums.Role.Middle:
			return player
	for rotation_position in FALLBACK_BLOCK_ORDER:
		for player in front_row:
			if int(player.rotationPosition) == rotation_position:
				return player
	return null

func setting_preference_weight_for_attacker(attacker: AthleteStats) -> float:
	return setting_strategy.setting_preference_weight_for_attacker(attacker)

func _setting_preference_weight_for_attacker_impl(attacker: AthleteStats) -> float:
	if attacker == null:
		return 1.0

	var weight: float = 1.0
	var is_front_row := attacker.rotationPosition >= 2 and attacker.rotationPosition <= 4
	weight *= prefer_front_court_sets if is_front_row else prefer_back_court_sets

	if attacker.role == SimEnums.Role.Middle:
		weight *= prefer_middle_sets
	elif attacker.role == SimEnums.Role.Outside or attacker.role == SimEnums.Role.Opposite:
		weight *= prefer_outside_sets

	return max(weight, 0.05)

func choose_serve_plan(server: AthleteStats, _team_match_data: TeamMatchData = null, opponent_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> Dictionary:
	return serve_strategy.choose_serve_plan(server, _team_match_data, opponent_match_data, _rng)

func _choose_serve_plan_impl(server: AthleteStats, _team_match_data: TeamMatchData = null, opponent_match_data: TeamMatchData = null, _rng: RandomNumberGenerator = null) -> Dictionary:
	if server == null:
		return {
			"target": Vector3(8.0, 0.0, 0.0),
			"serve_type": "float",
			"aggression": "moderate",
			"strategy": "target_deep_middle",
			"target_player_name": "",
			"target_player_reception": 0.0
		}

	var rng_to_use: RandomNumberGenerator = _rng if _rng != null else RandomNumberGenerator.new()
	if _rng == null:
		rng_to_use.randomize()

	var target_strategy: String = _weighted_string_choice(_serve_target_weights(), rng_to_use)
	var target_data: Dictionary = _resolve_serve_target(target_strategy, opponent_match_data, rng_to_use)
	var serve_type: String = _weighted_string_choice(_serve_type_weights_for_server(server), rng_to_use)
	var aggression: String = _weighted_string_choice(_serve_aggression_weights_for_server(server, serve_type), rng_to_use)

	return {
		"target": _clamp_serve_target(target_data.get("target", Vector3(8.0, 0.0, 0.0))),
		"serve_type": serve_type,
		"aggression": aggression,
		"strategy": target_strategy,
		"target_player_name": str(target_data.get("target_player_name", "")),
		"target_player_reception": float(target_data.get("target_player_reception", 0.0))
	}

func _resolve_players(team_match_data: TeamMatchData) -> Array[AthleteStats]:
	if team_match_data != null and not team_match_data.court_players.is_empty():
		return team_match_data.court_players
	return teamData.courtPlayers

func _serve_target_weights() -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_TARGET_WEIGHTS.duplicate(true)
	var pressure: float = float(lineup_component_weights.get("serve_pressure", 1.0))

	if pressure >= 1.1:
		weights["target_weakest_receiver"] *= 1.2
		weights["target_seam"] *= 1.15
		weights["target_middle_attacker"] *= 1.15
	elif pressure <= 0.9:
		weights["target_libero"] *= 1.15
		weights["target_deep_middle"] *= 1.2
		weights["target_short_zone"] *= 1.15

	for key in weights.keys():
		if servingStrategies.has(key):
			weights[key] = float(servingStrategies[key])

	return weights

func _serve_type_weights_for_server(server: AthleteStats) -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_TYPE_WEIGHTS.duplicate(true)
	var serve_skill: float = float(server.serve)

	if serve_skill >= 75.0:
		weights["jump"] *= 1.45
		weights["underarm"] *= 0.25
	elif serve_skill >= 55.0:
		weights["jump"] *= 1.15
		weights["float"] *= 1.1
		weights["underarm"] *= 0.45
	else:
		weights["underarm"] *= 1.45
		weights["jump"] *= 0.55

	var configured: Dictionary = servingStrategies.get("serve_types", {})
	for key in weights.keys():
		if configured.has(key):
			weights[key] = float(configured[key])

	return weights

func _serve_aggression_weights_for_server(server: AthleteStats, serve_type: String) -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_AGGRESSION_WEIGHTS.duplicate(true)
	var serve_skill: float = float(server.serve)

	if serve_skill >= 75.0:
		weights["aggressive"] *= 1.35
		weights["safety"] *= 0.7
	elif serve_skill < 50.0:
		weights["safety"] *= 1.35
		weights["aggressive"] *= 0.6

	match serve_type:
		"jump":
			weights["aggressive"] *= 1.2
			weights["safety"] *= 0.75
		"underarm":
			weights["safety"] *= 1.4
			weights["aggressive"] *= 0.35
		"float":
			weights["moderate"] *= 1.1

	var configured: Dictionary = servingStrategies.get("aggression", {})
	for key in weights.keys():
		if configured.has(key):
			weights[key] = float(configured[key])

	return weights

func _resolve_serve_target(strategy: String, opponent_match_data: TeamMatchData, _rng: RandomNumberGenerator) -> Dictionary:
	var rng_to_use: RandomNumberGenerator = _rng if _rng != null else RandomNumberGenerator.new()
	if _rng == null:
		rng_to_use.randomize()

	if opponent_match_data == null:
		return {"target": Vector3(8.0, 0.0, 0.0)}

	var target_player: AthleteStats = null
	var target: Vector3 = Vector3(8.0, 0.0, 0.0)
	var receive_phase := "receive"
	var receive_side := 1.0
	match strategy:
		"target_libero":
			target_player = opponent_match_data.get_libero_on_court()
			if target_player == null:
				target_player = opponent_match_data.get_best_receiver()
		"target_strongest_receiver":
			target_player = opponent_match_data.get_best_receiver()
		"target_middle_attacker":
			target_player = opponent_match_data.get_best_middle_attacker()
		"target_seam":
			var candidates: Array[AthleteStats] = opponent_match_data.get_serve_receive_candidates()
			if candidates.size() >= 2:
				candidates.sort_custom(func(a, b): return a.reception > b.reception)
				var first_pos: Vector3 = opponent_match_data.get_phase_position_for_player(candidates[0], receive_phase, receive_side)
				var second_pos: Vector3 = opponent_match_data.get_phase_position_for_player(candidates[1], receive_phase, receive_side)
				target = (first_pos + second_pos) * 0.5
			else:
				target_player = opponent_match_data.get_worst_receiver()
		"target_short_zone":
			target = Vector3(rng_to_use.randf_range(2.4, 4.4), 0.0, rng_to_use.randf_range(-2.8, 2.8))
		"target_deep_middle":
			target = Vector3(rng_to_use.randf_range(7.4, 8.6), 0.0, rng_to_use.randf_range(-0.8, 0.8))
		_:
			target_player = opponent_match_data.get_worst_receiver()

	if target_player != null:
		target = opponent_match_data.get_phase_position_for_player(target_player, receive_phase, receive_side, target_player, false)
		target += Vector3(
			rng_to_use.randf_range(-0.35, 0.35),
			0.0,
			rng_to_use.randf_range(-0.45, 0.45)
		)

	return {
		"target": _clamp_serve_target(target),
		"target_player_name": _athlete_name(target_player),
		"target_player_reception": float(target_player.reception) if target_player != null else 0.0
	}

func _clamp_serve_target(target: Vector3) -> Vector3:
	return Vector3(
		clamp(target.x, float(SERVE_TARGET_BOUNDS["min_x"]), float(SERVE_TARGET_BOUNDS["max_x"])),
		0.0,
		clamp(target.z, float(SERVE_TARGET_BOUNDS["min_z"]), float(SERVE_TARGET_BOUNDS["max_z"]))
	)

func _serve_defence_setup_local(athlete: AthleteStats) -> Vector3:
	return SERVE_DEFENCE_SETUP_BY_ROTATION.get(int(clamp(athlete.rotationPosition, 1, 6)), Vector3(6.0, 0.0, 0.0))

func defensive_home_local(athlete: AthleteStats) -> Vector3:
	return DEFENSIVE_HOME_BY_ROTATION.get(int(clamp(athlete.rotationPosition, 1, 6)), Vector3(6.4, 0.0, 0.0))

func _receive_layout_local(team_match_data: TeamMatchData, athlete: AthleteStats) -> Vector3:
	var setter_rotation: int = _setter_rotation_position(team_match_data)
	var rotation_index: int = int(clamp(setter_rotation - 1, 0, defaultReceiveRotations.size() - 1))
	var layout: Array = defaultReceiveRotations[rotation_index]
	var athlete_index: int = int(clamp(athlete.rotationPosition - 1, 0, layout.size() - 1))
	if athlete_index < layout.size():
		# The receive layouts are already in real metres.
		return layout[athlete_index]
	return ROTATION_BASE_POSITIONS.get(int(clamp(athlete.rotationPosition, 1, 6)), Vector3(6.0, 0.0, 0.0))

func _setter_rotation_position(team_match_data: TeamMatchData) -> int:
	var setter: AthleteStats = _current_setter_for_match_data(team_match_data)
	if setter != null:
		return int(clamp(setter.rotationPosition, 1, 6))
	return 1

## Who takes the second ball. Movement and the rally both ask here, so the player who
## runs to the setting window is the one who sets. With two setters on court, the
## back-row one sets so all three front-row players can attack (6-2). M5e replaces this
## with SetSecondBall priorities and a reach check.
func _current_setter_for_match_data(team_match_data: TeamMatchData) -> AthleteStats:
	var players: Array[AthleteStats] = _resolve_players(team_match_data)
	if players.is_empty():
		return null
	if preferred_setter_system == SetterSystem.FIXED_POSITION_SETTER:
		return players[int(clamp(fixed_setter_position - 1, 0, players.size() - 1))]

	var front_row_setter: AthleteStats = null
	for athlete in players:
		if athlete.role != SimEnums.Role.Setter:
			continue
		var is_front_row: bool = athlete.rotationPosition >= 2 and athlete.rotationPosition <= 4
		if not is_front_row:
			return athlete
		if front_row_setter == null:
			front_row_setter = athlete
	if front_row_setter != null:
		return front_row_setter
	return _best_player_for_role(players, "setter")

func _setter_window_local(team_match_data: TeamMatchData, athlete: AthleteStats) -> Vector3:
	var window := reception_target_local
	var setter_rotation: int = _setter_rotation_position(team_match_data)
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

func _attack_transition_local(athlete: AthleteStats) -> Vector3:
	match _attack_role_bucket(athlete):
		"outside_left":
			return ATTACK_TRANSITION_BY_ROLE["outside_left"]
		"outside_right":
			return ATTACK_TRANSITION_BY_ROLE["outside_right"]
		"middle":
			return ATTACK_TRANSITION_BY_ROLE["middle"]
		"opposite_front":
			return ATTACK_TRANSITION_BY_ROLE["opposite_front"]
		"back_left":
			return ATTACK_TRANSITION_BY_ROLE["back_left"]
		"back_right":
			return ATTACK_TRANSITION_BY_ROLE["back_right"]
		_:
			return ATTACK_TRANSITION_BY_ROLE["back_middle"]

func _attack_contact_local(athlete: AthleteStats) -> Vector3:
	match _attack_role_bucket(athlete):
		"outside_left":
			return ATTACK_CONTACT_BY_ROLE["outside_left"]
		"outside_right":
			return ATTACK_CONTACT_BY_ROLE["outside_right"]
		"middle":
			return ATTACK_CONTACT_BY_ROLE["middle"]
		"opposite_front":
			return ATTACK_CONTACT_BY_ROLE["opposite_front"]
		"back_left":
			return ATTACK_CONTACT_BY_ROLE["back_left"]
		"back_right":
			return ATTACK_CONTACT_BY_ROLE["back_right"]
		_:
			return ATTACK_CONTACT_BY_ROLE["back_middle"]

func _attack_cover_base_local(athlete: AthleteStats) -> Vector3:
	var transition := _attack_transition_local(athlete)
	var cover_x: float = max(transition.x, 3.7)
	if int(athlete.rotationPosition) < 2 or int(athlete.rotationPosition) > 4:
		cover_x = max(transition.x, 6.3)
	return Vector3(cover_x, 0.0, transition.z * 0.65)

func _block_start_local(athlete: AthleteStats) -> Vector3:
	var rotation_position: int = int(clamp(athlete.rotationPosition, 1, 6))
	match rotation_position:
		4:
			return BLOCK_START_BY_ROLE["left_front"]
		3:
			return BLOCK_START_BY_ROLE["middle_front"]
		2:
			return BLOCK_START_BY_ROLE["right_front"]
		_:
			return defensive_home_local(athlete)

func _backcourt_defence_local(athlete: AthleteStats) -> Vector3:
	return BACKCOURT_DEFENCE_BY_ROTATION.get(int(clamp(athlete.rotationPosition, 1, 6)), defensive_home_local(athlete))

func _shade_toward_ball(base_position: Vector3, ball_local: Vector3, weight: float, max_x: float) -> Vector3:
	if ball_local == Vector3.ZERO:
		return base_position
	return Vector3(
		min(lerp(base_position.x, clamp(ball_local.x, 1.2, max_x), weight), max_x),
		0.0,
		lerp(base_position.z, clamp(ball_local.z, -4.1, 4.1), weight)
	)

func _attack_role_bucket(athlete: AthleteStats) -> String:
	if athlete == null:
		return "back_middle"

	var rotation_position: int = int(clamp(athlete.rotationPosition, 1, 6))
	if athlete.role == SimEnums.Role.Middle:
		return "middle"
	if rotation_position >= 2 and rotation_position <= 4:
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

func _cover_role_bucket(athlete: AthleteStats) -> String:
	if athlete == null:
		return "back_middle"
	var rotation_position: int = int(clamp(athlete.rotationPosition, 1, 6))
	if rotation_position >= 2 and rotation_position <= 4:
		if rotation_position == 4:
			return "front_left"
		if rotation_position == 3:
			return "front_middle"
		return "front_right"
	match rotation_position:
		5:
			return "back_left"
		1:
			return "back_right"
		_:
			return "back_middle"

func _weighted_string_choice(weights: Dictionary, _rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for value in weights.values():
		total += max(0.0, float(value))

	if total <= 0.0:
		for key in weights.keys():
			return str(key)
		return ""

	var roll: float = _rng.randf_range(0.0, total)
	var cumulative: float = 0.0
	for key in weights.keys():
		cumulative += max(0.0, float(weights[key]))
		if roll <= cumulative:
			return str(key)

	for key in weights.keys():
		return str(key)
	return ""

func _athlete_name(player: AthleteStats) -> String:
	if player == null:
		return ""
	return "%s %s" % [player.firstName, player.lastName]


func _system_role_requirements(system: SetterSystem) -> Dictionary:
	match system:
		SetterSystem.TWO_SETTER:
			return TWO_SETTER_REQUIREMENTS
		SetterSystem.FIXED_POSITION_SETTER:
			return ONE_SETTER_REQUIREMENTS
		_:
			return ONE_SETTER_REQUIREMENTS

func _build_role_pools(players: Array[AthleteStats], requirements: Dictionary) -> Dictionary:
	var pools: Dictionary = {}

	for role_key in requirements.keys():
		var scored: Array = []
		for player in players:
			var suitability: float = _score_player_for_role(player, role_key)
			scored.append({"player": player, "score": suitability})

		scored.sort_custom(func(a, b): return a["score"] > b["score"])

		var limit: int = int(ROLE_POOL_LIMITS.get(role_key, int(requirements[role_key]) + 1))
		limit = min(limit, scored.size())

		var pool: Array[AthleteStats] = []
		for i in range(limit):
			pool.append(scored[i]["player"])
		pools[role_key] = pool

	return pools

func _generate_assignments(
	role_keys: Array[String],
	role_index: int,
	requirements: Dictionary,
	pools: Dictionary,
	used_players: Dictionary,
	current_assignment: Dictionary,
	output: Array
) -> void:
	if role_index >= role_keys.size():
		output.append(current_assignment.duplicate(true))
		return

	var role_key: String = role_keys[role_index]
	var required_count: int = int(requirements[role_key])
	var pool = pools.get(role_key, [])
	var combos: Array = []
	_collect_combos(pool, required_count, 0, [], used_players, combos)

	for combo in combos:
		for player in combo:
			used_players[player] = true

		current_assignment[role_key] = combo
		_generate_assignments(role_keys, role_index + 1, requirements, pools, used_players, current_assignment, output)
		current_assignment.erase(role_key)

		for player in combo:
			used_players.erase(player)

func _collect_combos(
	pool: Array[AthleteStats],
	needed: int,
	start_index: int,
	picked: Array,
	used_players: Dictionary,
	output: Array
) -> void:
	if picked.size() == needed:
		output.append(picked.duplicate())
		return

	var remaining_needed: int = needed - picked.size()
	for i in range(start_index, pool.size()):
		if pool.size() - i < remaining_needed:
			break

		var player: AthleteStats = pool[i]
		if used_players.has(player):
			continue

		picked.append(player)
		_collect_combos(pool, needed, i + 1, picked, used_players, output)
		picked.pop_back()

func _assignment_to_lineup(assignment: Dictionary, role_keys: Array[String]) -> Array[AthleteStats]:
	var lineup: Array[AthleteStats] = []
	for role_key in role_keys:
		var role_players: Array = assignment.get(role_key, [])
		for player in role_players:
			lineup.append(player)
	return lineup

func _apply_assignment_roles(assignment: Dictionary) -> void:
	for role_key in assignment.keys():
		var players: Array = assignment[role_key]
		for player in players:
			_assign_role(player, _role_enum_for_key(role_key))

func _apply_system_position_rules(lineup: Array[AthleteStats]) -> Array[AthleteStats]:
	if preferred_setter_system != SetterSystem.FIXED_POSITION_SETTER:
		return lineup

	if lineup.is_empty():
		return lineup

	var target_index: int = int(clamp(fixed_setter_position - 1, 0, lineup.size() - 1))
	var setter_candidate: AthleteStats = _best_player_for_role(lineup, "setter")
	if setter_candidate == null:
		return lineup

	var setter_index := lineup.find(setter_candidate)
	if setter_index == -1:
		return lineup

	if setter_index != target_index:
		var temp: AthleteStats = lineup[target_index]
		lineup[target_index] = lineup[setter_index]
		lineup[setter_index] = temp

	_assign_role(lineup[target_index], SimEnums.Role.Setter)
	return lineup

func _best_player_for_role(players: Array[AthleteStats], role_key: String) -> AthleteStats:
	if players.is_empty():
		return null

	var best: AthleteStats = players[0]
	var best_score: float = _score_player_for_role(best, role_key)
	for player in players:
		var score: float = _score_player_for_role(player, role_key)
		if score > best_score:
			best = player
			best_score = score
	return best

func _score_lineup(lineup: Array[AthleteStats], assignment: Dictionary) -> float:
	var offensive_score: float = 0.0
	var defensive_score: float = 0.0
	var serve_pressure_score: float = 0.0
	var passing_stability_score: float = 0.0
	var blocking_score: float = 0.0
	var role_fit_score: float = 0.0
	var mismatch_penalty: float = 0.0

	for player in lineup:
		offensive_score += player.spike + player.dump * 0.35
		defensive_score += player.reception * 0.7 + player.gameRead * 100.0 * 0.3
		serve_pressure_score += player.serve
		blocking_score += player.block + player.blockHeight * 100.0 * 0.4

	for role_key in assignment.keys():
		for player in assignment[role_key]:
			var fit: float = _score_player_for_role(player, role_key)
			role_fit_score += fit
			mismatch_penalty += max(0.0, 200.0 - fit)

	for player in lineup:
		if player.role == SimEnums.Role.Outside or player.role == SimEnums.Role.Libero or player.role == SimEnums.Role.Setter:
			passing_stability_score += player.reception

	var total_score: float = 0.0
	total_score += offensive_score * lineup_component_weights.get("offence", 1.0)
	total_score += defensive_score * lineup_component_weights.get("defence", 1.0)
	total_score += serve_pressure_score * lineup_component_weights.get("serve_pressure", 1.0)
	total_score += passing_stability_score * lineup_component_weights.get("passing_stability", 1.0)
	total_score += blocking_score * lineup_component_weights.get("blocking", 1.0)
	total_score += role_fit_score * lineup_component_weights.get("role_fit", 1.0)
	total_score -= mismatch_penalty * lineup_component_weights.get("role_mismatch_penalty", 1.0) * 0.05
	return total_score

func _score_player_for_role(player: AthleteStats, role_key: String) -> float:
	var weights: Dictionary = _weights_for_role(role_key)
	var score: float = 0.0
	for attribute_key in weights.keys():
		score += _attribute_value(player, attribute_key) * float(weights[attribute_key])
	return score

func _weights_for_role(role_key: String) -> Dictionary:
	var base = ROLE_ATTRIBUTE_WEIGHTS.get(role_key, {})
	var merged: Dictionary = base.duplicate(true)

	var system_overrides = SYSTEM_ROLE_WEIGHT_MULTIPLIERS.get(preferred_setter_system, {})
	var role_overrides = system_overrides.get(role_key, {})
	for attribute_key in role_overrides.keys():
		merged[attribute_key] = float(merged.get(attribute_key, 1.0)) * float(role_overrides[attribute_key])

	return merged

func _attribute_value(player: AthleteStats, attribute_key: String) -> float:
	match attribute_key:
		"serve":
			return player.serve
		"reception":
			return player.reception
		"set":
			return player.set
		"dump":
			return player.dump
		"spike":
			return player.spike
		"block":
			return player.block
		"stamina":
			return player.stamina * 100.0
		"speed":
			return player.speed * 10.0
		"height":
			return player.height * 100.0
		"verticalJump":
			return player.verticalJump * 100.0
		"spikeHeight":
			return player.spikeHeight * 100.0
		"blockHeight":
			return player.blockHeight * 100.0
		"gameRead":
			return player.gameRead * 100.0
		_:
			return 0.0

## Writes a sim role onto a legacy athlete. `AthleteStats.role` is typed as the legacy
## `Enums.Role`, which the analyser won't accept a `SimEnums.Role` for, so assign through an
## untyped reference. (`athlete.set()` isn't usable: the `set` skill rating hides it.)
## The integer values are identical (see SimEnums); drop this once F4 replaces AthleteStats.
func _assign_role(athlete: AthleteStats, role: SimEnums.Role) -> void:
	var untyped: Variant = athlete
	untyped.role = role

func _role_enum_for_key(role_key: String) -> SimEnums.Role:
	match role_key:
		"setter":
			return SimEnums.Role.Setter
		"middle":
			return SimEnums.Role.Middle
		"outside":
			return SimEnums.Role.Outside
		"opposite":
			return SimEnums.Role.Opposite
		"libero":
			return SimEnums.Role.Libero
		_:
			return SimEnums.Role.UNDEFINED

func _assign_roles_from_system(lineup: Array[AthleteStats]) -> void:
	if lineup.size() < 6:
		return

	var requirements: Dictionary = _system_role_requirements(preferred_setter_system)
	var taken: Dictionary = {}

	for role_key in ["setter", "middle", "outside", "opposite"]:
		var needed: int = int(requirements.get(role_key, 0))
		for _i in range(needed):
			var best := _best_available_for_role(lineup, role_key, taken)
			if best == null:
				continue
			taken[best] = true
			_assign_role(best, _role_enum_for_key(role_key))

func _best_available_for_role(lineup: Array[AthleteStats], role_key: String, taken: Dictionary) -> AthleteStats:
	var best: AthleteStats = null
	var best_score: float = -INF
	for player in lineup:
		if taken.has(player):
			continue
		var score: float = _score_player_for_role(player, role_key)
		if score > best_score:
			best = player
			best_score = score
	return best
