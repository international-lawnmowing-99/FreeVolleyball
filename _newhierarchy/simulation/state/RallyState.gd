class_name RallyState
extends RefCounted

const RallyReplayBuilderScript = preload("res://_newhierarchy/simulation/replay/RallyReplayBuilder.gd")

var event_log: RallyEventLog = RallyEventLog.new()

var server:AthleteData
var team_a: TeamData
var team_b: TeamData
var set_number: int = 1
## The match's rules (F8): net height, the deciding set and when ends change in it.
var rules: RulesProfile = RulesProfile.new()

## The court this rally is played on (F8.1): the match's, from its rules.
func court() -> CourtGeometry:
	return rules.court()
## Decisions (M7b). The engine's `_decide`, so attempts can ask too; the first request a
## provider left pending (the rally stops there); the answered requests, in order; and
## whether the server ran out the serve clock.
var decide: Callable
var awaiting_decision: Dictionary = {}
var decisions: Array[Dictionary] = []
var decision_count: int = 0
var serve_clock_expired: bool = false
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
var next_phase:SimEnums.Phase = SimEnums.Phase.PreMatch

## Every ball contact in the rally, blocks included (drives the replay's touch index).
var touch_count: int = 0
## Contacts by the team with the ball since the ball last came to its side. A block touch
## doesn't count, and the count restarts when the ball crosses the net (M2).
var team_touches: int = 0
## Who made the last team contact, for the double-contact rule. Cleared by a block touch,
## since a blocker may play the ball again straight after.
var last_toucher: AthleteData = null
## Attacks so far this rally (the rally-length measure the cap and tests use).
var attack_count: int = 0
## The attack the next dig or cover has to play, kept after the set assessment is reset:
## {"attacker", "spike_skill", "set_difficulty", "block_result"}.
var incoming_attack: Dictionary = {}
## The last attack's whole flight (M2c), so the block can meet it and pass it on:
## {"origin", "velocity", "gravity_scale", "time_to_block", "block_point",
##  "time_to_dig", "dig_point", "landing"}.
var attack_flight: Dictionary = {}
## The flight of the ball now coming down, so the players about to play it can judge where
## it will land (and leave it), and so a ball nobody plays can be landed:
## {"origin", "velocity", "gravity_scale", "now" (seconds into the flight at
##  ball_position), "sender" (who touched it last), "sender_team", "source" ("serve",
##  "attack", "block", "free_ball"), "readability" (0..1), "read_time" (seconds the
##  receiver has had to read it)}. Empty when unknown. PassAttempt reads its difficulty
## from this (M2d).
var incoming_flight: Dictionary = {}
## True when the next dig is the attacking team covering its own ball off the block.
var dig_is_cover: bool = false
var serve_target: Vector3 = Vector3.ZERO
var serve_type: String = ""
var serve_aggression: String = ""
var serve_target_strategy: String = ""
var serve_target_receiver_name: String = ""
## M12 change 6: how the receiving team reads the serve in play: {"reader" (the receiver
## whose ball it looks like), "point" (where they read it will meet them), "in" (whether
## they judge it in)}; empty before the serve or for a fault.
var serve_read: Dictionary = {}
## Whether the planner keeps each player's path as waypoints for the replay (M12): on when
## the rally records detail.
var record_paths: bool = false
var serve_target_reception: float = 0.0
## R2c: what the match log shows (RallyTrace): every choice, read, check and roll. Only
## filled in while `tracing`, which follows the engine's `record_detail`.
var tracing: bool = false
var trace: Array[Dictionary] = []
var ball_position: Vector3 = Vector3.ZERO
var ball_velocity: Vector3 = Vector3.ZERO
var ball_topspin: float = 0.0
var ball_time: float = 0.0
var phase_context: Dictionary = {}
var phase_context_history: Array[Dictionary] = []
var step_messages: Array[String] = []
var last_pass_target: Vector3 = Vector3.ZERO
## Seconds from now until the set's contact (the pass still in the air), for judging
## which hitters can get to their approach in time (M12 change 2); 0 once it is set.
var time_to_set_contact: float = 0.0
## Decision 40: who plays the second ball and how: {"player", "lunge" (0–1, how much of a
## lunge it takes), "free_ball" (true: they play it over rather than set)}; empty until
## a playable first contact.
var second_ball: Dictionary = {}
var set_options: Array[Dictionary] = []
var chosen_set_option: Dictionary = {}
var defensive_positioning_plan: Dictionary = {}
var chosen_blocker: AthleteData = null
var available_blockers: Array[AthleteData] = []
var available_blocker_plans: Array[Dictionary] = []
var movement_time: float = 0.0
## M15: when the window the players are moving in opened (the last touch), who has already
## been planned to the ball that ends it, and what MovementCheck found wrong.
var window_start: float = 0.0
var ball_met_by: AthleteData = null
var movement_faults: Array[Dictionary] = []
## The blocker plans going up for the set in the air (PlayerMovementPlanner._choose_jumpers).
var block_jumpers: Array[Dictionary] = []
var player_tracking_states: Dictionary = {}
var initial_player_tracking_states: Dictionary = {}
## P2: each court player's tracking state by athlete (the same dictionaries as
## player_tracking_states), so the planner finds them without building string keys.
var tracking_by_athlete: Dictionary = {}

var is_terminal: bool = false
var point_winner: TeamData = null

## The team that currently has the ball on its side (it passes, sets and attacks).
var team_with_ball: TeamData
## The team on the other side of the net (it serves or last sent the ball over, then blocks and defends).
var team_without_ball: TeamData
var team_with_ball_match_data: TeamMatchData
var team_without_ball_match_data: TeamMatchData
var rally_over: bool = false

## An Array for a function to append its trace lines to, or null when nothing is traced.
func trace_rows() -> Variant:
	return [] if tracing else null

func court_side_for(team: TeamData) -> float:
	var team_a_side: float = team_a_initial_side
	if rules.is_deciding_set(set_number):
		team_a_side = team_a_fifth_set_side if team_a_fifth_set_side != 0.0 else team_a_initial_side
		if max(team_a_points, team_b_points) >= rules.deciding_set_switch_at:
			team_a_side *= -1.0
	elif set_number % 2 == 0:
		team_a_side *= -1.0

	if team == team_a:
		return team_a_side
	if team == team_b:
		return -team_a_side
	return 1.0

func build_replay_data() -> Dictionary:
	return RallyReplayBuilderScript.build(self)

## The strategy a team plays this rally with: the match's own copy from its
## TeamMatchData (so in-match tactic changes stay match-local), or the team's
## TeamStrategy when the rally has no match data (ad-hoc tools and tests).
func strategy_for(team: TeamData) -> TeamStrategy:
	if team == null:
		return null
	for match_data in [serving_team_match_data, receiving_team_match_data, team_with_ball_match_data, team_without_ball_match_data]:
		if match_data != null and match_data.team == team and match_data.strategy != null:
			return match_data.strategy
	return team.team_strategy

## `team`'s match data, or null for a team that isn't in the match.
func match_data_for(team: TeamData) -> TeamMatchData:
	if team == serving_team:
		return serving_team_match_data
	if team == receiving_team:
		return receiving_team_match_data
	if team == team_without_ball:
		return team_without_ball_match_data
	if team == team_with_ball:
		return team_with_ball_match_data
	return null
