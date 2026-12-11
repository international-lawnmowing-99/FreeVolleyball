class_name PlayerTrack
extends RefCounted

## One court player's movement through a rally, as the movement planner keeps it
## (PlayerMovementPlanner). P2: typed fields rather than a dictionary of string keys, since
## the planner reads and writes them for every player at every contact. Snapshots and the
## replay read the same fields (TeamMatchData.build_phase_context, the timeline's opening).

var team_name: String = ""
var team_side: float = 0.0
var player_key: String = ""
var athlete_key: String = ""
var team_slot: String = ""
var player_name: String = ""
var position: Vector3 = Vector3.ZERO
var goal_position: Vector3 = Vector3.ZERO
var start_position: Vector3 = Vector3.ZERO
var phase: String = ""
var movement_state: String = ""
var movement_intent: String = ""
## "ground" or "runup_jump_recover".
var plan_type: String = "ground"
var plan_start_time: float = 0.0
var expected_arrival_time: float = 0.0
var movement_complete: bool = true
var time_remaining: float = 0.0
var distance_to_goal: float = 0.0
var is_airborne: bool = false
## Set by a ground plan ("shuffle", "run", …; "set" for no move); empty until the first.
var footwork: String = ""
## The last jump's timing and height. A later ground plan leaves them as they were.
var takeoff_time: float = -1.0
var contact_time: float = -1.0
var landing_time: float = -1.0
var jump_height: float = 0.0
## The replay's labelled steps of the current plan (empty unless recording paths).
var substeps: Array = []
## Waypoints [time, x, y, z] of the current plan (M12 change 3); empty unless recording.
## Never changed once made, so snapshots share it.
var path: Array = []
## Whether the planner records paths and substeps for the replay (detail mode).
var record_path: bool = false
## The court the rally is on (F8.1): the planner keeps every goal in its free zone.
var court: CourtGeometry = null

## An independent copy (the rally's opening snapshot keeps one per player).
func copy() -> PlayerTrack:
	var other := PlayerTrack.new()
	other.team_name = team_name
	other.team_side = team_side
	other.player_key = player_key
	other.athlete_key = athlete_key
	other.team_slot = team_slot
	other.player_name = player_name
	other.position = position
	other.goal_position = goal_position
	other.start_position = start_position
	other.phase = phase
	other.movement_state = movement_state
	other.movement_intent = movement_intent
	other.plan_type = plan_type
	other.plan_start_time = plan_start_time
	other.expected_arrival_time = expected_arrival_time
	other.movement_complete = movement_complete
	other.time_remaining = time_remaining
	other.distance_to_goal = distance_to_goal
	other.is_airborne = is_airborne
	other.footwork = footwork
	other.takeoff_time = takeoff_time
	other.contact_time = contact_time
	other.landing_time = landing_time
	other.jump_height = jump_height
	other.substeps = substeps.duplicate(true)
	other.path = path.duplicate(true)
	other.record_path = record_path
	other.court = court
	return other
