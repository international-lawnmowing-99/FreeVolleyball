class_name PlayerMovementPlanner
extends RefCounted

## Moves the court players through a rally (M12, M14, M15). Each touch opens a window that
## ends at the next one; advance_phase plans where everyone goes in it. Every plan starts
## from where the player really is and how they are moving (PlayerMotion), and covers only
## the ground their speed and jump allow (MovementModel, SpikeJump).
##
## Whoever plays a ball is planned to it, not put there: `meeting` works out how a player
## gets to a contact (a run, a run-up and a jump) and how far short they end, the engine
## asks it who can play a ball, and `meet_ball` then plans the one who does with the same
## numbers. MovementCheck reports any player who isn't where their plan said.

const GRAVITY: float = BallFlight.GRAVITY
const SERVICE_LINE_BUFFER: float = 0.12
const NET_BUFFER: float = 0.1
## A contact this close to a player's standing reach needs no jump.
const MIN_JUMP: float = 0.05
## How far (metres) from a hitter's body the hitting arm still plays the ball: a jump can't
## be steered, so this is all the make-up a hitter in the air has.
const HITTING_ARM: float = 0.5
## Shares of the full run-up a hitter short of time settles for, longest first; after them
## they go straight to the take-off.
const RUNUP_SHARES: Array[float] = [1.0, 0.66, 0.33]
## M15: a block's top comes this long after the hit, when the ball gets to the net.
const BLOCK_AFTER_HIT: float = 0.1
## How far a blocker drifts sideways in the air, and how far apart two blocking one ball are.
const BLOCK_DRIFT: float = 0.3
const BLOCK_SPACING: float = 0.8
## How far along the net from a blocker's body their hands cover.
const BLOCK_SPAN: float = 1.1
const HIT_AIM_DEPTH: float = 6.0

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

## Seconds between the waypoints of a recorded path.
const PATH_STEP: float = 0.15

## Stands `athlete` at `contact` (on the ground below it), forgetting any plan: for a test
## or a tool that sets a rally up part-way. In play nobody is put anywhere (meet_ball).
## Returns whether they are tracked.
static func place_at_contact(ctx: RallyState, athlete: AthleteData, contact: Vector3) -> bool:
	var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if state == null:
		return false
	state.motion = PlayerMotion.standing(contact)
	state.window_motion = state.motion
	state.position = state.motion.origin
	state.start_position = state.position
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
	# Everyone is where the last window's plan said they would be by now (MovementCheck).
	for athlete: AthleteData in ctx.tracking_by_athlete:
		var state: PlayerTrack = ctx.tracking_by_athlete[athlete]
		MovementCheck.arrived(ctx, athlete, state, start_time)
		state.window_motion = motion_of(state)
	ctx.window_start = start_time
	ctx.ball_met_by = null
	if phase == "set":
		_choose_jumpers(ctx, start_time, end_time)
	_plan_team_phase(ctx, phase, source_team, ctx.match_data_for(source_team), ctx.court_side_for(source_team), outcome, start_time, end_time, true)
	_plan_team_phase(ctx, phase, target_team, ctx.match_data_for(target_team), ctx.court_side_for(target_team), outcome, start_time, end_time, false)
	ctx.movement_time = end_time
	for athlete: AthleteData in ctx.tracking_by_athlete:
		MovementCheck.window(ctx, athlete, ctx.tracking_by_athlete[athlete])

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
				_carry_on(state, athlete, start_time, end_time)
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
		state.motion = state.window_motion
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
		var jump_height: float = float(serve_plan["jump_height"])
		var takeoff: Vector3 = serve_plan["takeoff_position"] if jump_height > 0.0 else serve_plan["contact_position"]
		var runup_time: float = MovementModel.cover_time(athlete, (serve_plan["start_position"] as Vector3).distance_to(takeoff))
		var serve_motion := PlayerMotion.standing(serve_plan["start_position"])
		var takeoff_time: float = start_time - SpikeJump.time_to_apex(jump_height)
		serve_motion.add_move(athlete, serve_plan["start_position"], takeoff, takeoff_time - runup_time)
		if jump_height > 0.0:
			serve_motion.add_jump(takeoff, serve_plan["contact_position"], serve_plan["landing_position"], start_time, jump_height)
		state.motion = serve_motion
		state.window_motion = serve_motion
		_apply_ground_plan(state, athlete, serve_plan["recovery_position"], "serve", "serve_sequence", "serve_and_recover", start_time, end_time, false)
		# The rally's opening snapshot shows the server at the contact.
		var key: String = team_match_data.keys_for(athlete)[1]
		if ctx.initial_player_tracking_states.has(key):
			var opening: PlayerTrack = (ctx.initial_player_tracking_states[key] as PlayerTrack).copy()
			opening.position = serve_motion.at(start_time)
			opening.movement_state = "serve_contact"
			# M15: and the run-up to it, for the replay's lead-in.
			opening.path = serve_motion.waypoints(takeoff_time - runup_time, start_time, PATH_STEP) if state.record_path else []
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
		# M12 change 4: the passer played the ball where it met them (meet_ball) and recovers
		# into transition from there, rather than running after the pass.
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

	# M15: the blockers go to the spot the block's reach is judged from (ThreatModel).
	var defensive_target: Vector3 = _defensive_target(team_match_data, athlete, team_side)
	var blocker_plan: Dictionary = _blocker_plan(ctx, athlete)
	if blocker_plan.has("start_position"):
		defensive_target = blocker_plan["start_position"]
	_apply_ground_plan(state, athlete, defensive_target, "receive", "defensive_read", "read_sideout_shape", start_time, end_time)

