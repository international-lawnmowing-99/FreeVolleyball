class_name PlayerMovementPlanner
extends RefCounted


const GRAVITY: float = BallFlight.GRAVITY
const SERVICE_LINE_BUFFER: float = 0.12
const NET_BUFFER: float = 0.1
## How far from the net, on their own side, a blocker's body is at the top of the jump.
const BLOCK_HANDS_FROM_NET: float = 0.25

static func initialise_rally_tracking(ctx: RallyState) -> void:
	ctx.movement_time = 0.0
	ctx.player_tracking_states = {}
	ctx.tracking_by_athlete = {}
	_initialise_team_tracking(ctx, ctx.serving_team_match_data, ctx.court_side_for(ctx.serving_team), true)
	_initialise_team_tracking(ctx, ctx.receiving_team_match_data, ctx.court_side_for(ctx.receiving_team), false)
	ctx.initial_player_tracking_states = _duplicate_tracking_snapshot(ctx.player_tracking_states)

## R2b.2: off-ball players keep at least this far from each team-mate's goal (metres), so
## two of them never share a spot. Their role targets can coincide (a base cover position by
## role, two players with the same cover bucket, a clamp at the court's edge).
const MIN_TEAMMATE_SPACING: float = 1.0
## The ground moves that may be nudged apart: nobody playing the ball, hitting or blocking.
const SPREADABLE_STATES := {"coverage_balance": true, "off_ball_adjust": true, "attack_cover": true,
	"defence_after_block": true, "defensive_read": true, "readjust": true, "recover_from_pass": true}
## Team-relative court a nudged goal stays in: off the net and inside the lines.
const SPREAD_MIN_X: float = 0.5
const SPREAD_MAX_X: float = 8.5
const SPREAD_MAX_Z: float = 4.3

## How each rally phase moves the players (_plan_team_phase). NONE: a first contact
## nobody played, which leaves everyone where they are; OTHER: everyone readjusts.
enum PhaseKind { NONE, SERVE, FIRST_CONTACT, SET, ATTACK, BLOCK, OTHER }
const PHASE_KINDS := {
	"serve": PhaseKind.SERVE,
	"receive": PhaseKind.FIRST_CONTACT,
	"dig": PhaseKind.FIRST_CONTACT,
	"set": PhaseKind.SET,
	"attack": PhaseKind.ATTACK,
	"block": PhaseKind.BLOCK,
}

## No window start given: the plan's own start is the window's.
const NO_WINDOW: float = -1.0e9
## Seconds between the waypoints of a recorded path.
const PATH_STEP: float = 0.15
## M14: seconds over which a plan's speed at a moment is measured.
const VELOCITY_SAMPLE: float = 0.05

## The player's path through the window from `from_time` to `to_time`, as waypoints
## [time, x, y, z] every PATH_STEP and at the end, for the replay to follow (M12 change 3).
## Only when the rally records detail (the state's "record_path"). A path is never changed
## once made (a new plan makes a new one), so snapshots share it rather than copy it.
static func _record_path(state: PlayerTrack, at: Callable, from_time: float, to_time: float) -> void:
	if not state.record_path or to_time <= from_time:
		state.path = []
		return
	var path: Array = []
	var time: float = from_time
	while time < to_time:
		var point: Vector3 = at.call(time)
		path.append([time, point.x, point.y, point.z])
		time += PATH_STEP
	var last: Vector3 = at.call(to_time)
	path.append([to_time, last.x, last.y, last.z])
	state.path = path

## M12 change 1: puts `athlete` at the contact they just made (on the ground below it), so
## their plan for the window that led to it ends there. Returns whether they are tracked.
static func place_at_contact(ctx: RallyState, athlete: AthleteData, contact: Vector3) -> bool:
	var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if state == null:
		return false
	state.position = Vector3(contact.x, 0.0, contact.z)
	# M14: they played it standing there; the next plan sets off from it.
	state.motion = Callable()
	state.movement_complete = true
	return true

static func advance_phase(
	ctx: RallyState,
	phase: String,
	source_team: TeamData,
	target_team: TeamData,
	outcome: AttemptOutcome,
	end_time: float
) -> void:
	if ctx.player_tracking_states.is_empty():
		initialise_rally_tracking(ctx)

	var start_time: float = ctx.movement_time
	_plan_team_phase(ctx, phase, source_team, ctx.match_data_for(source_team), ctx.court_side_for(source_team), outcome, start_time, end_time, true)
	_plan_team_phase(ctx, phase, target_team, ctx.match_data_for(target_team), ctx.court_side_for(target_team), outcome, start_time, end_time, false)
	ctx.movement_time = end_time

static func _initialise_team_tracking(ctx: RallyState, team_match_data: TeamMatchData, team_side: float, is_serving_team: bool) -> void:
	if team_match_data == null:
		return

	# P2: the server and the court once for the team, not for every player.
	var server: AthleteData = team_match_data.get_server() \
		if is_serving_team and not team_match_data.court_players.is_empty() else null
	var court: CourtGeometry = ctx.court()
	for athlete in team_match_data.court_players:
		var keys: PackedStringArray = team_match_data.keys_for(athlete)
		var player_key: String = keys[0]
		var key: String = keys[1]
		var serves: bool = is_serving_team and athlete == server
		var start_position: Vector3 = team_match_data.get_phase_position_for_player(
			athlete,
			"serve_hit" if is_serving_team else "receive",
			team_side,
			athlete if serves else null,
			serves
		)

		var state := _new_track(ctx, team_match_data, athlete, team_side, start_position, player_key, court)
		state.phase = "serve_setup" if is_serving_team else "receive_setup"
		state.movement_intent = "pre_serve_shape" if is_serving_team else "serve_receive_shape"

		if serves:
			_apply_serve_setup_state(state, athlete, team_side, ctx)
		ctx.player_tracking_states[key] = state
		ctx.tracking_by_athlete[athlete] = state

