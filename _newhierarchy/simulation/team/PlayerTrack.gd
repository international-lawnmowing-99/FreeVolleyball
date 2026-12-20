class_name PlayerTrack
extends RefCounted

## One court player's movement through a rally, as the movement planner keeps it
## (PlayerMovementPlanner). P2: typed fields rather than a dictionary of string keys, since
## the planner reads and writes them for every player at every contact. Snapshots and the
## replay read the same fields (TeamMatchData.build_phase_context, the timeline's opening).
## Fields that start at their type's default (empty, zero, false, null) have no initialiser:
## the planner makes about 24 tracks a rally, and each initialiser runs for every one (P2).

var team_name: String
var team_side: float
var player_key: String
var athlete_key: String
var team_slot: String
var player_name: String
var position: Vector3
var goal_position: Vector3
var start_position: Vector3
var phase: String
var movement_state: String
var movement_intent: String
## "ground" or "runup_jump_recover".
var plan_type: String = "ground"
var plan_start_time: float
var expected_arrival_time: float
var movement_complete: bool = true
var time_remaining: float
var distance_to_goal: float
var is_airborne: bool
## Set by a ground plan ("shuffle", "run", …; "set" for no move); empty until the first.
var footwork: String
## The last jump's timing and height. A later ground plan leaves them as they were.
var takeoff_time: float = -1.0
var contact_time: float = -1.0
var landing_time: float = -1.0
var jump_height: float
## Waypoints [time, x, y, z] of the current plan (M12 change 3); empty unless recording.
## Never changed once made, so snapshots share it.
var path: Array = []
## Whether the planner records paths and substeps for the replay (detail mode).
var record_path: bool
## The court the rally is on (F8.1): the planner keeps every goal in its free zone.
var court: CourtGeometry
## M15: where the player's plans have them at any time, and the same as it stood when the
## current window opened, before this window's plan: a player who turns out to play the ball
## is planned again from there.
var motion: PlayerMotion
var window_motion: PlayerMotion
## The hit a hitter's approach is planned for (-1 when there is none), and when the run-up to
## it begins.
var approach_contact: Vector3
var approach_time: float = -1.0
var runup_time: float
## The player's entry in the last recorded snapshot, so a plan made again for this window can
## correct it (RallyRecorder). Empty unless recording.
var snapshot: Dictionary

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
	other.path = path.duplicate(true)
	other.record_path = record_path
	other.court = court
	other.motion = motion
	other.window_motion = window_motion
	other.approach_contact = approach_contact
	other.approach_time = approach_time
	other.runup_time = runup_time
	return other