## A hitter's approach, planned backwards from the attack's contact at `contact_time` (M12
## changes 1 and 2): take-off a jump's rise before it, the run-up before that, and until the
## run-up must begin they make for its start and wait there. A plan already made for this
## contact stands; one for a contact that has moved (a bad set) changes after the hitter has
## read it, unless they are already in the air.
static func _approach_plan(state: PlayerTrack, athlete: AthleteData, team_match_data: TeamMatchData, team_side: float,
		contact_position: Vector3, contact_time: float, phase: String, start_time: float, end_time: float) -> void:
	var changed: bool = state.approach_time >= 0.0
	if changed and is_up_at(state, athlete, contact_position, contact_time):
		_carry_on(state, athlete, start_time, end_time)
	else:
		var runup_start: Vector3 = _attack_runup_start(contact_position, team_side, athlete, team_match_data)
		var reaction: float = MovementModel.reaction_time(athlete) if changed else 0.0
		var plan := meeting(state, athlete, motion_of(state), contact_position, contact_time, start_time, reaction,
			hitting_reach(athlete), athlete.vertical_jump, runup_start)
		if plan.gap > 0.05:
			# Short of time for any run-up: straight at the ball, as the engine judged it
			# (RallyRescues.hitter_late_by).
			var straight := meeting(state, athlete, motion_of(state), contact_position, contact_time, start_time, reaction,
				hitting_reach(athlete), athlete.vertical_jump)
			if straight.gap < plan.gap:
				straight.runup_time = plan.runup_time
				plan = straight
		state.approach_contact = contact_position
		state.approach_time = contact_time
		_set_motion(state, athlete, plan.motion, contact_position, phase, "attack_approach", "arrive_at_contact", start_time, end_time)
		state.runup_time = plan.runup_time
	state.phase = phase
	state.plan_type = "runup_jump_recover"
	if end_time <= state.runup_time:
		state.movement_state = "approach_preparation"
		state.movement_intent = "attack_runup_start"
	else:
		state.movement_intent = "arrive_at_contact"
		state.movement_state = "runup"
		if state.takeoff_time >= 0.0 and end_time > state.takeoff_time:
			state.movement_state = "jump_rise" if end_time <= state.contact_time else ("jump_descent" if end_time <= state.landing_time else "recover")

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
	_approach_plan(state, athlete, team_match_data, team_side, contact_position, contact_time, "set", start_time, end_time)
	if state.motion.jump_under_way(start_time, start_time + MovementModel.reaction_time(athlete)) != null:
		state.movement_intent = "decoy_then_cover"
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

	if _block_jump(ctx, state, athlete, team_side, start_time, end_time):
		return
	var blocker_target: Vector3 = _block_plan_target(ctx, athlete, team_match_data, team_side)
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
		_apply_ground_plan(state, athlete, team_match_data.get_phase_position_for_player(athlete, "receive", team_side),
			"attack", "recover_from_attack", "spike_and_cover", start_time, end_time)
		return

	if is_source_team:
		var cover_target: Vector3 = _attack_cover_target(team_match_data, athlete, team_side, ctx.chosen_set_option)
		_apply_ground_plan(state, athlete, cover_target, "attack", "attack_cover", "cover_recycled_ball", start_time, end_time)
		return

	if state.motion.jump_under_way(start_time) != null:
		# Up at the net for the block (_block_jump).
		_carry_on(state, athlete, start_time, end_time)
		state.phase = "attack"
		return
	var blocker_target: Vector3 = _block_plan_target(ctx, athlete, team_match_data, team_side)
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
	state.motion = PlayerMotion.standing(serve_plan["start_position"])