static func _plan_team_phase(
	ctx: RallyState,
	phase: String,
	team: TeamData,
	team_match_data: TeamMatchData,
	team_side: float,
	outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if team == null or team_match_data == null:
		return

	# P2: the phase is told apart once for the team rather than for every player, and the
	# spreading below reads the same tracks, so they are found once here.
	var kind: int = PHASE_KINDS.get(phase, PhaseKind.OTHER)
	# One first-contact action (M2d). A ball played moves players like a reception; one
	# nobody reached, or a faulted contact, leaves them where they are.
	if kind == PhaseKind.FIRST_CONTACT and not outcome.metadata.has("reception_target"):
		kind = PhaseKind.NONE
	var states: Array[PlayerTrack] = []
	for athlete in team_match_data.court_players:
		var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
		if state == null:
			state = _ensure_tracking_state(ctx, team_match_data, athlete, team_side)
		states.append(state)
		match kind:
			PhaseKind.NONE:
				pass
			PhaseKind.SERVE:
				_plan_serve_phase(ctx, team_match_data, athlete, state, team_side, outcome, start_time, end_time, is_source_team)
			PhaseKind.FIRST_CONTACT:
				_plan_receive_phase(ctx, team_match_data, athlete, state, team_side, outcome, start_time, end_time, is_source_team)
			PhaseKind.SET:
				_plan_set_phase(ctx, team_match_data, athlete, state, team_side, outcome, start_time, end_time, is_source_team)
			PhaseKind.ATTACK:
				_plan_attack_phase(ctx, team_match_data, athlete, state, team_side, outcome, start_time, end_time, is_source_team)
			PhaseKind.BLOCK:
				_plan_block_phase(ctx, team_match_data, athlete, state, team_side, outcome, start_time, end_time, is_source_team)
			_:
				var target_position: Vector3 = team_match_data.get_phase_position_for_player(athlete, "receive", team_side)
				_apply_ground_plan(state, athlete, target_position, phase, "readjust", "rally_balance", start_time, end_time)
	_spread_team_goals(team_match_data, states, team_side, start_time, end_time)

## R2b.2: an off-ball player whose goal is within MIN_TEAMMATE_SPACING of a team-mate's
## (taken in court order, ball players and hitters first) moves to the nearest spot that
## isn't, in the team's own space so both ends mirror, and their move is planned again.
static func _spread_team_goals(team_match_data: TeamMatchData, states: Array[PlayerTrack], team_side: float,
		start_time: float, end_time: float) -> void:
	# P2: which goals may move, and where each goal is (on the ground), worked out in the
	# loops: this runs for both teams at every contact, and nearly always moves nobody.
	# `states` are the court players' tracks in court order (_plan_team_phase).
	var claimed: Array[Vector3] = []
	var movable: Array[int] = []
	for index in range(states.size()):
		var state: PlayerTrack = states[index]
		if state.plan_type == "ground":
			if SPREADABLE_STATES.has(state.movement_state):
				movable.append(index)
			else:
				claimed.append(Vector3(state.goal_position.x, 0.0, state.goal_position.z))
		else:
			claimed.append(Vector3(state.position.x, 0.0, state.position.z))
	for index in movable:
		var state: PlayerTrack = states[index]
		var goal := Vector3(state.goal_position.x, 0.0, state.goal_position.z)
		# The usual case, clear of everyone, checked here rather than through _clear_of.
		var clear := true
		for other in claimed:
			if Vector2(goal.x - other.x, goal.z - other.z).length() < MIN_TEAMMATE_SPACING:
				clear = false
				break
		if clear:
			claimed.append(goal)
			continue
		var local := CourtGeometry.to_team_relative(goal, team_side)
		var best := local
		var best_move := INF
		for dx in [0.0, -1.0, 1.0]:
			for dz in [-2.0, -1.0, 1.0, 2.0, 0.0]:
				var candidate := Vector3(clampf(local.x + dx * MIN_TEAMMATE_SPACING, SPREAD_MIN_X, SPREAD_MAX_X), 0.0,
					clampf(local.z + dz * MIN_TEAMMATE_SPACING, -SPREAD_MAX_Z, SPREAD_MAX_Z))
				var world_candidate := CourtGeometry.to_world(candidate, team_side)
				var move := candidate.distance_to(local)
				if move > 0.0 and move < best_move - 0.0001 and _clear_of(world_candidate, claimed):
					best = candidate
					best_move = move
		if best_move == INF:
			claimed.append(goal)
			continue
		var new_goal := CourtGeometry.to_world(best, team_side)
		var athlete: AthleteData = team_match_data.court_players[index]
		state.position = state.start_position
		state.motion = state.prior_motion
		state.movement_complete = state.prior_still
		_apply_ground_plan(state, athlete, new_goal, state.phase, state.movement_state,
			state.movement_intent, start_time, end_time)
		claimed.append(new_goal)

static func _clear_of(point: Vector3, others: Array[Vector3]) -> bool:
	for other in others:
		if Vector2(point.x - other.x, point.z - other.z).length() < MIN_TEAMMATE_SPACING:
			return false
	return true

static func _plan_serve_phase(
	ctx: RallyState,
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	state: PlayerTrack,
	team_side: float,
	_outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if is_source_team and athlete == ctx.server:
		# M12 change 5: the toss, run-up and jump are planned backwards from the serve's
		# contact, which is the rally's time zero (the ball leaves the hand then), so they
		# happen before it; the server lands and moves into the court during the flight.
		var serve_plan: Dictionary = _build_serve_motion_plan(ctx, athlete, team_side, _outcome)
		var runup_time: float = MovementModel.cover_time(athlete, (serve_plan["start_position"] as Vector3).distance_to(serve_plan["takeoff_position"]))
		var peak_time: float = sqrt(maxf(2.0 * GRAVITY * maxf(float(serve_plan["jump_height"]), 0.01), 0.0)) / GRAVITY
		_apply_jump_recovery_plan(
			state,
			athlete,
			serve_plan["start_position"],
			serve_plan["takeoff_position"],
			serve_plan["contact_position"],
			serve_plan["landing_position"],
			serve_plan["recovery_position"],
			serve_plan["jump_height"],
			"serve",
			"serve_sequence",
			"serve_and_recover",
			start_time - runup_time - peak_time,
			end_time,
			start_time
		)
		# The rally's opening snapshot shows the server at the contact.
		var key: String = team_match_data.keys_for(athlete)[1]
		if ctx.initial_player_tracking_states.has(key):
			var opening: PlayerTrack = (ctx.initial_player_tracking_states[key] as PlayerTrack).copy()
			opening.position = serve_plan["contact_position"]
			opening.movement_state = "serve_contact"
			ctx.initial_player_tracking_states[key] = opening
		return

	if is_source_team:
		var defensive_home: Vector3 = _defensive_target(team_match_data, athlete, team_side)
		_apply_ground_plan(state, athlete, defensive_home, "serve", "serve_cover", "transition_to_defence", start_time, end_time)
		return

	# M12 change 6: the receiver whose ball it looks like moves on their read of the serve,
	# and only if they judge it in; one who reads it out stays in shape and lets it go.
	var is_target_receiver: bool = ctx.serve_read.get("reader") == athlete
	var receive_target: Vector3
	var movement_state := "receive_shape"
	var movement_intent := "serve_receive_positioning"
	if _receive_preparation(team_match_data, athlete) == PlayerRoleDefinition.Preparation.SET_SECOND_BALL:
		receive_target = _setter_window_target(team_match_data, athlete, team_side)
		movement_state = "setter_release"
		movement_intent = "beat_ball_to_window"
	elif is_target_receiver and bool(ctx.serve_read.get("in", true)):
		var read_point: Vector3 = ctx.serve_read["point"]
		receive_target = Vector3(read_point.x, 0.0, read_point.z)
		movement_state = "track_serve_read"
		movement_intent = "receive_first_ball"
	elif is_target_receiver:
		receive_target = state.position
		movement_state = "judge_out"
		movement_intent = "let_it_go"
	else:
		receive_target = _receive_transition_target(team_match_data, athlete, team_side, Vector3.ZERO, {})
		movement_state = "transition_shape"
		movement_intent = "unfold_sideout_pattern"
	_apply_ground_plan(
		state,
		athlete,
		receive_target,
		"serve",
		movement_state,
		movement_intent,
		start_time,
		end_time
	)

static func _plan_receive_phase(
	ctx: RallyState,
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	state: PlayerTrack,
	team_side: float,
	outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if is_source_team and outcome.actor == athlete:
		# M12 change 4: the passer plays the ball where it met them and recovers into
		# transition from there, rather than running after the pass.
		var incoming: Dictionary = outcome.metadata.get("incoming_ball", {})
		var contact: Vector3 = VectorData.from_dict(incoming.get("position", {}), state.position)
		state.position = Vector3(contact.x, 0.0, contact.z)
		state.motion = Callable()
		state.movement_complete = true
		# M14: a passer who is a hitter goes into their own approach.
		var passer_option: Dictionary = _own_option(ctx, athlete)
		if _approaches(passer_option):
			_approach_plan(state, athlete, team_match_data, team_side, passer_option["contact_position"],
				end_time + float(passer_option.get("set_time", 0.0)), "receive", start_time, end_time)
			return
		var recovery: Vector3 = _receive_transition_target(team_match_data, athlete, team_side, ctx.last_pass_target,
			ctx.chosen_set_option)
		_apply_ground_plan(state, athlete, recovery, "receive", "recover_from_pass", "transition_after_pass", start_time, end_time)
		return

	if is_source_team:
		if athlete == ctx.second_ball.get("player"):
			# Decision 40 with M12 change 1: whoever plays the second ball goes to where the
			# pass is actually going, not to the planned setting window.
			var pass_target: Vector3 = VectorData.from_dict(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
			_apply_ground_plan(state, athlete, Vector3(pass_target.x, 0.0, pass_target.z), "receive", "chase_second_ball",
				"free_ball_over" if bool(ctx.second_ball.get("free_ball", false)) else "set_the_ball", start_time, end_time)
			return
		# Every hitter with a set option gets ready for it (M14: not only the one the setter
		# will choose, which nobody on court knows yet). The approach may start before the
		# set (M12): planned backwards from the hit, a set's flight after this window ends.
		var own_option: Dictionary = _own_option(ctx, athlete)
		if _approaches(own_option):
			_approach_plan(state, athlete, team_match_data, team_side, own_option["contact_position"],
				end_time + float(own_option.get("set_time", 0.0)), "receive", start_time, end_time)
			return
		# P2: worked out only for the players who go there (not the second ball's or the hitter's).
		var transition_target: Vector3 = _receive_transition_target(team_match_data, athlete, team_side,
			ctx.last_pass_target, ctx.chosen_set_option)
		var releases := _receive_preparation(team_match_data, athlete) == PlayerRoleDefinition.Preparation.SET_SECOND_BALL
		var movement_state: String = "transition_to_set" if releases else "transition_to_attack"
		var movement_intent: String = "setter_window" if releases else "attack_timing"
		if athlete != ctx.chosen_set_option.get("attacker", null) and not releases:
			movement_state = "coverage_balance"
			movement_intent = "preserve_transition_spacing"
		_apply_ground_plan(state, athlete, transition_target, "receive", movement_state, movement_intent, start_time, end_time)
		return

	var defensive_target: Vector3 = _defensive_target(team_match_data, athlete, team_side)
	_apply_ground_plan(state, athlete, defensive_target, "receive", "defensive_read", "read_sideout_shape", start_time, end_time)

## A hitter's approach, planned backwards from the attack's contact at `contact_time`
## (M12 changes 1 and 2): take-off a jump's rise before it, the run-up (MovementModel)
## before that. Until the run-up must begin, the hitter makes for the run-up start and
## waits there; after, they are on the run-up or in the air.
static func _approach_plan(state: PlayerTrack, athlete: AthleteData, team_match_data: TeamMatchData, team_side: float,
		contact_position: Vector3, contact_time: float, phase: String, start_time: float, end_time: float) -> void:
	var geometry: Dictionary = _build_attack_geometry(state.position, contact_position, team_side, athlete, team_match_data)
	var runup_start: Vector3 = geometry["runup_start"]
	var runup_time: float = MovementModel.cover_time(athlete, runup_start.distance_to(geometry["takeoff_position"]))
	var peak_time: float = sqrt(maxf(2.0 * GRAVITY * maxf(float(geometry["jump_height"]), 0.01), 0.0)) / GRAVITY
	var runup_begins: float = contact_time - runup_time - peak_time
	if end_time <= runup_begins:
		_apply_ground_plan(state, athlete, runup_start, phase, "approach_preparation", "attack_runup_start", start_time, end_time, false)
		return
	_apply_jump_recovery_plan(state, athlete, runup_start, geometry["takeoff_position"], geometry["contact_position"],
		geometry["landing_position"], geometry["landing_position"], geometry["jump_height"], phase, "attack_approach",
		"arrive_at_contact", runup_begins, end_time, start_time)

## M14: the hitter's own set option this rally (one per hitter), or {}.
static func _own_option(ctx: RallyState, athlete: AthleteData) -> Dictionary:
	for option in ctx.set_options:
		if option.get("attacker", null) == athlete:
			return option
	return {}

static func _approaches(option: Dictionary) -> bool:
	return not option.is_empty() and option.get("contact_position", Vector3.ZERO) != Vector3.ZERO

## M14: a hitter the set isn't for, while it flies. Their approach is timed to their own
## option, as if the set were theirs. Off the ground before they can read the set (a quick
## middle), they jump as a decoy and cover once down; still on their feet, they carry on
## through their reaction, then pull up (MovementModel's braking) and go to cover.
static func _decoy_plan(state: PlayerTrack, athlete: AthleteData, team_match_data: TeamMatchData, team_side: float,
		option: Dictionary, cover_target: Vector3, start_time: float, end_time: float) -> void:
	var contact_position: Vector3 = option["contact_position"]
	var contact_time: float = start_time + float(option.get("set_time", 0.0))
	var geometry: Dictionary = _build_attack_geometry(state.position, contact_position, team_side, athlete, team_match_data)
	var runup_time: float = MovementModel.cover_time(athlete, (geometry["runup_start"] as Vector3).distance_to(geometry["takeoff_position"]))
	var peak_time: float = sqrt(maxf(2.0 * GRAVITY * maxf(float(geometry["jump_height"]), 0.01), 0.0)) / GRAVITY
	var takeoff_time: float = contact_time - peak_time
	var runup_begins: float = takeoff_time - runup_time
	var reads_set: float = start_time + MovementModel.reaction_time(athlete)
	if takeoff_time <= reads_set:
		_apply_jump_recovery_plan(state, athlete, geometry["runup_start"], geometry["takeoff_position"],
			geometry["contact_position"], geometry["landing_position"], cover_target, geometry["jump_height"], "set",
			"decoy_approach", "decoy_then_cover", runup_begins, end_time, start_time)
		return
	if runup_begins < reads_set:
		# On the run-up when they see the set go elsewhere: that is what they carry on with.
		var standing_at: Vector3 = state.position
		_approach_plan(state, athlete, team_match_data, team_side, contact_position, contact_time, "set", start_time, end_time)
		state.position = standing_at
	_apply_ground_plan(state, athlete, cover_target, "set", "off_ball_adjust", "cover_for_attack", start_time, end_time)

static func _plan_set_phase(
	ctx: RallyState,
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	state: PlayerTrack,
	team_side: float,
	_outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if is_source_team:
		var chosen_attacker: AthleteData = ctx.chosen_set_option.get("attacker", null)
		var contact_position: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
		if athlete == chosen_attacker and contact_position != Vector3.ZERO:
			# M12 change 1: the approach meets the ball at the end of the set's flight.
			_approach_plan(state, athlete, team_match_data, team_side, contact_position, end_time, "set", start_time, end_time)
			return

		if TeamStrategy._is_primary_setter(team_match_data, athlete):
			var set_origin: Vector3 = ctx.last_pass_target
			if set_origin == Vector3.ZERO:
				set_origin = team_match_data.get_phase_position_for_player(athlete, "set", team_side, athlete, true)
			_apply_ground_plan(state, athlete, Vector3(set_origin.x, 0.0, set_origin.z), "set", "setting_window", "arrive_for_set", start_time, end_time)
			return

		var transition_target: Vector3 = _attack_cover_target(team_match_data, athlete, team_side, ctx.chosen_set_option)
		var own_option: Dictionary = _own_option(ctx, athlete)
		if _approaches(own_option):
			_decoy_plan(state, athlete, team_match_data, team_side, own_option, transition_target, start_time, end_time)
			return
		_apply_ground_plan(state, athlete, transition_target, "set", "off_ball_adjust", "cover_for_attack", start_time, end_time)
		return

	var blocker_target: Vector3 = _reacting_block_spot(ctx, athlete, team_match_data, team_side)
	var state_name: String = "block_read" if athlete.rotation_position >= 2 and athlete.rotation_position <= 4 else "backcourt_shift"
	var intent: String = "close_attack_lane" if athlete.rotation_position >= 2 and athlete.rotation_position <= 4 else "dig_read"
	_apply_ground_plan(state, athlete, blocker_target, "set", state_name, intent, start_time, end_time)

static func _plan_attack_phase(
	ctx: RallyState,
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	state: PlayerTrack,
	team_side: float,
	_outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if is_source_team and athlete == ctx.chosen_set_option.get("attacker", null):
		# The hit was at the window's start (M12 change 1): the hitter comes down from it and
		# recovers.
		var contact_position: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
		var geometry: Dictionary = _build_attack_geometry(state.position, contact_position, team_side, athlete, team_match_data)
		var recovery_position: Vector3 = team_match_data.get_phase_position_for_player(athlete, "receive", team_side)
		var runup_time: float = MovementModel.cover_time(athlete, (geometry["runup_start"] as Vector3).distance_to(geometry["takeoff_position"]))
		var peak_time: float = sqrt(maxf(2.0 * GRAVITY * maxf(float(geometry["jump_height"]), 0.01), 0.0)) / GRAVITY
		_apply_jump_recovery_plan(
			state,
			athlete,
			geometry["runup_start"],
			geometry["takeoff_position"],
			geometry["contact_position"],
			geometry["landing_position"],
			recovery_position,
			geometry["jump_height"],
			"attack",
			"attack_runup_jump",
			"spike_and_cover",
			start_time - runup_time - peak_time,
			end_time,
			start_time
		)
		return

	if is_source_team:
		var cover_target: Vector3 = _attack_cover_target(team_match_data, athlete, team_side, ctx.chosen_set_option)
		_apply_ground_plan(state, athlete, cover_target, "attack", "attack_cover", "cover_recycled_ball", start_time, end_time)
		return

	var blocker_target: Vector3 = _reacting_block_spot(ctx, athlete, team_match_data, team_side, true)
	var state_name: String = "block_closing" if athlete.rotation_position >= 2 and athlete.rotation_position <= 4 else "backcourt_read"
	_apply_ground_plan(state, athlete, blocker_target, "attack", state_name, "react_to_attack_lane", start_time, end_time)

static func _plan_block_phase(
	ctx: RallyState,
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	state: PlayerTrack,
	team_side: float,
	_outcome: AttemptOutcome,
	start_time: float,
	end_time: float,
	is_source_team: bool
) -> void:
	if is_source_team and athlete == ctx.chosen_blocker:
		var jump_anchor: Vector3 = _reacting_block_spot(ctx, athlete, team_match_data, team_side, true)
		# The blocker's hands go up at the net on their own side, in line with the hit (the
		# attacker's contact point is on the other side, so it can't be the blocker's).
		var attack_contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3(jump_anchor.x, max(athlete.block_height, 2.4), jump_anchor.z))
		var contact_position := Vector3(team_side * BLOCK_HANDS_FROM_NET, attack_contact.y, attack_contact.z)
		var landing_position: Vector3 = jump_anchor
		var recovery_position: Vector3 = jump_anchor
		_apply_jump_recovery_plan(
			state,
			athlete,
			state.position,
			jump_anchor,
			Vector3(contact_position.x, athlete.vertical_jump, contact_position.z),
			landing_position,
			recovery_position,
			max(athlete.vertical_jump, 0.2),
			"block",
			"block_jump",
			"seal_net",
			start_time,
			end_time
		)
		return

	if is_source_team:
		var block_target: Vector3 = _block_plan_target(ctx, athlete, team_match_data, team_side)
		_apply_ground_plan(state, athlete, block_target, "block", "block_support", "cover_block_line", start_time, end_time)
		return

	var emergency_target: Vector3 = team_match_data.get_phase_position_for_player(athlete, "receive", team_side)
	_apply_ground_plan(state, athlete, emergency_target, "block", "defence_after_block", "prepare_for_recycle", start_time, end_time)

static func _apply_serve_setup_state(state: PlayerTrack, athlete: AthleteData, team_side: float, ctx: RallyState) -> void:
	var serve_plan: Dictionary = _build_serve_motion_plan(ctx, athlete, team_side)
	state.position = serve_plan["start_position"]
	state.goal_position = serve_plan["takeoff_position"]
	state.start_position = serve_plan["start_position"]
	state.movement_state = "pre_serve_walkup"
	state.movement_intent = "avoid_foot_fault"
	# P2: only the replay reads the substeps, so a background rally skips them.
	if state.record_path:
		state.substeps = [
			{
				"label": "serve_start",
				"timestamp": 0.0,
				"target_position": VectorData.to_dict(serve_plan["start_position"])
			},
			{
				"label": "serve_takeoff",
				"timestamp": 0.0,
				"target_position": VectorData.to_dict(serve_plan["takeoff_position"])
			}
		]
	else:
		state.substeps = []

static func _apply_ground_plan(
	state: PlayerTrack,
	athlete: AthleteData,
	target_position: Vector3,
	phase: String,
	movement_state: String,
	movement_intent: String,
	start_time: float,
	end_time: float,
	react: bool = true
) -> void:
	# M12 change 2: the shared movement model. The player reacts (unless the move is
	# planned, like a hitter's way to the approach), then shuffles (a short move, facing the
	# ball) or turns and runs, accelerating to their top speed; they get there early if they
	# can, and wait.
	# M14: through the reaction they carry on with their last plan, and a player in the air
	# comes down first (MovementModel). A player still moving brakes or carries on.
	if state.court != null:
		# F8.1: no goal outside the court's free zone (unchanged when it is inside).
		target_position = state.court.keep_in_free_zone(target_position)
	var start_position: Vector3 = state.position
	var prior: Callable = state.motion
	state.prior_motion = prior
	state.prior_still = state.movement_complete
	# When they can start this plan: after their reaction, and after landing from a jump
	# already taken off for. A run-up they can still stop is given up, and its jump with it.
	var reaction: float = MovementModel.reaction_time(athlete) if react else 0.0
	var handover: float = start_time + reaction
	if state.landing_time > start_time:
		if state.takeoff_time <= handover:
			handover = maxf(handover, state.landing_time + MovementModel.LANDING_RECOVERY)
		else:
			state.takeoff_time = -1.0
			state.contact_time = -1.0
			state.landing_time = -1.0
	# Where they are at the handover and how fast they are going. A player whose last plan
	# had them standing at its end by now carries nothing on (P2: the usual case, worked out
	# without asking the plan).
	var still: bool = not prior.is_valid() or (state.movement_complete and state.landing_time <= start_time)
	var from: Vector3 = Vector3(start_position.x, 0.0, start_position.z)
	var velocity := Vector3.ZERO
	if not still:
		var there: Vector3 = prior.call(handover)
		var before: Vector3 = prior.call(handover - VELOCITY_SAMPLE)
		from = Vector3(there.x, 0.0, there.z)
		velocity = Vector3(there.x - before.x, 0.0, there.z - before.z) / VELOCITY_SAMPLE
	var distance: float = from.distance_to(target_position)
	var speed: float = velocity.length()
	# The move after the handover: from standing; carrying the speed on; or braking to a
	# stop (sliding on to `stop_at`) and then from standing.
	var carries: bool = false
	var brake_time: float = 0.0
	var braking := Vector3.ZERO
	var stop_at: Vector3 = from
	if speed >= MovementModel.STANDING_SPEED:
		var along: float = velocity.dot((target_position - from) / distance) if distance > 0.001 else 0.0
		if MovementModel.carries_on(speed, along):
			carries = true
			speed = along
		else:
			brake_time = MovementModel.braking_time(speed)
			braking = -velocity / speed * MovementModel.ACCELERATION
			stop_at = _keep_on_own_side(state, from + velocity / speed * MovementModel.braking_distance(speed))
	var rest_distance: float = stop_at.distance_to(target_position)
	var shuffles: bool = true
	var travel_time: float = 0.0
	if carries:
		shuffles = false
		travel_time = MovementModel.carried_time(athlete, speed, distance)
	elif rest_distance > 0.001:
		shuffles = MovementModel.footwork(athlete, rest_distance) == "shuffle"
		travel_time = brake_time + MovementModel.cover_time(athlete, rest_distance)
	elif brake_time > 0.0:
		travel_time = brake_time
	var expected_arrival_time: float = handover + travel_time
	var moves: bool = start_position.distance_to(target_position) > 0.001 or not still
	var at: Callable
	if not moves:
		at = func(_time: float) -> Vector3:
			return target_position
	else:
		var carried_speed: float = speed
		at = func(time: float) -> Vector3:
			if time <= handover:
				return prior.call(time) if not still else from
			var elapsed: float = time - handover
			if carries:
				return from.move_toward(target_position, MovementModel.carried_after(athlete, carried_speed, distance, elapsed))
			if elapsed < brake_time:
				return _keep_on_own_side(state, from + velocity * elapsed + braking * (0.5 * elapsed * elapsed))
			return stop_at.move_toward(target_position, MovementModel.covered_with(athlete, rest_distance, elapsed - brake_time, shuffles))
	var end_position: Vector3 = at.call(end_time) if moves else target_position
	state.footwork = ("shuffle" if shuffles else "run") if moves else "set"
	if state.record_path:
		_record_path(state, at, start_time, end_time)
	else:
		state.path = []

	state.motion = at if moves else Callable()
	state.start_position = start_position
	state.position = end_position
	state.goal_position = target_position
	state.phase = phase
	state.movement_state = movement_state
	state.movement_intent = movement_intent
	state.plan_type = "ground"
	state.plan_start_time = start_time
	state.expected_arrival_time = expected_arrival_time
	state.movement_complete = not moves or end_time >= expected_arrival_time
	state.time_remaining = max(expected_arrival_time - end_time, 0.0)
	state.distance_to_goal = end_position.distance_to(target_position)
	state.is_airborne = end_position.y > 0.001
	# P2: only the replay reads the substeps, so a background rally skips them.
	if state.record_path:
		state.substeps = [
			{
				"label": movement_state,
				"timestamp": start_time,
				"target_position": VectorData.to_dict(target_position)
			},
			{
				"label": "arrival",
				"timestamp": expected_arrival_time,
				"target_position": VectorData.to_dict(target_position)
			}
		]
	else:
		state.substeps = []

## M14: how the player is moving at `time`, for the engine's reach (MovementModel.reach_moving):
## [their ground velocity, seconds until they can change course after landing (0 on the
## ground)]. A player with no plan running stands.
static func motion_at(state: PlayerTrack, time: float) -> Array:
	var busy: float = 0.0
	if state.landing_time > time and state.takeoff_time <= time:
		busy = state.landing_time + MovementModel.LANDING_RECOVERY - time
	if not state.motion.is_valid() or (state.movement_complete and busy <= 0.0):
		return [Vector3.ZERO, busy]
	var there: Vector3 = state.motion.call(time)
	var before: Vector3 = state.motion.call(time - VELOCITY_SAMPLE)
	return [Vector3(there.x - before.x, 0.0, there.z - before.z) / VELOCITY_SAMPLE, busy]

## M14: a slide to a stop ends on the player's own side of the net and in the free zone.
static func _keep_on_own_side(state: PlayerTrack, point: Vector3) -> Vector3:
	if state.team_side != 0.0 and point.x * state.team_side < NET_BUFFER:
		point.x = state.team_side * NET_BUFFER
	if state.court != null:
		point = state.court.keep_in_free_zone(point)
	return point

static func _apply_jump_recovery_plan(
	state: PlayerTrack,
	athlete: AthleteData,
	start_position: Vector3,
	takeoff_position: Vector3,
	contact_position: Vector3,
	landing_position: Vector3,
	recovery_position: Vector3,
	jump_height: float,
	phase: String,
	movement_state: String,
	movement_intent: String,
	start_time: float,
	end_time: float,
	window_start: float = NO_WINDOW
) -> void:
	# Run-up and recovery with the shared movement model (M12 change 2).
	if state.court != null:
		recovery_position = state.court.keep_in_free_zone(recovery_position)
	var runup_distance: float = start_position.distance_to(takeoff_position)
	var runup_time: float = MovementModel.cover_time(athlete, runup_distance)
	var jump_peak_time: float = sqrt(max(2.0 * GRAVITY * max(jump_height, 0.01), 0.0)) / GRAVITY
	var takeoff_time: float = start_time + runup_time
	var contact_time: float = takeoff_time + jump_peak_time
	var landing_time: float = contact_time + jump_peak_time
	var recovery_distance: float = landing_position.distance_to(recovery_position)
	var recovery_time: float = MovementModel.cover_time(athlete, recovery_distance)
	var recovery_arrival_time: float = landing_time + recovery_time
	var at := func(time: float) -> Vector3:
		if time <= takeoff_time:
			return start_position.move_toward(takeoff_position, MovementModel.covered_after(athlete, runup_distance, time - start_time))
		if time <= contact_time:
			var ratio_up: float = clamp((time - takeoff_time) / max(jump_peak_time, 0.01), 0.0, 1.0)
			var rising: Vector3 = takeoff_position.lerp(contact_position, ratio_up)
			rising.y = jump_height * sin(ratio_up * PI * 0.5)
			return rising
		if time <= landing_time:
			var ratio_down: float = clamp((time - contact_time) / max(jump_peak_time, 0.01), 0.0, 1.0)
			var falling: Vector3 = contact_position.lerp(landing_position, ratio_down)
			falling.y = jump_height * cos(ratio_down * PI * 0.5)
			return falling
		return landing_position.move_toward(recovery_position, MovementModel.covered_after(athlete, recovery_distance, time - landing_time))
	var current_time: float = end_time
	var current_position: Vector3 = at.call(current_time)
	var active_state: String = "recover"
	if current_time <= takeoff_time:
		active_state = "runup"
	elif current_time <= contact_time:
		active_state = "jump_rise"
	elif current_time <= landing_time:
		active_state = "jump_descent"
	var is_airborne: bool = current_time > takeoff_time and current_time <= landing_time
	_record_path(state, at, start_time if window_start == NO_WINDOW else window_start, end_time)

	state.motion = at
	state.start_position = start_position
	state.position = current_position
	state.goal_position = recovery_position
	state.phase = phase
	state.movement_state = active_state
	state.movement_intent = movement_intent
	state.plan_type = "runup_jump_recover"
	state.plan_start_time = start_time
	state.expected_arrival_time = recovery_arrival_time
	state.movement_complete = current_time >= recovery_arrival_time
	state.time_remaining = max(recovery_arrival_time - current_time, 0.0)
	state.distance_to_goal = current_position.distance_to(recovery_position)
	state.is_airborne = is_airborne
	state.takeoff_time = takeoff_time
	state.contact_time = contact_time
	state.landing_time = landing_time
	state.jump_height = jump_height
	# P2: only the replay reads the substeps, so a background rally skips them.
	if state.record_path:
		state.substeps = [
			{
				"label": "runup_start",
				"timestamp": start_time,
				"target_position": VectorData.to_dict(start_position)
			},
			{
				"label": "takeoff",
				"timestamp": takeoff_time,
				"target_position": VectorData.to_dict(takeoff_position)
			},
			{
				"label": "contact",
				"timestamp": contact_time,
				"target_position": VectorData.to_dict(contact_position)
			},
			{
				"label": "landing",
				"timestamp": landing_time,
				"target_position": VectorData.to_dict(landing_position)
			},
			{
				"label": "recovery",
				"timestamp": recovery_arrival_time,
				"target_position": VectorData.to_dict(recovery_position)
			}
		]
	else:
		state.substeps = []

## The server's sequence. With the serve's outcome, the contact is where the ball left the
## hand (its flight origin, on the ground below it); before the serve, a planned spot.
static func _build_serve_motion_plan(ctx: RallyState, athlete: AthleteData, team_side: float, outcome: AttemptOutcome = null) -> Dictionary:
	var half_length: float = ctx.court().half_length
	var serve_target: Vector3 = ctx.serve_target if ctx.serve_target != Vector3.ZERO else Vector3(-team_side * (half_length - 3.2), 0.0, 0.0)
	var serve_type: String = ctx.serve_type
	var runup_length: float = 0.0
	var horizontal_jump: float = 0.0
	match serve_type:
		"jump":
			runup_length = 2.75
			horizontal_jump = max(float(athlete.vertical_jump) * 0.5, 0.55)
		"underarm":
			runup_length = 0.0
			horizontal_jump = 0.0
		_:
			runup_length = 1.25
			horizontal_jump = max(float(athlete.vertical_jump) * 0.35, 0.2)

	var contact_x: float = team_side * (half_length - SERVICE_LINE_BUFFER)
	var contact_z: float = clamp(serve_target.z * 0.25, -3.5, 3.5)
	var contact_position := Vector3(contact_x, 0.0, contact_z)
	if outcome != null and outcome.metadata.has("flight_origin"):
		var origin: Vector3 = VectorData.from_dict(outcome.metadata["flight_origin"], contact_position)
		contact_position = Vector3(origin.x, 0.0, origin.z)
	var approach_direction := (Vector3(-team_side * half_length, 0.0, serve_target.z) - contact_position).normalized()
	if approach_direction.length() <= 0.001:
		approach_direction = Vector3(-team_side, 0.0, 0.0)
	var takeoff_position: Vector3 = contact_position - approach_direction * horizontal_jump * 0.5
	var landing_position: Vector3 = contact_position + approach_direction * horizontal_jump * 0.5
	var start_position: Vector3 = takeoff_position - approach_direction * runup_length
	var service_line_limit: float = team_side * half_length
	if team_side < 0.0:
		start_position.x = min(start_position.x, service_line_limit - 0.15)
		takeoff_position.x = min(takeoff_position.x, service_line_limit - 0.02)
	else:
		start_position.x = max(start_position.x, service_line_limit + 0.15)
		takeoff_position.x = max(takeoff_position.x, service_line_limit + 0.02)
	var recovery_position: Vector3 = ctx.match_data_for(ctx.serving_team).get_phase_position_for_player(athlete, "block", team_side)

	return {
		"start_position": start_position,
		"takeoff_position": takeoff_position,
		"contact_position": contact_position,
		"landing_position": landing_position,
		"recovery_position": recovery_position,
		"jump_height": max(float(athlete.vertical_jump), 0.0)
	}

static func _build_attack_geometry(current_position: Vector3, contact_position: Vector3, team_side: float, athlete: AthleteData, team_match_data: TeamMatchData = null) -> Dictionary:
	var runup_start: Vector3 = _attack_runup_start(contact_position, team_side, athlete, team_match_data)
	var direction: Vector3 = (contact_position - runup_start)
	direction.y = 0.0
	if direction.length() <= 0.001:
		direction = Vector3(-team_side, 0.0, 0.0)
	direction = direction.normalized()
	var half_jump: float = max(float(athlete.vertical_jump) * 0.5, 0.18)
	var takeoff_position: Vector3 = contact_position - direction * half_jump
	var landing_position: Vector3 = contact_position + direction * half_jump
	if team_side < 0.0:
		landing_position.x = min(landing_position.x, -NET_BUFFER)
	else:
		landing_position.x = max(landing_position.x, NET_BUFFER)
	var takeoff_adjusted: Vector3 = contact_position - (landing_position - contact_position)

	return {
		"start_position": current_position,
		"runup_start": runup_start,
		"takeoff_position": takeoff_adjusted,
		"contact_position": Vector3(contact_position.x, 0.0, contact_position.z),
		"landing_position": Vector3(landing_position.x, 0.0, landing_position.z),
		"jump_height": max(float(athlete.vertical_jump), 0.2)
	}

static func _attack_runup_start(contact_position: Vector3, team_side: float, athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	if contact_position == Vector3.ZERO:
		return Vector3(team_side * 6.4, 0.0, 0.0)
	if team_match_data != null and team_match_data.team != null and team_match_data.strategy != null:
		var local_contact := CourtGeometry.to_team_relative(contact_position, team_side)
		return CourtGeometry.to_world(team_match_data.strategy.attack_strategy.attack_runup_start_local(local_contact, athlete, team_match_data), team_side)
	return Vector3(
		contact_position.x + team_side * (3.0 + float(athlete.vertical_jump) * 0.5),
		0.0,
		contact_position.z
	)

## What a player does while the first ball is played, from their resolved role (M5d).
static func _receive_preparation(team_match_data: TeamMatchData, athlete: AthleteData) -> int:
	return int(RoleResolver.behaviours_for(team_match_data, athlete, PlayerRoleException.Phase.RECEIVE).receive_preparation)

static func _transition_target(team_match_data: TeamMatchData, athlete: AthleteData, team_side: float, pass_target: Vector3) -> Vector3:
	var preparation := _receive_preparation(team_match_data, athlete)
	if preparation == PlayerRoleDefinition.Preparation.SET_SECOND_BALL:
		if pass_target != Vector3.ZERO:
			return Vector3(pass_target.x, 0.0, pass_target.z)
		return team_match_data.get_phase_position_for_player(athlete, "set", team_side, athlete, true)
	if preparation == PlayerRoleDefinition.Preparation.NONE:
		return team_match_data.get_phase_position_for_player(athlete, "receive", team_side)
	var transition_base: Vector3 = team_match_data.get_phase_position_for_player(athlete, "attack", team_side)
	var x_sign: float = -1.0 if transition_base.x < 0.0 else 1.0
	return Vector3(max(abs(transition_base.x), 1.6) * x_sign, 0.0, transition_base.z)

static func _receive_transition_target(
	team_match_data: TeamMatchData,
	athlete: AthleteData,
	team_side: float,
	pass_target: Vector3,
	chosen_option: Dictionary
) -> Vector3:
	if team_match_data == null or team_match_data.team == null or team_match_data.strategy == null:
		return _transition_target(team_match_data, athlete, team_side, pass_target)
	var local_target: Vector3 = team_match_data.strategy.receive_strategy.receive_transition_local(
		team_match_data,
		athlete,
		team_side,
		pass_target,
		chosen_option
	)
	return CourtGeometry.to_world(local_target, team_side)

static func _attack_cover_target(team_match_data: TeamMatchData, athlete: AthleteData, team_side: float, chosen_option: Dictionary) -> Vector3:
	if team_match_data == null:
		return Vector3(team_side * 6.0, 0.0, 0.0)
	if team_match_data.team == null or team_match_data.strategy == null:
		return team_match_data.get_phase_position_for_player(athlete, "receive", team_side)
	var local_target: Vector3 = team_match_data.strategy.attack_strategy.attack_cover_local(athlete, team_side, chosen_option, team_match_data)
	return CourtGeometry.to_world(local_target, team_side)

static func _setter_window_target(team_match_data: TeamMatchData, athlete: AthleteData, team_side: float) -> Vector3:
	if team_match_data != null and team_match_data.team != null and team_match_data.strategy != null:
		return team_match_data.strategy.reception_target_for_side(team_side)
	return team_match_data.get_phase_position_for_player(athlete, "set", team_side, athlete, true)

## With no positioning plan, the strategy's defensive spot is the role's defence-phase
## spot (TeamBlockStrategy.block_phase_local), which is the "block" phase position, so it
## is read from there (P2: kept with the phase positions instead of worked out again for
## every player at every contact).
static func _defensive_target(team_match_data: TeamMatchData, athlete: AthleteData, team_side: float) -> Vector3:
	return team_match_data.get_phase_position_for_player(athlete, "block", team_side)

static func _block_plan_target(ctx: RallyState, athlete: AthleteData, team_match_data: TeamMatchData, team_side: float) -> Vector3:
	if team_match_data != null and team_match_data.team != null and team_match_data.strategy != null:
		var local_target: Vector3 = team_match_data.strategy.block_strategy.defensive_plan_local_target(athlete, team_side, ctx.defensive_positioning_plan, team_match_data)
		return CourtGeometry.to_world(local_target, team_side)
	for blocker_plan in ctx.defensive_positioning_plan.get("blockers", []):
		if blocker_plan.get("athlete") == athlete:
			return blocker_plan.get("start_position", team_match_data.get_phase_position_for_player(athlete, "block", team_side))
	for backcourt_plan in ctx.defensive_positioning_plan.get("backcourt", []):
		if backcourt_plan.get("athlete") == athlete:
			return backcourt_plan.get("target_position", team_match_data.get_phase_position_for_player(athlete, "block", team_side))
	return team_match_data.get_phase_position_for_player(athlete, "block", team_side)

## M14.1: the blocker who reacts to the attack shuffles along the net towards it (where the
## hit crosses the net, once it is hit) as far as
## the set's flight lets them (ThreatModel.lateral_reach's move, which the engine counts
## on), and jumps there; every other player keeps their block plan's spot.
static func _reacting_block_spot(ctx: RallyState, athlete: AthleteData, team_match_data: TeamMatchData, team_side: float,
		hit: bool = false) -> Vector3:
	var spot: Vector3 = _block_plan_target(ctx, athlete, team_match_data, team_side)
	if athlete != ctx.chosen_blocker or ctx.chosen_set_option.is_empty():
		return spot
	var attack: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if attack == Vector3.ZERO:
		return spot
	# Once the ball is hit, where it crosses the net (the block's own check reads it there).
	if hit and ctx.attack_flight.has("block_point"):
		attack = ctx.attack_flight["block_point"]
	var committed_to = null
	for blocker_plan in ctx.defensive_positioning_plan.get("blockers", []):
		if blocker_plan.get("athlete") == athlete:
			committed_to = blocker_plan.get("committed_to", null)
	var committed_elsewhere: bool = committed_to != null and committed_to != ctx.chosen_set_option.get("attacker", null)
	var reaction: float = MovementModel.reaction_time(athlete) + (ThreatModel.COMMIT_DELAY if committed_elsewhere else 0.0)
	var move_time: float = maxf(float(ctx.chosen_set_option.get("set_time", 0.0)) - reaction - ThreatModel.BLOCK_JUMP_TIME, 0.0)
	var shuffle: float = MovementModel.shuffle_distance_in(athlete, move_time)
	spot.z = move_toward(spot.z, attack.z, shuffle)
	return spot

static func _ensure_tracking_state(ctx: RallyState, team_match_data: TeamMatchData, athlete: AthleteData, team_side: float) -> PlayerTrack:
	var known: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if known != null:
		return known
	var key: String = team_match_data.keys_for(athlete)[1]
	if not ctx.player_tracking_states.has(key):
		var state := _new_track(ctx, team_match_data, athlete, team_side,
			team_match_data.get_phase_position_for_player(athlete, "receive", team_side))
		state.phase = "bootstrap"
		state.movement_intent = "bootstrap"
		state.plan_start_time = ctx.movement_time
		state.expected_arrival_time = ctx.movement_time
		ctx.player_tracking_states[key] = state
	ctx.tracking_by_athlete[athlete] = ctx.player_tracking_states[key]
	return ctx.player_tracking_states[key]

## A player standing at `at`, holding their shape, with no plan yet.
## `player_key` is the athlete's (TeamMatchData.player_key_for_athlete), and `court` the
## rally's, if the caller has them.
static func _new_track(ctx: RallyState, team_match_data: TeamMatchData, athlete: AthleteData, team_side: float,
		at: Vector3, player_key: String = "", court: CourtGeometry = null) -> PlayerTrack:
	var state := PlayerTrack.new()
	state.team_name = team_match_data.team.team_name
	state.team_side = team_side
	state.player_key = player_key if player_key != "" else team_match_data.player_key_for_athlete(athlete)
	var labels: Array = team_match_data.labels_for(athlete)
	state.athlete_key = labels[0]
	state.team_slot = team_match_data.team_slot
	state.player_name = labels[1]
	state.position = at
	state.goal_position = at
	state.start_position = at
	state.movement_state = "hold_shape"
	state.record_path = ctx.record_paths
	state.court = court if court != null else ctx.court()
	return state

static func _duplicate_tracking_snapshot(states: Dictionary) -> Dictionary:
	var duplicate: Dictionary = {}
	for key: String in states:
		duplicate[key] = (states[key] as PlayerTrack).copy()
	return duplicate
