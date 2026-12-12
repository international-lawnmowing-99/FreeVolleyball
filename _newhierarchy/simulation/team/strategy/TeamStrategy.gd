extends Resource
class_name TeamStrategy

## Everything the manager (human or AI) has decided about how the team plays, and the
## single entry point the simulation asks for team decisions.
##
## The settings live here, as exported fields, because the debug UI, `SetPlayAnalysis`,
## saves and the legacy match scenes read them. The logic lives in one module per area,
## each working in team-relative space (see AGENTS.md):
##
## | Module | Decides |
## |---|---|
## | `lineup_strategy` (`TeamLineupStrategy`) | starting six, their positions, starting rotation |
## | `serve_strategy` (`TeamServeStrategy`) | serve target, type and aggression; serving-team setup |
## | `receive_strategy` (`TeamReceiveStrategy`) | receive formation, passer, pass target, post-pass movement |
## | `setting_strategy` (`TeamSettingStrategy`) | who sets, the setting window, set preferences |
## | `attack_strategy` (`TeamAttackStrategy`) | attack spots, run-up, cover, bail-out attacker |
## | `block_strategy` (`TeamBlockStrategy`) | block starts, back-court defence, fallback blocker |
##
## Callers may use the modules directly; the methods below are shortcuts kept for the
## rally engine, movement planner and match data. New decision points belong in the
## module for their area, with a shortcut here only if outside code needs one.

enum SetterSystem {
	ONE_SETTER,
	TWO_SETTER,
	FIXED_POSITION_SETTER
}

var team_data: TeamData
var active_system: TeamSystem

var lineup_strategy: TeamLineupStrategy
var serve_strategy: TeamServeStrategy
var receive_strategy: TeamReceiveStrategy
var setting_strategy: TeamSettingStrategy
var attack_strategy: TeamAttackStrategy
var block_strategy: TeamBlockStrategy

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
## In a 5-1, swap the setter and opposite for a bench setter and opposite while the
## setter is in the front row, so three hitters stay up front (M7, PointBreakStage).
@export var plan_setter_opposite_double_sub: bool = false