## Plans a ground move: the player reacts (unless the move is planned, like a hitter's way to
## the approach), then shuffles or turns and runs (MovementModel, M12 change 2); they get there
## early if they can, and wait. Through the reaction they carry on with their last plan, and a
## player in the air comes down first (M14).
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
	if state.court != null:
		# F8.1: no goal outside the court's free zone (unchanged when it is inside).
		target_position = state.court.keep_in_free_zone(target_position)
	target_position.y = 0.0
	var motion := _ground_motion(state, athlete, motion_of(state), target_position, start_time,
		MovementModel.reaction_time(athlete) if react else 0.0)
	# A hitter called off their approach has no hit to keep.
	state.approach_time = -1.0
	_set_motion(state, athlete, motion, target_position, phase, movement_state, movement_intent, start_time, end_time)

static func motion_of(state: PlayerTrack) -> PlayerMotion:
	if state.motion == null:
		state.motion = PlayerMotion.standing(state.position)
	return state.motion

## `prior`, then after `reaction` (and any jump already committed to) the way to `target`:
## carrying the speed on, or braking to a stop and setting off from standing (M14).
static func _ground_motion(state: PlayerTrack, athlete: AthleteData, prior: PlayerMotion, target: Vector3,
		start_time: float, reaction: float) -> PlayerMotion:
	var handover: float = _free_at(prior, start_time, reaction)
	var from: Vector3 = prior.at(handover)
	from.y = 0.0
	var velocity: Vector3 = prior.velocity_at(handover)
	var motion := prior.until(handover, start_time)
	var speed: float = velocity.length()
	if speed >= MovementModel.STANDING_SPEED:
		var distance: float = from.distance_to(target)
		var along: float = velocity.dot((target - from) / distance) if distance > 0.001 else 0.0
		if MovementModel.carries_on(speed, along):
			motion.add_move(athlete, from, target, handover, along)
			return motion
		var stop_at: Vector3 = _keep_on_own_side(state, from + velocity / speed * MovementModel.braking_distance(speed))
		handover = motion.add_brake(from, velocity, stop_at, handover).end
		from = stop_at
	if from.distance_to(target) > 0.001:
		motion.add_move(athlete, from, target, handover)
	return motion

## When a player can start something new: after their reaction, and after landing from a jump
## they have taken off for by then, with LANDING_RECOVERY to get balanced.
static func _free_at(prior: PlayerMotion, start_time: float, reaction: float) -> float:
	var free_at: float = start_time + reaction
	var jump := prior.jump_under_way(start_time - MovementModel.LANDING_RECOVERY, free_at)
	if jump != null:
		free_at = maxf(free_at, jump.end + MovementModel.LANDING_RECOVERY)
	return free_at

## Goes on with the plan they have, for another window.
static func _carry_on(state: PlayerTrack, athlete: AthleteData, start_time: float, end_time: float) -> void:
	_set_motion(state, athlete, motion_of(state), state.goal_position, state.phase, state.movement_state, state.movement_intent, start_time, end_time)

