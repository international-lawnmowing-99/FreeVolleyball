class_name RallyState
extends RefCounted
const Enums = preload("res://Scripts/World/Enums.gd")

const RallyReplayBuilderScript = preload("res://_newhierarchy/simulation/replay/RallyReplayBuilder.gd")

var event_log: RallyEventLog = RallyEventLog.new()

var server:AthleteStats
var team_a: TeamData
var team_b: TeamData
var set_number: int = 1
var team_a_points: int = 0
var team_b_points: int = 0
var team_a_initial_side: float = -1.0
var team_a_fifth_set_side: float = 0.0
var serving_team: TeamData
var receiving_team: TeamData
var serving_team_match_data: TeamMatchData
var receiving_team_match_data: TeamMatchData
var current_team: TeamData

var rally_number: int
var next_phase:Enums.Phase = Enums.Phase.PreMatch

var touch_count: int = 0
var serve_execution: float = 0.5
var serve_receive_difficulty: float = 0.5
var serve_target: Vector3 = Vector3.ZERO
var serve_type: String = ""
var serve_aggression: String = ""
var serve_target_strategy: String = ""
var serve_target_receiver_name: String = ""
var serve_target_reception: float = 0.0
var ball_position: Vector3 = Vector3.ZERO
var ball_velocity: Vector3 = Vector3.ZERO
var ball_topspin: float = 0.0
var ball_time: float = 0.0
var phase_context: Dictionary = {}
var phase_context_history: Array[Dictionary] = []
var step_messages: Array[String] = []
var last_pass_target: Vector3 = Vector3.ZERO
var set_options: Array[Dictionary] = []
var chosen_set_option: Dictionary = {}
var defensive_positioning_plan: Dictionary = {}
var chosen_blocker: AthleteStats = null
var available_blockers: Array[AthleteStats] = []
var available_blocker_plans: Array[Dictionary] = []
var movement_time: float = 0.0
var player_tracking_states: Dictionary = {}
var initial_player_tracking_states: Dictionary = {}

var is_terminal: bool = false
var point_winner: TeamData = null

## The team that currently has the ball on its side (it passes, sets and attacks).
var team_with_ball: TeamData
## The team on the other side of the net (it serves or last sent the ball over, then blocks and defends).
var team_without_ball: TeamData
var team_with_ball_match_data: TeamMatchData
var team_without_ball_match_data: TeamMatchData
var rally_over: bool = false

func court_side_for(team: TeamData) -> float:
	var team_a_side: float = team_a_initial_side
	if set_number >= 2 and set_number <= 4 and set_number % 2 == 0:
		team_a_side *= -1.0
	elif set_number >= 5:
		team_a_side = team_a_fifth_set_side if team_a_fifth_set_side != 0.0 else team_a_initial_side
		if max(team_a_points, team_b_points) >= 8:
			team_a_side *= -1.0

	if team == team_a:
		return team_a_side
	if team == team_b:
		return -team_a_side
	return 1.0

func build_replay_data() -> Dictionary:
	return RallyReplayBuilderScript.build(self)