@export var default_receive_rotations =  [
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

@export var team_lineup_weight_profile = TeamLineupWeightProfile.new()
@export var free_ball_target:Vector3 = Vector3(4.5, 0, 0)
@export var preferred_setting_weights:Array
@export var preferred_reception_weights:Array
@export var receive_rotations = {
	"default" : default_receive_rotations
}
@export var serving_targets:Array
@export var substitution_tiredness_thresholds:Array

@export var set_option_weights:Array

@export var scheduled_substitutions:Array

# Blocking options
@export var max_commit_distance_from_net = 2

## How the team uses its liberos (M6): which libero plays when receiving and when
## serving, and whom they replace. Null: the AI picks one for the liberos it names.
@export var libero_plan: LiberoPlan
## Liberos the team names when the rules leave it a choice (1 or 2; FIVB makes two
## mandatory for squads over twelve).
@export var libero_count_preference: int = 1
## The libero style the AI builds a plan from when `libero_plan` is null
## (LiberoPlan.STYLES). A manager preference: E4 moves it onto the manager.
@export var libero_style: String = LiberoPlan.STYLE_AUTO
## From the manager's standing orders (E4, seam 7): the opponent run that brings an AI
## timeout, and the jump capacity under which a tired starter is rested.
@export var timeout_after_run: int = 3
@export var rest_tired_below: float = 0.93
## The manager's hidden temperament (E4), for coaches' outbursts on the bench (P6).
@export var coach_temperament: float = 0.5
## E5 (decision 59): 0–1, how much the manager favours prospects when picking the six (1 for
## youth_vs_stars 0, nothing from 0.5 up). TeamLineupStrategy reads it.
@export_range(0.0, 1.0) var youth_lean: float = 0.0
## G5: the manager's chosen libero (an athlete id from the bench), or "" for the best
## libero by role fit. LiberoReplacement.designate puts them first.
@export var libero_choice: String = ""
## The dog shot (M3), a team tactic: the share of easy serves the receiver sends straight
## back over on the first contact instead of passing to the setter. 0 never.
@export_range(0.0, 1.0) var dog_shot_rate: float = 0.0
## Decision 40(a): how much of a lunge the setter takes on to reach the second ball: 0
## sets only balls they get to on their feet, 1 dives for anything in reach. Beyond it the
## fallback chain takes the ball.
@export_range(0.0, 1.0) var setter_chase: float = 0.6
## Decision 40(b): who takes the second ball when the setter can't, in order: "libero"
## (the acting libero), "standing_setter" (the nearest other player who can set it on their
## feet), "anyone" (whoever can play it). The chain always ends with a free ball over.
@export var setter_fallback: Array[String] = ["libero", "standing_setter", "anyone"]
@export var player_to_libero_serve = []
@export var player_to_libero_receive = []

# need to store each player, each of their strategies against each known opposition, and a default, and whether this overrides all others
@export var serving_strategies:Dictionary = {}

## Where the team aims its serve-receive pass (and where the setter releases to).
@export var reception_target_local: Vector3 = Vector3(1.7, 0.0, 0.0)

func _init(_teamData: TeamData = null) -> void:
	team_data = _teamData
	lineup_strategy = TeamLineupStrategy.new(self)
	serve_strategy = TeamServeStrategy.new(self)
	receive_strategy = TeamReceiveStrategy.new(self)
	setting_strategy = TeamSettingStrategy.new(self)
	attack_strategy = TeamAttackStrategy.new(self)
	block_strategy = TeamBlockStrategy.new(self)

## Stores the team's role system, which lineups and rallies are played with.
func configure_system(system: TeamSystem) -> void:
	active_system = system

## The system the team plays: its active system, except that the debug UI's two-setter
## choice turns the built-in 5-1 into the built-in 6-2. Lineup selection and the rally
## must agree on it, so both ask here.
func playing_system() -> TeamSystem:
	var system: TeamSystem = active_system
	if system == null and team_data != null:
		system = team_data.active_system
	if system == null:
		system = _builtin("five_one")
	if preferred_setter_system == SetterSystem.TWO_SETTER and system.id == RoleTemplates.FIVE_ONE_ID:
		system = _builtin("six_two")
	system.initialise_default_roles()
	return system

var _builtin_systems := {}

func _builtin(name: String) -> TeamSystem:
	if not _builtin_systems.has(name):
		_builtin_systems[name] = RoleTemplates.six_two_system() if name == "six_two" else RoleTemplates.five_one_system()
	return _builtin_systems[name]

## G4.2: the spot the setter sets from and the team passes to, team-relative: the playing
## system's setter target (a tactical position the system editor can move). Its default
## is `reception_target_local`'s, so a system nobody edited plays as before.
func setter_target_local() -> Vector3:
	var system := playing_system()
	return system.tactical_positions.setter_target if system.tactical_positions != null else reception_target_local

## The six players on court: from the match data when there is one (it rotates), else
## the team's own court list.
func players_for(team_match_data: TeamMatchData) -> Array[AthleteData]:
	if team_match_data != null and not team_match_data.court_players.is_empty():
		return team_match_data.court_players
	return team_data.court_players

## Where a player stands in a rally phase, in team-relative space. Each phase asks the
## module that owns it. `highlighted_player` is the one playing the ball in that phase
## (the server, the setter or the hitter).
func phase_local_target(
	athlete: AthleteData,
	team_match_data: TeamMatchData,
	phase: String,
	highlighted_player: AthleteData = null,
	_has_ball_control: bool = false
) -> Vector3:
	if athlete == null:
		return Vector3.ZERO

	var is_highlighted: bool = athlete == highlighted_player
	match phase:
		"serve":
			if is_highlighted:
				return serve_strategy.server_local(athlete)
			return serve_strategy.serve_defence_setup_local(athlete, team_match_data)
		"serve_hit":
			if is_highlighted:
				return serve_strategy.server_local(athlete)
			return serve_strategy.serve_hit_local(athlete, team_match_data)
		"receive":
			return receive_strategy.receive_layout_local(team_match_data, athlete)
		"set":
			if is_highlighted or _is_primary_setter(team_match_data, athlete):
				return setting_strategy.setter_window_local(team_match_data, athlete)
			return attack_strategy.attack_transition_local(athlete, team_match_data)
		"attack":
			if is_highlighted:
				return attack_strategy.attack_contact_local(athlete, team_match_data)
			return attack_strategy.attack_cover_base_local(athlete, team_match_data)
		"block":
			return block_strategy.block_phase_local(athlete, team_match_data)
	return CourtCoordinateSystem.ROTATION_ANCHORS.get(int(clamp(athlete.rotation_position, 1, 6)), Vector3(6.0, 0.0, 0.0))

## Whether the player's role makes them a primary setter, who heads for the setting
## window while the ball is set (both setters in a 6-2, as before M5e).
static func _is_primary_setter(team_match_data: TeamMatchData, athlete: AthleteData) -> bool:
	var set_priority := int(RoleResolver.behaviours_for(team_match_data, athlete, PlayerRoleException.Phase.RECEIVE).set_priority)
	return set_priority == PlayerRoleDefinition.SetPriority.PRIMARY

# Shortcuts to the modules.

func choose_starting_rotation() -> int:
	return lineup_strategy.choose_starting_rotation()

func select_starting_lineup(players: Array[AthleteData]) -> Array[AthleteData]:
	return lineup_strategy.select_starting_lineup(players)

func choose_serve_plan(server: AthleteData, team_match_data: TeamMatchData = null, opponent_match_data: TeamMatchData = null, rng: RandomNumberGenerator = null) -> Dictionary:
	return serve_strategy.choose_serve_plan(server, team_match_data, opponent_match_data, rng)

func choose_passer_for_ball(team_match_data: TeamMatchData, ball_position: Vector3, team_side: float) -> AthleteData:
	return receive_strategy.choose_passer_for_ball(team_match_data, ball_position, team_side)

func reception_target_for_side(team_side: float) -> Vector3:
	return receive_strategy.reception_target_for_side(team_side)

func receive_transition_local(
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	team_side: float,
	pass_target_world: Vector3 = Vector3.ZERO,
	chosen_option: Dictionary = {},
	phase: int = PlayerRoleException.Phase.RECEIVE
) -> Vector3:
	return receive_strategy.receive_transition_local(team_match_data, athlete, team_side, pass_target_world, chosen_option, phase)

func choose_setter(team_match_data: TeamMatchData = null, rng: RandomNumberGenerator = null, first_contact: AthleteData = null) -> AthleteData:
	return setting_strategy.choose_setter(team_match_data, rng, first_contact)

func setting_preference_weight_for_attacker(attacker: AthleteData, team_match_data: TeamMatchData = null) -> float:
	return setting_strategy.setting_preference_weight_for_attacker(attacker, team_match_data)

func choose_attacker(team_match_data: TeamMatchData = null, rng: RandomNumberGenerator = null) -> AthleteData:
	return attack_strategy.choose_attacker(team_match_data, rng)

func attack_runup_start_local(contact_local: Vector3, athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	return attack_strategy.attack_runup_start_local(contact_local, athlete, team_match_data)

func attack_approach_time(from_local: Vector3, runup_start_local: Vector3, athlete: AthleteData) -> float:
	return attack_strategy.attack_approach_time(from_local, runup_start_local, athlete)

func attack_cover_local(athlete: AthleteData, team_side: float, chosen_option: Dictionary, team_match_data: TeamMatchData = null) -> Vector3:
	return attack_strategy.attack_cover_local(athlete, team_side, chosen_option, team_match_data)

func choose_blocker(team_match_data: TeamMatchData = null, rng: RandomNumberGenerator = null) -> AthleteData:
	return block_strategy.choose_blocker(team_match_data, rng)

func defensive_plan_local_target(athlete: AthleteData, team_side: float, positioning_plan: Dictionary, team_match_data: TeamMatchData = null) -> Vector3:
	return block_strategy.defensive_plan_local_target(athlete, team_side, positioning_plan, team_match_data)