## Makes `motion` the player's plan for the window from `start_time` to `end_time`.
static func _set_motion(state: PlayerTrack, athlete: AthleteData, motion: PlayerMotion, goal: Vector3, phase: String,
		movement_state: String, movement_intent: String, start_time: float, end_time: float) -> void:
	state.motion = motion
	state.start_position = motion.at(start_time)
	state.goal_position = Vector3(goal.x, 0.0, goal.z)
	state.phase = phase
	state.movement_state = movement_state
	state.movement_intent = movement_intent
	state.plan_type = "ground"
	state.plan_start_time = start_time
	var last: PlayerMotion.Piece = motion.pieces.back() if not motion.pieces.is_empty() else null
	state.expected_arrival_time = maxf(last.end, start_time) if last != null else start_time
	state.footwork = "set"
	if last != null and last.end > start_time:
		state.footwork = "shuffle" if last.kind == PlayerMotion.Kind.MOVE and last.shuffles else "run"
	var jump := motion.last_jump()
	state.takeoff_time = jump.start if jump != null else -1.0
	state.contact_time = jump.apex_time if jump != null else -1.0
	state.landing_time = jump.end if jump != null else -1.0
	state.jump_height = jump.height if jump != null else 0.0
	_read_window_end(state, start_time, end_time)

## Where the plan has the player by the window's end, and the way there for the replay.
static func _read_window_end(state: PlayerTrack, start_time: float, end_time: float) -> void:
	state.position = state.motion.at(end_time)
	state.is_airborne = state.position.y > 0.001
	state.movement_complete = end_time >= state.expected_arrival_time
	state.time_remaining = maxf(state.expected_arrival_time - end_time, 0.0)
	state.distance_to_goal = Vector3(state.position.x, 0.0, state.position.z).distance_to(state.goal_position)
	state.path = state.motion.waypoints(start_time, end_time, PATH_STEP) if state.record_path else []

## M15: how a player gets to a ball, and how far short of it they end.
class Meeting extends RefCounted:
	var motion: PlayerMotion
	## Metres between the body and the ball's line at the contact.
	var gap: float
	## Metres the hands are short of the ball's height, at the top of the player's jump.
	var low_by: float
	var jump_height: float
	## When a hitter's run-up begins.
	var runup_time: float = -INF

## How far up a player hits the ball with their feet on the floor.
static func hitting_reach(athlete: AthleteData) -> float:
	return float(athlete.spike_height) - float(athlete.vertical_jump)

## How high a blocker's hands are with their feet on the floor.
static func blocking_reach(athlete: AthleteData) -> float:
	return float(athlete.block_height) - float(athlete.vertical_jump)

## The plan that takes a player moving as `prior` at `start_time` to a ball at `contact` at
## `contact_time`, after `reaction`: on their feet if `standing_reach` gets to it, else with a
## jump (up to `max_jump`) whose top is at the contact. `runup_start` gives a hitter's run-up;
## one short of time runs a shorter one, or straight to the take-off. They drift at most
## `max_drift` in the air. A player already in the air at the contact can't change it.
static func meeting(state: PlayerTrack, athlete: AthleteData, prior: PlayerMotion, contact: Vector3, contact_time: float,
		start_time: float, reaction: float, standing_reach: float = INF, max_jump: float = 0.0,
		runup_start: Vector3 = Vector3.INF, max_drift: float = INF) -> Meeting:
	var result := Meeting.new()
	var spot := Vector3(contact.x, 0.0, contact.z)
	var lift: float = contact.y - standing_reach
	result.low_by = maxf(lift - max_jump, 0.0)
	var height: float = minf(lift, max_jump)
	if height < MIN_JUMP:
		height = 0.0
	result.jump_height = height
	var takeoff_time: float = contact_time - SpikeJump.time_to_apex(height)
	var free_at: float = _free_at(prior, start_time, reaction)
	var in_air := prior.jump_under_way(start_time, start_time + reaction)
	if in_air != null and contact_time <= in_air.end:
		result.motion = prior
		var body: Vector3 = prior.at(contact_time)
		result.gap = _flat_distance(body, spot)
		result.low_by = maxf(lift - body.y, 0.0)
		return result
	if height <= 0.0:
		result.motion = _ground_motion(state, athlete, prior, spot, start_time, reaction)
		result.gap = _flat_distance(result.motion.at(contact_time), spot)
		return result
	if takeoff_time < free_at:
		# No time to get up for it.
		result.motion = _ground_motion(state, athlete, prior, spot, start_time, reaction)
		result.gap = INF
		return result
	# Take-off half a jump's drift before the contact, landing as far past it, on their own side.
	var takeoff: Vector3 = spot
	if runup_start != Vector3.INF:
		var direction := Vector3(spot.x - runup_start.x, 0.0, spot.z - runup_start.z)
		direction = direction.normalized() if direction.length() > 0.001 else Vector3(-state.team_side, 0.0, 0.0)
		takeoff = spot - (_on_own_side(state, spot + direction * maxf(height * 0.5, 0.18)) - spot)
		# Already on the run-up for a contact that has moved: no going back to its start.
		var from: Vector3 = prior.at(start_time)
		var started: bool = state.approach_time >= 0.0 and start_time >= state.runup_time
		if not started:
			for share in RUNUP_SHARES:
				var begin: Vector3 = takeoff.lerp(Vector3(runup_start.x, 0.0, runup_start.z), share)
				var way := _ground_motion(state, athlete, prior, begin, start_time, reaction)
				var runup_time: float = takeoff_time - MovementModel.cover_time(athlete, begin.distance_to(takeoff))
				if maxf(way.end_time(), free_at) <= runup_time:
					way.add_move(athlete, begin, takeoff, runup_time)
					way.add_jump(takeoff, spot, _on_own_side(state, spot + (spot - takeoff)), contact_time, height)
					result.motion = way
					result.runup_time = runup_time
					return result
		result.runup_time = free_at if from.distance_to(takeoff) > 0.1 else takeoff_time
	var straight := _ground_motion(state, athlete, prior, takeoff, start_time, reaction)
	var left_from: Vector3 = straight.at(takeoff_time)
	var drift: float = minf(SpikeJump.drift_to_apex(height, SpikeJump.MAX_HORIZONTAL_SHARE), max_drift)
	var apex: Vector3 = left_from.move_toward(spot, drift)
	result.gap = _flat_distance(apex, spot)
	result.motion = straight.until(takeoff_time, start_time)
	result.motion.add_jump(left_from, apex, _on_own_side(state, apex + (apex - left_from)), contact_time, height)
	return result

static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func _on_own_side(state: PlayerTrack, point: Vector3) -> Vector3:
	if state.team_side != 0.0 and point.x * state.team_side < NET_BUFFER:
		point.x = state.team_side * NET_BUFFER
	return point

## M15: the meeting for a ball `athlete` might play next. `ahead`: the ball is about to be
## sent (a pass just played), so they set off now; otherwise it ends the window already
## planned, and they set off when that window opened. `read_for` is how long they had been
## reading it by then (a spike is read from the hitter's arm, through the block). `jump_reach`
## is their standing reach if they may jump for it.
static func meeting_for(ctx: RallyState, athlete: AthleteData, contact: Vector3, contact_time: float, ahead: bool,
		jump_reach: float = INF, readability: float = 1.0, read_for: float = 0.0) -> Meeting:
	var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if state == null:
		return null
	var from_time: float = ctx.movement_time if ahead else ctx.window_start
	var prior: PlayerMotion = motion_of(state) if ahead else state.window_motion
	return meeting(state, athlete, prior, contact, contact_time, from_time,
		maxf(MovementModel.reaction_time(athlete, readability) - read_for, 0.0), jump_reach, athlete.vertical_jump if jump_reach != INF else 0.0)

## Where `athlete` stood when the ball now arriving was sent, or is now with `ahead`.
static func standing_at(ctx: RallyState, athlete: AthleteData, ahead: bool) -> Vector3:
	var state: PlayerTrack = ctx.tracking_by_athlete[athlete]
	return motion_of(state).at(ctx.movement_time) if ahead else state.window_motion.at(ctx.window_start)

## M15: plans whoever plays the ball that ends this window to it, from where they were when
## the window opened, and corrects the window's record. `kind` is "attack", "set" or "pass".
## Returns how they meet it; null for a player with no track.
static func meet_ball(ctx: RallyState, athlete: AthleteData, contact: Vector3, kind: String, readability: float = 1.0,
		read_for: float = 0.0) -> Meeting:
	var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
	if state == null:
		return null
	ctx.ball_met_by = athlete
	var time: float = ctx.movement_time
	var reach: float = INF
	if kind == "attack":
		reach = hitting_reach(athlete)
	elif kind == "set":
		reach = float(athlete.standing_set_height)
	# The plan they have may already meet it: a hitter's approach, a receiver who read it.
	var body: Vector3 = motion_of(state).at(time)
	var plan := Meeting.new()
	plan.motion = state.motion
	plan.gap = _flat_distance(body, contact)
	plan.low_by = maxf(contact.y - reach - body.y, 0.0) if kind == "attack" else 0.0
	if plan.gap > 0.05 or plan.low_by > 0.1 or (kind == "set" and contact.y - reach - body.y > 0.1):
		var again := meeting_for(ctx, athlete, contact, time, false, reach, readability, read_for)
		if kind == "set" and (again.gap > 0.05 or again.low_by > 0.0):
			# No time to get up for it, or too high: they play it standing.
			again = meeting_for(ctx, athlete, contact, time, false, INF, readability, read_for)
		if plan.low_by > 0.1 or again.gap <= plan.gap + 0.0001:
			plan = again
			_set_motion(state, athlete, plan.motion, contact, state.phase, state.movement_state, state.movement_intent, ctx.window_start, time)
			MovementCheck.window(ctx, athlete, state)
			RallyRecorder.correct_snapshot(state)
	return plan

## Whether a hitter's plan already has them up for a ball at `contact` at `time`.
static func is_up_at(state: PlayerTrack, athlete: AthleteData, contact: Vector3, time: float) -> bool:
	var body: Vector3 = motion_of(state).at(time)
	return _flat_distance(body, contact) <= 0.05 and hitting_reach(athlete) + body.y >= contact.y - 0.1

## Whether a player was going somewhere, or in the air, when the window opened.
static func is_moving(ctx: RallyState, athlete: AthleteData) -> bool:
	var motion: PlayerMotion = (ctx.tracking_by_athlete[athlete] as PlayerTrack).window_motion
	return motion.velocity_at(ctx.window_start).length() >= MovementModel.STANDING_SPEED or motion.jump_under_way(ctx.window_start) != null

## A chase round the net's post to a ball at `contact` in the opponents' free zone (10.1.2),
## by a player who stood still when it was sent.
static func run_round(ctx: RallyState, athlete: AthleteData, corner: Vector3, contact: Vector3) -> void:
	var state: PlayerTrack = ctx.tracking_by_athlete[athlete]
	var from: Vector3 = state.window_motion.at(ctx.window_start)
	var motion := PlayerMotion.standing(from)
	motion.add_move_round(athlete, from, Vector3(corner.x, 0.0, corner.z), Vector3(contact.x, 0.0, contact.z),
		ctx.window_start + MovementModel.reaction_time(athlete))
	_set_motion(state, athlete, motion, contact, "receive", "chase_round_the_post", "play_it_back", ctx.window_start, ctx.movement_time)
	ctx.ball_met_by = athlete
	MovementCheck.window(ctx, athlete, state)
	RallyRecorder.correct_snapshot(state)

## M15: the ball that ends this window is played at another moment than was planned (a set let
## drop, an overpass met early): everyone's plans run on, or stop sooner.
static func retime_window(ctx: RallyState, end_time: float) -> void:
	ctx.movement_time = end_time
	for athlete: AthleteData in ctx.tracking_by_athlete:
		var state: PlayerTrack = ctx.tracking_by_athlete[athlete]
		_read_window_end(state, ctx.window_start, end_time)
		RallyRecorder.correct_snapshot(state)

## M15: who goes up to block the set being played: every blocker who can get their hands near
## enough to where the hit should cross the net, in the set's flight. The reacting blocker
## takes it, and the others close up beside them on the side they come from ("beside",
## metres along the net).
static func _choose_jumpers(ctx: RallyState, start_time: float, end_time: float) -> void:
	ctx.block_jumpers = []
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y < ctx.rules.net_height:
		return
	var aim_z: float = _block_aim_z(contact)
	var going: Array[Dictionary] = []
	for blocker_plan: Dictionary in ctx.defensive_positioning_plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
		if state == null:
			continue
		var committed: AthleteData = blocker_plan.get("committed_to", null)
		var reaction: float = MovementModel.reaction_time(athlete) \
			+ (ThreatModel.COMMIT_DELAY if committed != null and committed != ctx.chosen_set_option.get("attacker", null) else 0.0)
		var takeoff: float = end_time + BLOCK_AFTER_HIT - SpikeJump.time_to_apex(athlete.vertical_jump)
		var from_z: float = motion_of(state).at(start_time).z
		var short: float = maxf(absf(aim_z - from_z) - MovementModel.shuffle_distance_in(athlete, takeoff - start_time - reaction), 0.0)
		if short <= BLOCK_SPAN:
			going.append({"athlete": athlete, "reaction": reaction, "from_z": from_z, "short": short, "aim_z": aim_z, "beside": 0.0})
	going.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (a["athlete"] == ctx.chosen_blocker) != (b["athlete"] == ctx.chosen_blocker):
			return a["athlete"] == ctx.chosen_blocker
		return float(a["short"]) < float(b["short"]))
	var left: int = 0
	var right: int = 0
	for index in range(1, going.size()):
		if float(going[index]["from_z"]) >= float(going[0]["from_z"]):
			left += 1
			going[index]["beside"] = BLOCK_SPACING * left
		else:
			right += 1
			going[index]["beside"] = -BLOCK_SPACING * right
	ctx.block_jumpers = going

## Where a block expects a hit from `contact` to cross the net: on its line to the middle of
## the court, HIT_AIM_DEPTH in (a deeper contact crosses further inside).
static func _block_aim_z(contact: Vector3) -> float:
	return lerpf(contact.z, 0.0, absf(contact.x) / (absf(contact.x) + HIT_AIM_DEPTH))

## M15: the block's jump, planned in the set's flight like the hitter's approach: each blocker
## who can get their hands to the hit shuffles to it and goes up, at the top when the ball
## gets to the net. Returns false for a player who isn't blocking this one.
static func _block_jump(ctx: RallyState, state: PlayerTrack, athlete: AthleteData, team_side: float, start_time: float, end_time: float) -> bool:
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO:
		return false
	var place: int = -1
	for index in range(ctx.block_jumpers.size()):
		if ctx.block_jumpers[index]["athlete"] == athlete:
			place = index
	if place < 0:
		return false
	var here: Vector3 = motion_of(state).at(start_time)
	var plan: Dictionary = ctx.block_jumpers[place]
	var target := Vector3(here.x, 0.0, float(plan["aim_z"]) + float(plan["beside"]))
	target.x = team_side * clampf(absf(here.x), 0.35, 0.8)
	target.y = athlete.block_height
	var top: float = end_time + BLOCK_AFTER_HIT
	var jump := meeting(state, athlete, motion_of(state), target, top, start_time, float(plan["reaction"]),
		blocking_reach(athlete), athlete.vertical_jump, Vector3.INF, BLOCK_DRIFT)
	if jump.gap == INF:
		# A quick: up where they stand, with the hitter rather than off the set.
		target.x = here.x
		target.z = here.z
		jump = meeting(state, athlete, motion_of(state), target, top, start_time, 0.0, blocking_reach(athlete), athlete.vertical_jump,
			Vector3.INF, BLOCK_DRIFT)
		if jump.gap == INF:
			return false
	state.approach_time = -1.0
	_set_motion(state, athlete, jump.motion, target, "set", "block_jump", "seal_net", start_time, end_time)
	return true

## Plans the block again for a set that is played elsewhere than it was planned (a rescue).
static func replan_block(ctx: RallyState) -> void:
	var match_data: TeamMatchData = ctx.team_without_ball_match_data
	if match_data == null:
		return
	var side: float = ctx.court_side_for(ctx.team_without_ball)
	_choose_jumpers(ctx, ctx.window_start, ctx.movement_time)
	for blocker_plan: Dictionary in ctx.defensive_positioning_plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		var state: PlayerTrack = ctx.tracking_by_athlete.get(athlete)
		if state == null:
			continue
		state.motion = state.window_motion
		if not _block_jump(ctx, state, athlete, side, ctx.window_start, ctx.movement_time):
			_apply_ground_plan(state, athlete, _block_plan_target(ctx, athlete, match_data, side), "set", "block_read", "close_attack_lane",
				ctx.window_start, ctx.movement_time)
		MovementCheck.window(ctx, athlete, state)
		RallyRecorder.correct_snapshot(state)

## The block's reach is judged from where the blockers are as the set is played, not from the
## spots they were sent to.
static func place_block_starts(ctx: RallyState) -> void:
	for blocker_plan: Dictionary in ctx.defensive_positioning_plan.get("blockers", []):
		var state: PlayerTrack = ctx.tracking_by_athlete.get(blocker_plan.get("athlete"))
		if state != null:
			var at: Vector3 = motion_of(state).at(ctx.movement_time)
			blocker_plan["start_position"] = Vector3(at.x, 0.0, at.z)

## A blocker's hands when the ball gets to the net: [their height, the body's place along it].
static func hands_at_block(ctx: RallyState, athlete: AthleteData) -> Array:
	var body: Vector3 = motion_of(ctx.tracking_by_athlete[athlete]).at(ctx.movement_time)
	return [blocking_reach(athlete) + body.y, body.z]

## M14: a slide to a stop ends on the player's own side of the net and in the free zone.
static func _keep_on_own_side(state: PlayerTrack, point: Vector3) -> Vector3:
	point = _on_own_side(state, point)
	if state.court != null:
		point = state.court.keep_in_free_zone(point)
	return point

## The server's sequence. With the serve's outcome, the contact is where the ball left the
## hand (its flight origin, on the ground below it); before the serve, a planned spot.
static func _build_serve_motion_plan(ctx: RallyState, athlete: AthleteData, team_side: float, outcome: AttemptOutcome = null) -> Dictionary:
	var half_length: float = ctx.court().half_length
	var serve_target: Vector3 = ctx.serve_target if ctx.serve_target != Vector3.ZERO else Vector3(-team_side * (half_length - 3.2), 0.0, 0.0)
	var serve_type: String = ctx.serve_type
	var runup_length: float = 0.0
	var horizontal_jump: float = 0.0
	# Only as high as the contact needs: a standing serve is hit with the feet on the floor.
	var jump_height: float = 0.0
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
		jump_height = minf(origin.y - hitting_reach(athlete), athlete.vertical_jump)
		if jump_height < MIN_JUMP:
			jump_height = 0.0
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
		"jump_height": jump_height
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

static func _blocker_plan(ctx: RallyState, athlete: AthleteData) -> Dictionary:
	for blocker_plan: Dictionary in ctx.defensive_positioning_plan.get("blockers", []):
		if blocker_plan.get("athlete") == athlete:
			return blocker_plan
	return {}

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
	state.motion = PlayerMotion.standing(at)
	state.window_motion = state.motion
	state.movement_state = "hold_shape"
	state.record_path = ctx.record_paths
	state.court = court if court != null else ctx.court()
	return state

static func _duplicate_tracking_snapshot(states: Dictionary) -> Dictionary:
	var duplicate: Dictionary = {}
	for key: String in states:
		duplicate[key] = (states[key] as PlayerTrack).copy()
	return duplicate
