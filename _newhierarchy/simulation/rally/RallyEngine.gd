extends RefCounted

class_name RallyEngine

const SetPlayAnalysisScript = preload("res://_newhierarchy/simulation/tactics/SetPlayAnalysis.gd")
const PlayerMovementPlannerScript = preload("res://_newhierarchy/simulation/team/PlayerMovementPlanner.gd")

var rng:RandomNumberGenerator
var workflow_log: SimulationEventLog
## When true, rally step messages are also printed to stdout (debug scenes).
var echo_to_console: bool = false

const CONTACT_HEIGHT_MARGIN: float = 0.35
const GRAVITY: float = 9.8
const RECEIVE_CONTACT_HEIGHT: float = 0.9
const DIG_CONTACT_HEIGHT: float = 0.8
## Flight times for touches that don't project their own trajectory: a missed dig
## dropping to the floor, and a touch-rule fault (play stops). Serve, attack and block
## fly with BallFlight (M2c); pass and set project their own.
const PLANNED_FLIGHT_TIMES := {"dig": 0.0, "fault": 0.0}
## Contacts a team may make before the ball must cross the net.
const MAX_TEAM_TOUCHES: int = 3
## The serve clock (rule 12.4.4): seconds the server has to serve after the whistle.
const SERVE_CLOCK_SECONDS: float = 8.0

## False for background matches (P2): the rally plays exactly the same, but the per-touch
## player snapshots and step messages that only replays and debug views read are not built.
var record_detail: bool = true

## Scales the chance of net faults (M6b); tests force them with a large value.
var net_fault_scale: float = 1.0
## A back-row take-off this far onto the attack line still counts as behind it (the line
## belongs to the front zone, but the sim's point feet are approximate).
const BACK_ROW_TAKEOFF_TOLERANCE: float = 0.02
## The setter's dump (M3): only off a pass that arrives on the setter's side within
## DUMP_MAX_NET_DISTANCE of the net and at least DUMP_OVER_TAPE above it, where the
## setter plays it; DUMP_RATE is the chance at full value (a
## dump rating of 100, a pass on the net and a short zone at least DUMP_OPEN_SPACE from
## every defender). A first guess for M10b.
const DUMP_MAX_NET_DISTANCE: float = 1.5
const DUMP_RATE: float = 0.6
const DUMP_OPEN_SPACE: float = 3.0
const DUMP_SPOT_DEPTH: float = 1.5
const DUMP_OVER_TAPE: float = 0.05
const DUMP_LANE_EDGE: float = 1.5
## Attacking an overpass (M3): the contact is this far into the attackers' own side, at
## least this far over the tape, and the hitter's block spot is within reach along the
## net. The chance of taking it rises from the base with game_read.
const OVERPASS_CONTACT_DEPTH: float = 0.5
const OVERPASS_MIN_OVER_TAPE: float = 0.2
const OVERPASS_REACH: float = 2.0
const OVERPASS_ATTACK_BASE: float = 0.5
const OVERPASS_DIFFICULTY: float = 0.5
## M6b (10.3): a ball in the net drops just on the team's own side, where it is played
## from about this height.
const NET_REBOUND_DEPTH: float = 0.4
const NET_SAVE_HEIGHT: float = 0.6
## A ball played back up (out of the net, back through the external space) goes to about
## here in the team's own court, rising this far above where it was played.
const PLAY_BACK_DEPTH: float = 3.5
const PLAY_BACK_HEIGHT: float = 1.2
const PLAY_BACK_RISE: float = 2.5
## 10.1.2: the chaser plays the ball at this height, after running round the post.
const EXTERNAL_PLAY_HEIGHT: float = 0.8
const POST_CLEARANCE: float = 1.0
## A blocker can reach over for a ball at least this far above the tape (14.6.1).
const REACH_OVER_MIN_HEIGHT: float = 0.2
## M6d, a hitter's awareness of a libero's front-zone finger set: the chance of missing
## it at game_read 0, how much full score pressure and a fast transition (any rally after
## the first attack) raise it, and how far under the tape a hitter who noticed plays it.
const LIBERO_SET_MISS_BASE: float = 0.5
const LIBERO_SET_MISS_PRESSURE: float = 1.0
const LIBERO_SET_MISS_TRANSITION: float = 1.5
const LIBERO_SET_UNDER_TAPE: float = 0.05
## Safety net against endless rallies: once this many attacks have been made, the next dig
## or cover misses. Real rallies almost never get near it; it exists so a balance bug can't
## hang a match.
const MAX_ATTACKS_PER_RALLY: int = 25
## How well a player reads where an incoming ball will land: the standard deviation of
## their misjudgement, in metres, from LEAVE_READ_BEST (game_read 1) to
## LEAVE_READ_BEST + LEAVE_READ_SPREAD (game_read 0.2 or less).
## M10b: halved from 0.2 and 0.6, at which receivers left 6 % of the serves that were in,
## several times the real rate.
const LEAVE_READ_BEST: float = 0.1
const LEAVE_READ_SPREAD: float = 0.3
## Decision 40(b): a fallback player who needs more of a lunge than this plays the second
## ball over as a free ball instead of setting; a free ball goes this far into the other
## court, this far over the tape.
const FREE_BALL_LUNGE: float = 0.75
const FREE_BALL_DEPTH: float = 6.0
const FREE_BALL_CLEARANCE: float = 1.5
## The dog shot (M3): the receiver attacks the serve on the first contact, a controlled
## shot from below the top of the net (legal: 13.2.4 forbids attacking a serve only from
## the front zone above the net). Tried only on a serve this easy or easier (PassAttempt
## difficulty), more often the easier it is, at the team's `dog_shot_rate`. The shot is
## judged with the mean of reception and spike; the set difficulty it is played at rises
## from the base with the serve's difficulty.
const DOG_SHOT_MAX_DIFFICULTY: float = 0.45
const DOG_SHOT_SET_DIFFICULTY: float = 0.35
const DOG_SHOT_UNDER_TAPE: float = 0.1
const DOG_SHOT_MIN_CONTACT: float = 0.6
## The one player who has a gift for it (the user's easter egg): a bigger window, more
## tries and a better shot. Matched on the full name, so no other player gets it.
const DOG_SHOT_SPECIALIST := "Kevin Rudd"
const DOG_SHOT_SPECIALIST_DIFFICULTY: float = 0.6
const DOG_SHOT_SPECIALIST_RATE: float = 2.0
const DOG_SHOT_SPECIALIST_SKILL: float = 25.0

func _init(_rng, _workflow_log: SimulationEventLog = null) -> void:
	rng = _rng
	workflow_log = _workflow_log

func resolve(ctx: RallyState) -> RallyState:
	for match_data in [ctx.serving_team_match_data, ctx.receiving_team_match_data]:
		if match_data != null:
			match_data.behaviour_cache = {}
	var result := _resolve(ctx)
	for match_data in [ctx.serving_team_match_data, ctx.receiving_team_match_data]:
		if match_data != null:
			match_data.behaviour_cache = null
	return result

func _resolve(ctx: RallyState) -> RallyState:
	ctx.decide = _decide
	for match_data in [ctx.serving_team_match_data, ctx.receiving_team_match_data]:
		if match_data != null and match_data.decision_provider != null:
			match_data.decision_provider.begin_rally()
	ctx.record_paths = record_detail
	PlayerMovementPlannerScript.initialise_rally_tracking(ctx)
	_log_phase(ctx, "pre serve", "Choosing serving strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_serving_strategy(ctx)
	if not ctx.awaiting_decision.is_empty():
		return ctx
	_log_phase(ctx, "pre serve - receiving team", "Choosing serve-receive strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_receiving_strategy(ctx)

	var current_result: RallyState = ctx
	if ctx.serve_clock_expired:
		_record_rule_fault(ctx, ctx.server, AttemptResults.FAULT_SERVE_DELAY, "12.4.4",
			ctx.serving_team, ctx.receiving_team, "serve", {"serve_clock": SERVE_CLOCK_SECONDS})
	elif not _positional_fault(ctx):
		current_result = _resolve_serve(ctx)

	while not current_result.is_terminal and current_result.awaiting_decision.is_empty():
		match current_result.next_phase:
			SimEnums.Phase.Receive:

				_log_phase(ctx, "receive", "Executing receive. Choosing serve receiver/resolving outcome", current_result.team_with_ball)
				current_result = _resolve_pass(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Set:
				if current_result.chosen_set_option.is_empty():
					_assess_set_phase(current_result)
				_log_phase(ctx, "pass", "Defending team assessing likely set threats.", current_result.team_without_ball)
				_log_phase(ctx, "set", "Choosing set option.", current_result.team_with_ball)
				current_result = _resolve_set(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Attack:
				_log_phase(ctx, "attack", "Attackers reacting to the actual set trajectory.", current_result.team_with_ball)
				_log_phase(ctx, "defence", "Defending team reacting to set.", current_result.team_without_ball)
				_log_phase(ctx, "attack", "Attacker assessing defence and attack type.", current_result.team_with_ball)
				current_result = _resolve_attack(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Block:
				current_result = _resolve_block(current_result)
				if current_result.is_terminal: break

				_log_phase(ctx, "rally", "Resolving continuation after block phase.")
				current_result = _resolve_defence_phase(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Dig:
				_log_phase(ctx, "dig", "Executing dig or block cover.", current_result.team_with_ball)
				current_result = _resolve_dig(current_result)
				if current_result.is_terminal: break

			_:
				push_error("RallyEngine: no handler for phase %d" % current_result.next_phase)
				break

	if current_result.awaiting_decision.is_empty():
		_log_rally_end(current_result)
	return current_result

func _resolve_serve(ctx: RallyState) -> RallyState:
	_log_phase(ctx, "serve", "Executing serve.", ctx.serving_team, ctx.server)
	var server: AthleteData = ctx.server
	if server == null and ctx.serving_team_match_data != null:
		server = ctx.serving_team_match_data.get_server()
	if server == null:
		server = ctx.serving_team.get_server()
	var attempt := ServeAttempt.new(server, ctx, rng)
	# Each touch's flight starts where the last one left the ball; for the serve that is
	# the server's hand.
	attempt.contact_point = _serve_contact_point(ctx, server, ctx.serving_team, ctx.court_side_for(ctx.serving_team))
	ctx.ball_position = attempt.contact_point
	ctx.ball_velocity = Vector3.ZERO

	var outcome := attempt.resolve()
	_check_screening(ctx, outcome)
	_apply_outcome(ctx, outcome)
	ctx.serve_read = _read_serve(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "serve", ctx.serving_team, ctx.team_with_ball)
	_log_action(ctx, "SERVE", outcome, ctx.serving_team)
	_ball_crossed_net(ctx)
	if outcome.metadata.has("net_cord"):
		_record_net_cord(ctx, outcome.metadata["net_cord"])

	ctx.next_phase = SimEnums.Phase.Receive
	return ctx

## A serve that clipped the tape and rolled over. It is the net's touch, not a player's
## (no actor), recorded so the replay shows the ball's new path and the record shows why
## the reception was hard.
func _record_net_cord(ctx: RallyState, net_cord: Dictionary) -> void:
	var outcome := AttemptOutcome.new()
	outcome.actor = null
	outcome.success = true
	outcome.terminal = false
	outcome.metadata["action"] = "net_cord"
	outcome.metadata["result"] = AttemptResults.NET_CORD_OVER
	outcome.metadata["flight_origin"] = _serialise_vector3(net_cord["origin"])
	outcome.metadata["gravity_scale"] = 1.0
	outcome.metadata["projected_topspin"] = 1.0
	outcome.metadata["projected_velocity"] = _serialise_vector3(net_cord["velocity"])
	outcome.metadata["projected_target_position"] = _serialise_vector3(net_cord["target"])
	outcome.metadata["projected_flight_time"] = float(net_cord["time"])
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "net_cord", ctx.serving_team, ctx.team_with_ball)
	_log_action(ctx, "NET CORD", outcome, ctx.serving_team)

func _resolve_pass(ctx: RallyState) -> RallyState:

	ctx.next_phase = SimEnums.Phase.Set

	# The receivers the roles allow for this spot decide between them who takes it (M3c).
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	var candidates: Array = strategy.receive_strategy.receiver_candidates_for_ball(
		ctx.team_with_ball_match_data,
		ctx.ball_position,
		ctx.court_side_for(ctx.team_with_ball)
	)
	if candidates.is_empty():
		var fallback: AthleteData = strategy.choose_passer_for_ball(ctx.team_with_ball_match_data, ctx.ball_position, ctx.court_side_for(ctx.team_with_ball))
		_play_first_contact(ctx, fallback, "receive")
		return ctx
	# Communication and familiarity have no data yet (ReceiverCall): neutral for now.
	var call: Dictionary = ReceiverCall.resolve(candidates, rng, ReceiverCall.NEUTRAL, ReceiverCall.NEUTRAL)
	call = _decide_receiver(ctx, candidates, call)
	var call_note := {"receive_call": str(call["call"])}
	if not (call["contested"] as Array).is_empty():
		call_note["contested_by"] = (call["contested"] as Array).map(func(a: AthleteData) -> String: return _athlete_name(a))
	if call["taker"] == null:
		_log_phase(ctx, "pass", "Both receivers left it.", ctx.team_with_ball)
		_ball_lands(ctx, call_note)
		return ctx
	if _dog_shoots(ctx, call["taker"], float(call["extra_difficulty"])):
		return _play_dog_shot(ctx, call["taker"])
	_log_phase(ctx, "pass", "Executing pass.", ctx.team_with_ball, call["taker"])
	_play_first_contact(ctx, call["taker"], "receive", float(call["extra_difficulty"]), call_note)
	return ctx

## Whether the receiver dog-shots this serve (M3): the team's tactic, an easy enough
## serve and a ball the receiver means to play (not one they'd leave). The receiving
## team's provider may call it either way (decision kind "dog_shot").
func _dog_shoots(ctx: RallyState, receiver: AthleteData, extra_difficulty: float) -> bool:
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	if receiver == null or strategy == null or ctx.incoming_flight.is_empty():
		return false
	var difficulty: float = PassAttempt.difficulty_for(PassAttempt.describe_incoming(ctx.incoming_flight, ctx.ball_velocity)) + extra_difficulty
	var specialist: bool = is_dog_shot_specialist(receiver)
	var window: float = DOG_SHOT_SPECIALIST_DIFFICULTY if specialist else DOG_SHOT_MAX_DIFFICULTY
	var ai_choice := false
	if strategy.dog_shot_rate > 0.0 and difficulty < window:
		var chance: float = strategy.dog_shot_rate * (1.0 - difficulty / window)
		if specialist:
			chance *= DOG_SHOT_SPECIALIST_RATE
		ai_choice = rng.randf() < chance
	if not ai_choice and strategy.dog_shot_rate <= 0.0:
		return false
	return bool(_decide(ctx, "dog_shot", ctx.team_with_ball, [true, false], ai_choice, receiver))

static func is_dog_shot_specialist(athlete: AthleteData) -> bool:
	return athlete != null and "%s %s" % [athlete.first_name, athlete.last_name] == DOG_SHOT_SPECIALIST

## The dog shot itself: an attack from where the receiver meets the serve, under the tape.
## The serving team is still setting up its defence, so no blocker has read it.
func _play_dog_shot(ctx: RallyState, receiver: AthleteData) -> RallyState:
	var contact: Vector3 = ctx.ball_position
	contact.y = clampf(contact.y, DOG_SHOT_MIN_CONTACT, ctx.rules.net_height - DOG_SHOT_UNDER_TAPE)
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, side)
	var lane: String = "middle"
	if contact_local.z > DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -DUMP_LANE_EDGE:
		lane = "right"
	var difficulty: float = PassAttempt.difficulty_for(PassAttempt.describe_incoming(ctx.incoming_flight, ctx.ball_velocity))
	var skill: float = (float(receiver.reception) + float(receiver.spike)) / 2.0
	if is_dog_shot_specialist(receiver):
		skill += DOG_SHOT_SPECIALIST_SKILL
	var option := {
		"attacker": receiver,
		"contact_position": contact,
		"attack_lane": lane,
		"court_bucket": "back",
		"spike_skill": skill,
		"set_difficulty": clampf(DOG_SHOT_SET_DIFFICULTY + difficulty, 0.0, 1.0),
		"horizontal_share": SpikeJump.BACK_HORIZONTAL_SHARE,
		"dog_shot": true,
	}
	ctx.ball_position = contact
	ctx.chosen_set_option = option
	var options: Array[Dictionary] = [option]
	ctx.set_options = options
	ctx.defensive_positioning_plan = SetPlayAnalysisScript.build_defensive_positioning_plan(
		ctx.court_side_for(ctx.team_without_ball), ctx.team_without_ball_match_data,
		ctx.strategy_for(ctx.team_without_ball), ctx.set_options)
	ctx.chosen_blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, option)
	ctx.incoming_flight = {}
	_log_phase(ctx, "attack", "Dog shot off the serve.", ctx.team_with_ball, receiver)
	return _play_attack(ctx, receiver, AttackAttempt.TYPE_CONTROLLED, skill)

## One first contact (M2d), whoever plays it and whatever sent the ball: the player may
## leave a ball the other team sent; otherwise PassAttempt plays it, with its difficulty
## read from the incoming ball.
func _play_first_contact(ctx: RallyState, player: AthleteData, phase: String, extra_difficulty: float = 0.0, note: Dictionary = {}) -> void:
	if _leaves_ball(ctx, player):
		_ball_lands(ctx, note)
		return
	if _touch_fault(ctx, player, phase):
		return
	var attempt := PassAttempt.new(player, ctx, rng)
	attempt.reach_distance = _distance_to_ball(ctx, ctx.team_with_ball_match_data, player, phase == "receive")
	attempt.forced_miss = ctx.attack_count >= MAX_ATTACKS_PER_RALLY
	attempt.extra_difficulty = extra_difficulty
	var outcome := attempt.resolve()
	outcome.metadata.merge(note, true)
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	var was_cover: bool = ctx.dig_is_cover
	ctx.dig_is_cover = false
	var label: String = "RECEIVE" if str(outcome.metadata.get("action", "")) == "receive" else ("COVER" if was_cover else "DIG")
	_after_first_contact(ctx, outcome, str(outcome.metadata.get("action", phase)), label)

## Routes the rally on a reception or dig result. A pass the team can play goes to the
## setter. An overpass (going in or out) crosses to the other side, which may play it or
## leave it. A shank, or a dig that never reached the ball, comes down and is landed.
## A ball-handling fault has already ended the rally.
func _after_first_contact(ctx: RallyState, outcome: AttemptOutcome, phase: String, label: String) -> void:
	var origin: Vector3 = ctx.ball_position
	var result: String = str(outcome.metadata.get("result", ""))
	var playable: bool = result in [AttemptResults.PASS_PERFECT, AttemptResults.PASS_PLAYABLE]
	if playable:
		ctx.last_pass_target = _vector3_from_metadata(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
		ctx.time_to_set_contact = float(outcome.metadata.get("projected_flight_time", 0.0))
		ctx.second_ball = _choose_second_ball(ctx, outcome.actor)
		_assess_set_phase(ctx, ctx.second_ball.get("player"))
		ctx.time_to_set_contact = 0.0
	_record_ball_touch(ctx, outcome, phase, ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, label, outcome, ctx.team_with_ball)
	if outcome.terminal:
		return
	if playable:
		ctx.incoming_flight = {}
	elif result in AttemptResults.OVERPASS_IN_PLAY or result == AttemptResults.PASS_OVERPASS_OUT:
		ctx.incoming_flight = _flight_from_record(origin, outcome, ctx.team_with_ball)
		if _crossed_outside_antennae(ctx, ctx.incoming_flight):
			# M6b (8.4.3, 10.1.2): out of the crossing space. A first hit may be chased into
			# the opponents' free zone and played back the same way; otherwise it is out.
			if not _chase_through_external_space(ctx, outcome):
				_ball_lands(ctx, {"out_kind": "outside_antenna", "rule": "8.4.3"})
				# Out the moment it crossed, wherever it comes down: the other team's point.
				var landed: AttemptOutcome = ctx.event_log.events.back()
				landed.metadata["result"] = AttemptResults.LANDING_OUT
				landed.point_winner = ctx.team_without_ball
				ctx.point_winner = ctx.team_without_ball
			return
		_send_over_as_free_ball(ctx)
		if result == AttemptResults.PASS_ATTACKABLE_OVERPASS:
			_plan_overpass_attack(ctx)
	elif result == AttemptResults.PASS_SHANK:
		ctx.incoming_flight = _flight_from_record(origin, outcome, ctx.team_with_ball)
		_ball_lands(ctx)
	elif result == AttemptResults.DIG_NOT_REACHED:
		_ball_lands(ctx)

## The rest of a touch's recorded flight, for the players who meet it next.
## Balls sent over this way (overpasses, sets over the net, our own shanks) are free
## balls: slow and readable from the moment they leave the hands.
func _flight_from_record(origin: Vector3, outcome: AttemptOutcome, sender_team: TeamData) -> Dictionary:
	var now: float = float(outcome.metadata.get("projected_flight_time", 0.0))
	return {
		"origin": origin,
		"velocity": _vector3_from_metadata(outcome.metadata.get("projected_velocity", {}), Vector3.ZERO),
		"gravity_scale": float(outcome.metadata.get("gravity_scale", 1.0)),
		"now": now,
		"read_time": now,
		"source": "free_ball",
		"readability": PassAttempt.READABILITY["free_ball"],
		"sender": outcome.actor,
		"sender_team": sender_team,
	}

## Whether the player about to play a ball the other team sent judges it out and leaves
## it. Their read of the landing spot is off by a random amount that shrinks with
## game_read, so a good reader rarely leaves a ball that lands in, and a poor one sometimes
## plays a ball that was going out (touching it keeps it in play). A team never leaves a
## ball it touched last: if that lands, in or out, it loses the point.
func _leaves_ball(ctx: RallyState, player: AthleteData) -> bool:
	var flight: Dictionary = ctx.incoming_flight
	# A snick is the exception: the blockers don't know they touched it, so they judge it
	# like any attack, and pay for leaving it if it lands out.
	if flight.is_empty() or player == null \
			or (flight.get("sender_team") == ctx.team_with_ball and not bool(flight.get("snick", false))):
		return false
	var landing: Dictionary = _flight_landing(flight)
	var read: float = clampf(float(player.game_read), 0.2, 1.0)
	var misjudgement: float = LEAVE_READ_BEST + LEAVE_READ_SPREAD * (1.0 - read)
	# Drawn in the reader's own frame so both ends of the court judge alike.
	var error_local := Vector3(rng.randfn(0.0, misjudgement), 0.0, rng.randfn(0.0, misjudgement))
	var perceived: Vector3 = landing["position"] + CourtGeometry.direction_to_world(error_local, ctx.court_side_for(ctx.team_with_ball))
	return not BallFlight.lands_in(perceived)

## M12 change 6: the receivers move on what they read of a serve in play, not on its true
## flight. The receiver whose zone it looks like reads where it will meet them and where it
## would land, off by an amount that shrinks with game_read (as when leaving a ball), and
## judges it in or out before moving.
func _read_serve(ctx: RallyState, outcome: AttemptOutcome) -> Dictionary:
	if str(outcome.metadata.get("result", "")) != AttemptResults.SERVE_IN_PLAY or ctx.receiving_team_match_data == null:
		return {}
	var side: float = ctx.court_side_for(ctx.receiving_team)
	var meets: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
	var landing: Vector3 = _vector3_from_metadata(outcome.metadata.get("landing_position", {}), meets)
	var candidates: Array = ctx.strategy_for(ctx.receiving_team).receive_strategy.receiver_candidates_for_ball(
		ctx.receiving_team_match_data, meets, side)
	if candidates.is_empty():
		return {}
	var reader: AthleteData = candidates[0]["athlete"]
	var read: float = clampf(float(reader.game_read), 0.2, 1.0)
	var misjudgement: float = LEAVE_READ_BEST + LEAVE_READ_SPREAD * (1.0 - read)
	var error: Vector3 = CourtGeometry.direction_to_world(Vector3(rng.randfn(0.0, misjudgement), 0.0, rng.randfn(0.0, misjudgement)), side)
	return {"reader": reader, "point": meets + error, "in": BallFlight.lands_in(landing + error)}

func _flight_landing(flight: Dictionary) -> Dictionary:
	var origin: Vector3 = flight["origin"]
	var velocity: Vector3 = flight["velocity"]
	var gravity_scale: float = float(flight["gravity_scale"])
	var time: float = maxf(BallFlight.time_to_descend_to(origin, velocity, 0.0, gravity_scale), float(flight["now"]))
	return {"time": time, "position": BallFlight.position_at(origin, velocity, time, gravity_scale)}

## Nobody plays the ball, so it comes down. This is the moment a ball going out becomes a
## fault: in court, the team on whose side it lands loses the point; out, the team that
## touched it last loses it.
func _ball_lands(ctx: RallyState, note: Dictionary = {}) -> void:
	var flight: Dictionary = ctx.incoming_flight
	var origin: Vector3 = ctx.ball_position
	var velocity: Vector3 = Vector3.ZERO
	var gravity_scale: float = 1.0
	var time: float = 0.0
	var landing: Vector3 = Vector3(origin.x, 0.0, origin.z)
	var sender: AthleteData = ctx.last_toucher
	var sender_team: TeamData = ctx.team_without_ball
	if not flight.is_empty():
		var landed: Dictionary = _flight_landing(flight)
		var now: float = float(flight["now"])
		gravity_scale = float(flight["gravity_scale"])
		origin = BallFlight.position_at(flight["origin"], flight["velocity"], now, gravity_scale)
		velocity = BallFlight.velocity_at(flight["velocity"], now, gravity_scale)
		time = float(landed["time"]) - now
		landing = landed["position"]
		sender = flight.get("sender")
		sender_team = flight.get("sender_team", ctx.team_without_ball)
	var inside: bool = BallFlight.lands_in(landing)
	var loser: TeamData = sender_team
	if inside:
		loser = ctx.team_with_ball if ctx.court_side_for(ctx.team_with_ball) * landing.x >= 0.0 else ctx.team_without_ball
	var winner: TeamData = ctx.team_without_ball if loser == ctx.team_with_ball else ctx.team_with_ball

	var outcome := AttemptOutcome.new()
	outcome.actor = sender
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = winner
	outcome.metadata["action"] = "landing"
	outcome.metadata["result"] = AttemptResults.LANDING_IN if inside else AttemptResults.LANDING_OUT
	outcome.metadata["flight_origin"] = _serialise_vector3(origin)
	outcome.metadata["gravity_scale"] = gravity_scale
	outcome.metadata["projected_topspin"] = gravity_scale
	outcome.metadata["projected_velocity"] = _serialise_vector3(velocity)
	outcome.metadata["projected_target_position"] = _serialise_vector3(landing)
	outcome.metadata["projected_flight_time"] = time
	outcome.metadata.merge(note, true)
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	var other_team: TeamData = ctx.team_with_ball if sender_team == ctx.team_without_ball else ctx.team_without_ball
	_record_ball_touch(ctx, outcome, "landing", sender_team, other_team)
	_log_action(ctx, "BALL DOWN", outcome, sender_team)
	ctx.incoming_flight = {}

func _serialise_vector3(value: Vector3) -> Dictionary:
	return {"x": value.x, "y": value.y, "z": value.z}

## The ball crossed the net without being attacked (an overpass, or a set over the net):
## the other team plays it as its first contact, or attacks it (M3, _plan_overpass_attack).
func _send_over_as_free_ball(ctx: RallyState) -> void:
	_ball_crossed_net(ctx)
	_swap_team_with_ball(ctx)
	_reset_sideout_assessment(ctx)
	ctx.incoming_attack = {"block_result": "free_ball"}
	ctx.dig_is_cover = false
	ctx.next_phase = SimEnums.Phase.Dig

## An overpass the other team can attack (M3): a front-row player who can reach the
## ball where it comes over attacks it on the first contact, at a contact on their own side
## of the net (they may not reach across before it has crossed, 13.3.1, 14.3). The
## overpassing team has no time to read it, so the blockers stand where they are. Most good
## readers take the chance; a ball going out is left to land.
func _plan_overpass_attack(ctx: RallyState) -> void:
	var flight: Dictionary = ctx.incoming_flight
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	if flight.is_empty() or match_data == null or not BallFlight.lands_in(_flight_landing(flight)["position"]):
		return
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin: Vector3 = flight["origin"]
	var velocity: Vector3 = flight["velocity"]
	var gravity_scale: float = float(flight["gravity_scale"])
	var plane_x: float = CourtGeometry.to_world(Vector3(OVERPASS_CONTACT_DEPTH, 0.0, 0.0), side).x
	var time: float = BallFlight.time_to_plane_x(origin, velocity, plane_x)
	if time <= 0.0:
		return
	var contact: Vector3 = BallFlight.position_at(origin, velocity, time, gravity_scale)
	if contact.y < ctx.rules.net_height + OVERPASS_MIN_OVER_TAPE:
		return
	var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, side)
	var attacker: AthleteData = null
	var attacker_gap: float = INF
	for athlete in match_data.court_players:
		if athlete == null or match_data.is_libero(athlete) or not CourtCoordinateSystem.is_front_court(int(athlete.rotation_position)):
			continue
		if float(athlete.spike_height) < contact.y:
			continue
		var anchor: Vector3 = CourtGeometry.to_team_relative(
			match_data.get_phase_position_for_player(athlete, "block", side, athlete, false), side)
		var gap: float = absf(anchor.z - contact_local.z)
		if gap <= OVERPASS_REACH and gap < attacker_gap:
			attacker = athlete
			attacker_gap = gap
	if attacker == null or rng.randf() > OVERPASS_ATTACK_BASE + (1.0 - OVERPASS_ATTACK_BASE) * clampf(float(attacker.game_read), 0.0, 1.0):
		return
	var lane: String = "middle"
	if contact_local.z > DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -DUMP_LANE_EDGE:
		lane = "right"
	var option := {
		"attacker": attacker,
		"contact_position": contact,
		"attack_lane": lane,
		"court_bucket": "front",
		"spike_skill": float(attacker.spike),
		"set_difficulty": OVERPASS_DIFFICULTY,
		"horizontal_share": SpikeJump.FRONT_HORIZONTAL_SHARE,
		"overpass_attack": true,
		# M6b (13.3.1): an eager hitter meets it before it has fully crossed.
		"reached_over": rng.randf() < NetFaults.overpass_early_chance(float(attacker.game_read)),
	}
	# The overpass's record ran on to where a dig would have met it; it ends at the attack.
	if not ctx.event_log.events.is_empty():
		var pass_outcome: AttemptOutcome = ctx.event_log.events.back()
		var recorded_time: float = float(pass_outcome.metadata.get("projected_flight_time", time))
		pass_outcome.metadata["projected_target_position"] = _serialise_vector3(contact)
		pass_outcome.metadata["projected_flight_time"] = time
		var snapshot: Dictionary = pass_outcome.metadata.get("ball_snapshot", {})
		if not snapshot.is_empty():
			snapshot["position"] = _serialise_vector3(contact)
		ctx.ball_time -= maxf(recorded_time - time, 0.0)
	ctx.ball_position = contact
	ctx.chosen_set_option = option
	var options: Array[Dictionary] = [option]
	ctx.set_options = options
	ctx.defensive_positioning_plan = SetPlayAnalysisScript.build_defensive_positioning_plan(
		ctx.court_side_for(ctx.team_without_ball), ctx.team_without_ball_match_data,
		ctx.strategy_for(ctx.team_without_ball), ctx.set_options)
	ctx.chosen_blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, option)
	ctx.incoming_flight = {}
	ctx.next_phase = SimEnums.Phase.Attack

func _resolve_set(ctx:RallyState) -> RallyState:

	ctx.next_phase = SimEnums.Phase.Attack

	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	var chosen: AthleteData = ctx.second_ball.get("player")
	if chosen != null and chosen != ctx.last_toucher:
		# Decision 40: who could get to it was settled when the pass was played.
		if bool(ctx.second_ball.get("free_ball", false)):
			return _play_free_ball(ctx, chosen)
		setter = chosen
	if setter != null and setter == ctx.last_toucher:
		# The setter took the first ball, so someone else sets: the backup, else the best
		# hands (their roles' set priorities, M5e). The set options were read for the usual
		# setter; read them again so the stand-in isn't also the attacker.
		setter = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng, setter)
		_assess_set_phase(ctx, setter)
	elif ctx.chosen_set_option.is_empty():
		_assess_set_phase(ctx, setter)
	var set_origin: Vector3 = ctx.last_pass_target if ctx.last_pass_target != Vector3.ZERO else ctx.ball_position
	if _setter_dumps(ctx, setter, set_origin):
		return _resolve_dump(ctx, setter, set_origin)
	_log_phase(ctx, "set", "Executing set.", ctx.team_with_ball, setter)
	if _touch_fault(ctx, setter, "set"):
		return ctx
	var attempt := SetAttempt.new(setter, ctx, rng)

	var outcome := attempt.resolve()
	ctx.second_ball = {}
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "set", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "SET", outcome, ctx.team_with_ball)
	ctx.incoming_flight = {}
	if not outcome.terminal and ctx.team_with_ball_match_data != null:
		# What the opponents get to see of this setter's habits (M3b).
		var lane := str(ctx.chosen_set_option.get("attack_lane", "middle"))
		var history: Dictionary = ctx.team_with_ball_match_data.set_lane_history
		history[lane] = int(history.get(lane, 0)) + 1
	if str(outcome.metadata.get("result", "")) == AttemptResults.SET_IMPERFECT_OVER_NET:
		ctx.incoming_flight = _flight_from_record(set_origin, outcome, ctx.team_with_ball)
		_send_over_as_free_ball(ctx)

	return ctx

func _resolve_attack(ctx:RallyState) -> RallyState:
	var attacker: AthleteData = ctx.chosen_set_option.get("attacker", null)
	if attacker == null:
		attacker = ctx.strategy_for(ctx.team_with_ball).choose_attacker(ctx.team_with_ball_match_data, rng)
	if _hitter_misses_set(ctx):
		return _rescue_bad_set(ctx, attacker)
	_log_phase(ctx, "attack", "Executing spike.", ctx.team_with_ball, attacker)
	return _play_attack(ctx, attacker)

## One attack hit by `attacker` from `ctx.chosen_set_option`'s contact: the touch rules,
## the attack-hit and net faults, then the flight to the block.
func _play_attack(ctx: RallyState, attacker: AthleteData, forced_type: String = "", skill_override: float = -1.0) -> RallyState:
	ctx.next_phase = SimEnums.Phase.Block
	if _touch_fault(ctx, attacker, "attack"):
		return ctx
	if forced_type.is_empty() and _hitter_notices_libero_set(ctx, attacker):
		# Attacked from below the top of the net, which is legal (19.3.1.4): a soft ball over.
		# The hitter lets the set drop under the tape, so the set's record ends there.
		var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
		contact = _let_set_drop_to(ctx, contact, ctx.rules.net_height - LIBERO_SET_UNDER_TAPE)
		ctx.chosen_set_option["contact_position"] = contact
		ctx.chosen_set_option["libero_set_noticed"] = true
		forced_type = AttackAttempt.TYPE_TIP
	if _attack_rule_fault(ctx, attacker):
		return ctx
	if _hitter_net_fault(ctx, attacker):
		return ctx
	if _reaches_beyond_net(ctx, attacker):
		return ctx
	ctx.attack_count += 1
	var attempt := AttackAttempt.new(attacker, ctx, rng)
	attempt.forced_type = forced_type
	attempt.skill_override = skill_override

	var outcome := attempt.resolve()
	if bool(ctx.chosen_set_option.get("dump", false)):
		outcome.metadata["dump"] = true
	if bool(ctx.chosen_set_option.get("overpass_attack", false)):
		outcome.metadata["overpass_attack"] = true
	if bool(ctx.chosen_set_option.get("dog_shot", false)):
		outcome.metadata["dog_shot"] = true
	if bool(ctx.chosen_set_option.get("libero_set_noticed", false)):
		outcome.metadata["libero_set_noticed"] = true
	if ctx.chosen_set_option.has("bad_set_rescue"):
		outcome.metadata["bad_set_rescue"] = ctx.chosen_set_option["bad_set_rescue"]
	if _ball_out_of_net(ctx, attacker, outcome):
		return ctx
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "attack", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "DUMP" if outcome.metadata.has("dump") else "SPIKE", outcome, ctx.team_with_ball)
	_ball_crossed_net(ctx)
	ctx.incoming_flight = {}

	return ctx

## Where the last set is when it has come down to `height` (M6d's under-the-tape attack),
## with the set's record and the rally clock moved on to that moment. The set flew from
## its origin with its recorded velocity; returns `contact` unchanged if it was already low
## enough, and just lowered if the set's record is missing.
func _let_set_drop_to(ctx: RallyState, contact: Vector3, height: float) -> Vector3:
	if contact.y <= height:
		return contact
	var set_outcome: AttemptOutcome = null if ctx.event_log.events.is_empty() else ctx.event_log.events.back()
	if set_outcome == null or str(set_outcome.metadata.get("action", "")) != "set" or not set_outcome.metadata.has("projected_velocity"):
		contact.y = height
		return contact
	var velocity: Vector3 = _vector3_from_metadata(set_outcome.metadata["projected_velocity"], Vector3.ZERO)
	var gravity_scale: float = float(set_outcome.metadata.get("gravity_scale", 1.0))
	var duration: float = float(set_outcome.metadata.get("projected_flight_time", 0.0))
	var arrival: Vector3 = _vector3_from_metadata(set_outcome.metadata.get("projected_target_position", {}), contact)
	var origin: Vector3 = arrival - velocity * duration - Vector3(0.0, -0.5 * BallFlight.GRAVITY * gravity_scale * duration * duration, 0.0)
	var time: float = BallFlight.time_to_descend_to(origin, velocity, height, gravity_scale)
	if time <= duration:
		contact.y = height
		return contact
	var lowered: Vector3 = BallFlight.position_at(origin, velocity, time, gravity_scale)
	set_outcome.metadata["projected_target_position"] = _serialise_vector3(lowered)
	set_outcome.metadata["projected_flight_time"] = time
	var snapshot: Dictionary = set_outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = _serialise_vector3(lowered)
	ctx.ball_time += time - duration
	ctx.ball_position = lowered
	return lowered

## M6d: whether the hitter notices that the ball they are about to attack came from a
## libero's finger set in the front zone (19.3.1.4), so that they take it below the top of
## the net. False when there is nothing to notice. Missing it is likelier with a poorer
## read, under score pressure and in a fast transition; a miss attacks it above the net,
## which `_attack_rule_fault` then calls.
func _hitter_notices_libero_set(ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null or not bool(ctx.chosen_set_option.get("libero_front_zone_overhand_set", false)):
		return false
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	return rng.randf() >= libero_set_miss_chance(ctx, attacker)

## The chance a hitter misses that the set came from a libero's front-zone finger set.
static func libero_set_miss_chance(ctx: RallyState, attacker: AthleteData) -> float:
	var own: int = ctx.team_a_points if ctx.team_with_ball == ctx.team_a else ctx.team_b_points
	var other: int = ctx.team_b_points if ctx.team_with_ball == ctx.team_a else ctx.team_a_points
	var pressure: float = PressureModel.pressure(own, other, ctx.rules.points_for_set(ctx.set_number),
		ctx.rules.is_deciding_set(ctx.set_number))
	var chance: float = LIBERO_SET_MISS_BASE * (1.0 - clampf(float(attacker.game_read), 0.0, 1.0)) \
		* (1.0 + LIBERO_SET_MISS_PRESSURE * pressure)
	if ctx.attack_count > 0:
		chance *= LIBERO_SET_MISS_TRANSITION
	return clampf(chance, 0.0, 1.0)

## Whether the setter dumps the second ball over instead of setting (M3, decision 20): a
## decision, not the legacy 1-in-30 roll. Only a front-row setter whose role allows it
## (`can_dump`), never a libero, and only off a pass tight to the net. They weigh their
## `dump` rating against how open the short zone looks, from their noisy read of where the
## blockers and the back-court defence stand.
func _setter_dumps(ctx: RallyState, setter: AthleteData, origin: Vector3) -> bool:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	if setter == null or match_data == null or match_data.is_libero(setter):
		return false
	if not CourtCoordinateSystem.is_front_court(int(setter.rotation_position)):
		return false
	if not bool(RoleResolver.behaviours_for(match_data, setter).get("can_dump", false)):
		return false
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin_local: Vector3 = CourtGeometry.to_team_relative(origin, side)
	var tightness: float = clampf(1.0 - origin_local.x / DUMP_MAX_NET_DISTANCE, 0.0, 1.0)
	if tightness <= 0.0 or origin_local.x <= 0.0 or origin.y < ctx.rules.net_height + DUMP_OVER_TAPE:
		return false
	# Where the dump would land, in the defenders' frame, and how open it looks.
	var defending_side: float = ctx.court_side_for(ctx.team_without_ball)
	var spot_local := Vector3(DUMP_SPOT_DEPTH, 0.0, -origin_local.z)
	var misread: float = ThreatModel.misread_for(float(setter.game_read)) * AttackAttempt.READ_ERROR_METRES
	var nearest: float = DUMP_OPEN_SPACE
	for plan_key in ["blockers", "backcourt"]:
		for plan in ctx.defensive_positioning_plan.get(plan_key, []):
			var at: Vector3 = plan.get("start_position", plan.get("base_position", Vector3.ZERO))
			var local: Vector3 = CourtGeometry.to_team_relative(at, defending_side)
			var seen := Vector2(local.x + rng.randfn(0.0, misread), local.z + rng.randfn(0.0, misread))
			nearest = minf(nearest, seen.distance_to(Vector2(spot_local.x, spot_local.z)))
	var value: float = clampf(float(setter.dump) / 100.0, 0.0, 1.2) * tightness * clampf(nearest / DUMP_OPEN_SPACE, 0.0, 1.0)
	var dumps: bool = rng.randf() < DUMP_RATE * value
	# M7b: the team's provider may call the dump (or call it off); the AI's roll comes first.
	var called: Variant = _decide(ctx, "dump", ctx.team_with_ball, [true, false], dumps, setter)
	return bool(called) if called is bool else dumps

## The dump itself: the setter's second contact is an attack hit, a tip over the net
## from where the pass arrived, judged with their `dump` rating.
func _resolve_dump(ctx: RallyState, setter: AthleteData, origin: Vector3) -> RallyState:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var contact_local: Vector3 = CourtGeometry.to_team_relative(origin, side)
	var lane: String = "middle"
	if contact_local.z > DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -DUMP_LANE_EDGE:
		lane = "right"
	ctx.chosen_set_option = {
		"attacker": setter,
		"contact_position": origin,
		"attack_lane": lane,
		"court_bucket": "front",
		"spike_skill": float(setter.dump),
		"set_difficulty": 0.2,
		"horizontal_share": SpikeJump.FRONT_HORIZONTAL_SHARE,
		"dump": true,
	}
	_log_phase(ctx, "attack", "Setter dumps the second ball.", ctx.team_with_ball, setter)
	return _play_attack(ctx, setter, AttackAttempt.TYPE_TIP, float(setter.dump))

func _resolve_block(ctx:RallyState) -> RallyState:
	var blocker = ctx.chosen_blocker
	if blocker == null:
				blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	if blocker == null:
		blocker = ctx.strategy_for(ctx.team_without_ball).choose_blocker(ctx.team_without_ball_match_data, rng)
	_log_phase(ctx, "block", "Executing block.", ctx.team_without_ball, blocker)
	var attempt := BlockAttempt.new(blocker, ctx, rng)

	var outcome := attempt.resolve()
	if _block_rule_fault(ctx, blocker, outcome):
		return ctx
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "block", ctx.team_without_ball, ctx.team_with_ball)
	_log_action(ctx, "BLOCK ATTEMPT", outcome, ctx.team_without_ball)

	return ctx

## After a block that didn't end the rally, decide who plays the ball next. The block
## touch doesn't count as one of the blocking team's three, and a blocker may play the
## ball again straight away. A ball blocked back is covered by the attackers; anything
## else is dug by the blocking team, which now has the ball.
func _resolve_defence_phase(ctx:RallyState) -> RallyState:
	var block_outcome: AttemptOutcome = ctx.event_log.events.back()
	var block_result: String = str(block_outcome.metadata.get("result", AttemptResults.BLOCK_NO_TOUCH))
	ctx.incoming_attack = {
		"unblocked": str(block_outcome.metadata.get("reason", "")) == "no_reachable_blocker",
		"attacker": ctx.chosen_set_option.get("attacker", null),
		"spike_skill": float(ctx.chosen_set_option.get("spike_skill", 60.0)),
		"set_difficulty": float(ctx.chosen_set_option.get("set_difficulty", 0.45)),
		"block_result": block_result,
	}
	# Who sent the ball on: the hitter if the block didn't touch it, else the blocker (a
	# snick too, though nobody on court saw it).
	var snick: bool = block_result == AttemptResults.BLOCK_SNICK
	var touched: bool = block_result != AttemptResults.BLOCK_NO_TOUCH
	var sender: AthleteData = block_outcome.actor if touched else ctx.incoming_attack.get("attacker")
	var sender_team: TeamData = ctx.team_without_ball if touched else ctx.team_with_ball
	# A ball past the block is read from the hitter's arm, the whole flight; one off the
	# block's hands changed path at the block, so only the time since then counts. A
	# snick didn't change the path, so it reads like a ball past the block.
	var now: float = float(block_outcome.metadata.get("projected_flight_time", 0.0))
	var source: String = "block" if touched and not snick else "attack"
	ctx.incoming_flight = {
		"origin": _vector3_from_metadata(block_outcome.metadata.get("flight_origin", {}), ctx.ball_position),
		"velocity": _vector3_from_metadata(block_outcome.metadata.get("projected_velocity", {}), Vector3.ZERO),
		"gravity_scale": float(block_outcome.metadata.get("gravity_scale", 1.0)),
		"now": now,
		"read_time": now if source == "block" else float(ctx.attack_flight.get("time_to_dig", now)),
		"source": source,
		"readability": PassAttempt.READABILITY[source],
		"sender": sender,
		"sender_team": sender_team,
		"snick": snick,
	}
	ctx.dig_is_cover = block_result == AttemptResults.BLOCK_REFLECTION
	if not ctx.dig_is_cover:
		_swap_team_with_ball(ctx)
	ctx.team_touches = 0
	ctx.last_toucher = null
	_reset_sideout_assessment(ctx)
	ctx.next_phase = SimEnums.Phase.Dig
	if block_result == AttemptResults.BLOCK_KILL:
		# Straight down into the attackers' court: nobody gets to it.
		_ball_lands(ctx)
	return ctx

func _swap_team_with_ball(ctx: RallyState) -> void:
	var previous_team_without_ball: TeamData = ctx.team_without_ball
	var previous_team_without_ball_match_data: TeamMatchData = ctx.team_without_ball_match_data
	ctx.team_without_ball = ctx.team_with_ball
	ctx.team_without_ball_match_data = ctx.team_with_ball_match_data
	ctx.team_with_ball = previous_team_without_ball
	ctx.team_with_ball_match_data = previous_team_without_ball_match_data

## The first contact off an attack: the defence digs, or the attackers cover their own ball
## off the block. A dug ball goes to the setter like a serve reception.
func _resolve_dig(ctx: RallyState) -> RallyState:
	ctx.next_phase = SimEnums.Phase.Set
	var digger: AthleteData = choose_digger(ctx)
	_log_phase(ctx, "dig", "Executing dig.", ctx.team_with_ball, digger)
	_play_first_contact(ctx, digger, "dig")
	return ctx

## The court player nearest the ball where it comes down, from where each player actually
## is after the block phase. M5's dig behaviours replace this.
func choose_digger(ctx: RallyState) -> AthleteData:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	if match_data == null or match_data.court_players.is_empty():
		return null
	var best: AthleteData = null
	var best_distance: float = INF
	for athlete in match_data.court_players:
		if athlete == null:
			continue
		var distance: float = _distance_to_ball(ctx, match_data, athlete)
		if distance < best_distance:
			best_distance = distance
			best = athlete
	return best

## How far the player must move to the ball. For a serve reception it is measured from
## the player's spot in the reception formation, where they stood when the ball was
## served: the reach model counts the whole flight as time to move, so starting from a
## tracked position the planner already moved them to would count that movement twice.
func _distance_to_ball(ctx: RallyState, match_data: TeamMatchData, athlete: AthleteData, from_formation: bool = false) -> float:
	if match_data == null or athlete == null:
		return 0.0
	var side: float = ctx.court_side_for(match_data.team)
	var key: String = "%s::%s" % [match_data.team.team_name, match_data.player_key_for_athlete(athlete)]
	var position: Vector3
	if not from_formation and ctx.player_tracking_states.has(key):
		position = ctx.player_tracking_states[key]["position"]
	else:
		position = match_data.get_phase_position_for_player(athlete, "receive", side)
	var player_local: Vector3 = CourtGeometry.to_team_relative(position, side)
	var ball_local: Vector3 = CourtGeometry.to_team_relative(ctx.ball_position, side)
	return Vector2(player_local.x, player_local.z).distance_to(Vector2(ball_local.x, ball_local.z))

## Counts a team contact and checks the touch rules. On a fault (a fourth contact, or the
## same player twice in a row) the rally ends with the point to the other team, the fault
## is recorded as its own event, and this returns true. Ball-handling errors from the
## contact itself are M2b's.
func _touch_fault(ctx: RallyState, actor: AthleteData, phase: String) -> bool:
	var fault: String = touch_fault_for(ctx, actor)
	ctx.team_touches += 1
	ctx.last_toucher = actor
	if fault.is_empty():
		return false
	var outcome := AttemptOutcome.new()
	outcome.actor = actor
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = ctx.team_without_ball
	outcome.metadata["action"] = "fault"
	outcome.metadata["fault"] = fault
	outcome.metadata["attempted_phase"] = phase
	outcome.metadata["result"] = fault
	outcome.metadata["team_touches"] = ctx.team_touches
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "fault", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "FAULT", outcome, ctx.team_with_ball)
	return true

## Asks the team's DecisionProvider (M7b). The AI's choice is worked out first, always, so
## the random numbers drawn never depend on who decides. Returns the choice to use; a
## pending answer records the request (the rally stops) and returns the AI's choice so
## the rest of this attempt runs harmlessly until the engine notices.
func _decide(ctx: RallyState, kind: String, team: TeamData, options: Variant, ai_choice: Variant,
		actor: AthleteData = null) -> Variant:
	var match_data := _match_data_for_team(ctx, team)
	if match_data == null or match_data.decision_provider == null or not ctx.awaiting_decision.is_empty():
		return ai_choice
	var request := {
		"kind": kind, "team": match_data.team_slot, "actor": MatchStatsRecorder.athlete_key(actor),
		"options": options, "ai_choice": ai_choice, "rally": ctx.rally_number, "index": ctx.decision_count,
	}
	ctx.decision_count += 1
	var answer: Dictionary = match_data.decision_provider.decide(request)
	if bool(answer.get("pending", false)):
		ctx.awaiting_decision = request
		return ai_choice
	if not bool(answer.get("ai", false)):
		ctx.decisions.append({"kind": kind, "team": match_data.team_slot, "index": request["index"],
			"answer": answer.duplicate(true)})
	if kind == "serve_plan" and match_data.serve_clock_enabled \
			and float(answer.get("elapsed_seconds", 0.0)) > SERVE_CLOCK_SECONDS:
		ctx.serve_clock_expired = true
	return answer.get("choice", ai_choice)

func _decide_serve_plan(ctx: RallyState, plan: Dictionary) -> Dictionary:
	var ai := {
		"target": plan.get("target", Vector3.ZERO),
		"serve_type": str(plan.get("serve_type", "float")),
		"aggression": str(plan.get("aggression", "moderate")),
	}
	var options := {"serve_types": ["underarm", "float", "jump"], "aggressions": ["safety", "moderate", "aggressive"]}
	var choice: Variant = _decide(ctx, "serve_plan", ctx.serving_team, options, ai, ctx.server)
	if choice is Dictionary and choice != ai:
		plan = plan.duplicate()
		for key in choice:
			plan[key] = choice[key]
		plan["strategy"] = "manager"
	return plan

func _decide_receiver(ctx: RallyState, candidates: Array, call: Dictionary) -> Dictionary:
	# Candidates are {"athlete", "distance", …} (TeamReceiveStrategy).
	var keys: Array = []
	for candidate in candidates:
		keys.append(MatchStatsRecorder.athlete_key(candidate["athlete"]))
	var ai_key := MatchStatsRecorder.athlete_key(call["taker"]) if call["taker"] != null else ""
	var choice := str(_decide(ctx, "receiver", ctx.team_with_ball, keys, ai_key))
	if choice == ai_key:
		return call
	var taker: AthleteData = null
	for candidate in candidates:
		if MatchStatsRecorder.athlete_key(candidate["athlete"]) == choice:
			taker = candidate["athlete"]
	return {"taker": taker, "extra_difficulty": 0.0, "call": "manager", "contested": []}

func _decide_set_option(ctx: RallyState, setter: AthleteData) -> Dictionary:
	if ctx.set_options.is_empty():
		return ctx.chosen_set_option
	var summary: Array = []
	var ai_index := -1
	for i in range(ctx.set_options.size()):
		var option: Dictionary = ctx.set_options[i]
		if ai_index < 0 and is_same(option, ctx.chosen_set_option):
			ai_index = i
		summary.append({"index": i, "attacker": MatchStatsRecorder.athlete_key(option.get("attacker")),
			"lane": str(option.get("attack_lane", "")), "bucket": str(option.get("court_bucket", ""))})
	var choice := int(_decide(ctx, "set_option", ctx.team_with_ball, summary, ai_index, setter))
	if choice == ai_index or choice < 0 or choice >= ctx.set_options.size():
		return ctx.chosen_set_option
	return ctx.set_options[choice]

func _decide_blocker(ctx: RallyState) -> AthleteData:
	var keys: Array = []
	var by_key := {}
	for blocker_plan in ctx.defensive_positioning_plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete != null:
			keys.append(MatchStatsRecorder.athlete_key(athlete))
			by_key[keys.back()] = athlete
	if keys.is_empty():
		return ctx.chosen_blocker
	var ai_key := MatchStatsRecorder.athlete_key(ctx.chosen_blocker)
	var choice := str(_decide(ctx, "block", ctx.team_without_ball, keys, ai_key))
	return by_key.get(choice, ctx.chosen_blocker) if choice != ai_key else ctx.chosen_blocker

## Screening (rule 12.5, M6c): a serve in play that the serving team hid from a
## receiver behind a group of players, and that passes over them, becomes a serve fault
## (12.6.2.3): point and service to the receivers.
func _check_screening(ctx: RallyState, outcome: AttemptOutcome) -> void:
	if str(outcome.metadata.get("result", "")) != AttemptResults.SERVE_IN_PLAY:
		return
	if ctx.serving_team_match_data == null or ctx.receiving_team_match_data == null:
		return
	var players := Screening.line_up(ctx.serving_team_match_data, ctx.court_side_for(ctx.serving_team),
		ctx.receiving_team_match_data, ctx.court_side_for(ctx.receiving_team))
	var velocity: Vector3 = _vector3_from(outcome.metadata.get("projected_velocity", {}))
	var screen := Screening.check(ctx.ball_position, velocity, float(outcome.metadata.get("gravity_scale", 1.0)),
		players["screeners"], players["receivers"])
	if not bool(screen["screened"]):
		return
	outcome.success = false
	outcome.service_error = true
	outcome.terminal = true
	outcome.point_winner = ctx.team_with_ball
	outcome.metadata["result"] = AttemptResults.SERVE_FAULT
	outcome.metadata["fault_kind"] = "screening"
	outcome.metadata["rule"] = "12.6.2.3"
	outcome.metadata["screened_receivers"] = screen["receivers"]
	outcome.metadata["screeners"] = screen["screeners"]
	outcome.metadata.erase("net_cord")
	ctx.incoming_flight = {}

static func _vector3_from(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Dictionary:
		return Vector3(float(value.get("x", 0.0)), float(value.get("y", 0.0)), float(value.get("z", 0.0)))
	return Vector3.ZERO

## Positional faults as the server hits (rule 7.5, M6): the serving team is judged
## first (12.7.1), then the receivers. A fault ends the rally before the serve, with the
## point to the other team; the player out of position is the fault's actor.
func _positional_fault(ctx: RallyState) -> bool:
	for serving in [true, false]:
		var team: TeamData = ctx.serving_team if serving else ctx.receiving_team
		var match_data: TeamMatchData = ctx.serving_team_match_data if serving else ctx.receiving_team_match_data
		if match_data == null:
			continue
		var faults := RotationOverlap.team_faults(match_data, ctx.court_side_for(team), serving)
		if faults.is_empty():
			continue
		var fault: Dictionary = faults[0]
		var offender: AthleteData = match_data.court_players[int(fault["positions"][1]) - 1]
		var other: TeamData = ctx.receiving_team if serving else ctx.serving_team
		_record_rule_fault(ctx, offender, AttemptResults.FAULT_POSITIONAL, str(fault["rule"]), team, other, "serve",
			{"positions": fault["positions"], "overlap": fault["kind"]})
		return true
	return false

## Attack-hit faults (M6): a back-row player whose take-off is in front of the attack
## line and who hits the ball above the net (13.3.3), and any attack above the net off a
## libero's overhand finger set from the front zone (19.3.1.4, 13.3.6). Contact is always above the
## net for a spike, so the height test only matters once M3 adds attacks below it.
func _attack_rule_fault(ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null:
		return false
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	if bool(ctx.chosen_set_option.get("libero_front_zone_overhand_set", false)):
		_record_rule_fault(ctx, attacker, AttemptResults.FAULT_LIBERO_SET_ATTACK, "19.3.1.4",
			ctx.team_with_ball, ctx.team_without_ball, "attack", {"also_rule": "13.3.6"})
		return true
	if CourtCoordinateSystem.is_front_court(int(attacker.rotation_position)):
		return false
	var contact_distance: float = CourtGeometry.to_team_relative(contact, side).x
	var share: float = float(ctx.chosen_set_option.get("horizontal_share", SpikeJump.BACK_HORIZONTAL_SHARE))
	var takeoff: float = SpikeJump.takeoff_distance(attacker, contact_distance, share)
	if takeoff >= CourtGeometry.ATTACK_LINE - BACK_ROW_TAKEOFF_TOLERANCE:
		return false
	_record_rule_fault(ctx, attacker, AttemptResults.FAULT_BACK_ROW_ATTACK, "13.3.3",
		ctx.team_with_ball, ctx.team_without_ball, "attack", {"takeoff_distance": takeoff})
	return true

## A hitter touching the net or crossing the centre line (M6b), from how tight the set
## was: the blocking team wins the point.
func _hitter_net_fault(ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null:
		return false
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO:
		return false
	var distance := absf(CourtGeometry.to_team_relative(contact, ctx.court_side_for(ctx.team_with_ball)).x)
	var chances := NetFaults.hitter_chances(attacker, distance, str(ctx.chosen_set_option.get("set_quality", "")) == "imperfect" \
		or float(ctx.chosen_set_option.get("set_difficulty", 0.0)) > 0.6)
	var fault := _net_fault_roll(chances)
	if fault.is_empty():
		return false
	_record_rule_fault(ctx, attacker, fault, _net_rule(fault), ctx.team_with_ball, ctx.team_without_ball, "attack",
		{"tightness": chances["tightness"]})
	return true

## A block's faults (M6b): a back-row player or a libero who completes a block (14.6.2,
## 14.6.3), then the blocker touching the net or crossing the centre line, more likely
## after a long move along the net. The attacking team wins the point.
func _block_rule_fault(ctx: RallyState, blocker: AthleteData, outcome: AttemptOutcome) -> bool:
	if blocker == null:
		return false
	var touched := str(outcome.metadata.get("result", "")) != AttemptResults.BLOCK_NO_TOUCH
	var blocking_data := ctx.team_without_ball_match_data
	if touched and blocking_data != null and (blocking_data.is_libero(blocker) \
			or not CourtCoordinateSystem.is_front_court(int(blocker.rotation_position))):
		_record_rule_fault(ctx, blocker, AttemptResults.FAULT_ILLEGAL_BLOCK,
			"14.6.3" if blocking_data.is_libero(blocker) else "14.6.2", ctx.team_without_ball, ctx.team_with_ball, "block", {})
		return true
	if str(outcome.metadata.get("reason", "")) == "no_reachable_blocker":
		return false  # nobody jumped
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var moved := 0.0
	for blocker_plan in ctx.defensive_positioning_plan.get("blockers", []):
		if blocker_plan.get("athlete") == blocker:
			var start: Vector3 = blocker_plan.get("start_position", contact)
			moved = absf(start.z - contact.z)
	var chances := NetFaults.blocker_chances(moved)
	var fault := _net_fault_roll(chances)
	if fault.is_empty():
		return false
	_record_rule_fault(ctx, blocker, fault, _net_rule(fault), ctx.team_without_ball, ctx.team_with_ball, "block",
		{"moved_along_net": moved})
	return true

## M6b, reaching beyond the net: an overpass attacked before it has crossed (13.3.1, the
## attackers' fault), or a set so tight that the blocker plays it in the hitters' space
## before the attack hit (14.6.1, the blockers' fault). Returns true if the rally ended.
func _reaches_beyond_net(ctx: RallyState, attacker: AthleteData) -> bool:
	if bool(ctx.chosen_set_option.get("reached_over", false)):
		_record_rule_fault(ctx, attacker, AttemptResults.FAULT_ATTACK_BEYOND_NET, "13.3.1", ctx.team_with_ball, ctx.team_without_ball,
			"attack", {"also_rule": "11.4.1"})
		return true
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	var distance: float = _closest_set_approach(ctx, contact)
	var blocking: TeamStrategy = ctx.strategy_for(ctx.team_without_ball)
	var chance: float = NetFaults.early_block_chance(distance, blocking.block_commit_tendency if blocking != null else 1.0) * net_fault_scale
	if chance <= 0.0 or rng.randf() >= chance:
		return false
	var blocker: AthleteData = ctx.chosen_blocker
	if blocker == null:
		blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	if blocker == null or not CourtCoordinateSystem.is_front_court(int(blocker.rotation_position)):
		return false
	_record_rule_fault(ctx, blocker, AttemptResults.FAULT_BLOCK_BEYOND_NET, "14.6.1", ctx.team_without_ball, ctx.team_with_ball,
		"block", {"also_rule": "14.3", "contact_distance": distance})
	return true

## How close to the net (metres, on the attackers' side) the ball came between the set and
## the hitter's contact while high enough over the tape for a blocker to reach over for it:
## the set's path for a set, else the contact itself.
func _closest_set_approach(ctx: RallyState, contact: Vector3) -> float:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var closest: float = CourtGeometry.to_team_relative(contact, side).x
	var set_outcome: AttemptOutcome = null if ctx.event_log.events.is_empty() else ctx.event_log.events.back()
	if set_outcome == null or str(set_outcome.metadata.get("action", "")) != "set" or not set_outcome.metadata.has("projected_velocity"):
		return closest
	var flight := _set_flight(set_outcome)
	var t: float = 0.0
	while t <= float(flight["duration"]):
		var point: Vector3 = BallFlight.position_at(flight["origin"], flight["velocity"], t, 1.0)
		if point.y >= ctx.rules.net_height + REACH_OVER_MIN_HEIGHT:
			closest = minf(closest, CourtGeometry.to_team_relative(point, side).x)
		t += SetAttempt.CONTACT_SAMPLE_STEP
	return closest

## M6b (rule 10.3): a ball driven into the net drops off it, and while the team still has a
## touch left a team-mate (not the player who drove it there) may play it out of the net.
## The rebound is damped: it falls almost straight down just on the team's own side. The
## save is played up if two touches are left (and a third player sends it over as a free
## ball), else straight over as a free ball. Returns true if the ball was saved.
func _ball_out_of_net(ctx: RallyState, attacker: AthleteData, outcome: AttemptOutcome) -> bool:
	if outcome.success or str(outcome.metadata.get("error_kind", "")) != "net" or ctx.team_touches >= MAX_TEAM_TOUCHES:
		return false
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var at_net: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), ctx.ball_position)
	if at_net.y < NET_SAVE_HEIGHT or not BallFlight.inside_antennae(at_net):
		return false
	var rebound: Vector3 = CourtGeometry.to_world(Vector3(NET_REBOUND_DEPTH, NET_SAVE_HEIGHT, CourtGeometry.to_team_relative(at_net, side).z), side)
	var drop: float = sqrt(2.0 * (at_net.y - NET_SAVE_HEIGHT) / BallFlight.GRAVITY)
	var available: float = float(outcome.metadata.get("projected_flight_time", 0.0)) + drop
	var saver: AthleteData = _first_to(ctx, rebound, available, [attacker])
	if saver == null:
		return false
	outcome.terminal = false
	outcome.point_winner = null
	outcome.metadata["result"] = AttemptResults.SPIKE_INTO_NET
	outcome.metadata["rule"] = "10.3"
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "attack", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "INTO THE NET", outcome, ctx.team_with_ball)
	ctx.ball_time += drop
	ctx.ball_position = rebound
	ctx.chosen_set_option = {}
	_play_back_up(ctx, saver, rebound, "out_of_net")
	return true

## Plays a ball that can't be set normally back up into the team's own court (a dig out of
## the net, a ball chased back through the external space), then over as a free ball: by
## `player` straight away if it is the team's last touch, else by the nearest team-mate.
func _play_back_up(ctx: RallyState, player: AthleteData, from: Vector3, kind: String) -> void:
	if ctx.team_touches + 1 >= MAX_TEAM_TOUCHES:
		_play_free_ball(ctx, player, from, kind)
		return
	if _touch_fault(ctx, player, "dig"):
		return
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var target: Vector3 = CourtGeometry.to_world(Vector3(PLAY_BACK_DEPTH, PLAY_BACK_HEIGHT, 0.0), side)
	var over := Vector3(lerpf(from.x, target.x, 0.5), maxf(from.y, PLAY_BACK_HEIGHT) + PLAY_BACK_RISE, lerpf(from.z, target.z, 0.5))
	var velocity: Vector3 = BallFlight.velocity_through(from, over, target, 1.0)
	var time: float = BallFlight.time_to_descend_to(from, velocity, PLAY_BACK_HEIGHT, 1.0)
	var lifted := AttemptOutcome.new()
	lifted.actor = player
	lifted.success = true
	lifted.terminal = false
	lifted.metadata["action"] = "dig"
	lifted.metadata["result"] = AttemptResults.PASS_PLAYABLE
	lifted.metadata[kind] = true
	lifted.metadata["flight_origin"] = _serialise_vector3(from)
	lifted.metadata["gravity_scale"] = 1.0
	lifted.metadata["projected_topspin"] = 1.0
	lifted.metadata["projected_velocity"] = _serialise_vector3(velocity)
	lifted.metadata["projected_target_position"] = _serialise_vector3(target)
	lifted.metadata["projected_flight_time"] = time
	ctx.event_log.add(lifted)
	_record_ball_touch(ctx, lifted, "dig", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "PLAYED BACK UP", lifted, ctx.team_with_ball)
	var next: AthleteData = _first_to(ctx, target, time, [player])
	if next == null:
		next = _nearest_to(ctx, target, [player])
	_play_free_ball(ctx, next, target, kind)

## The team-mate (not in `excluding`) who can get to `point` soonest, if any can within
## `time` seconds (running after reacting, then a lunge).
func _first_to(ctx: RallyState, point: Vector3, time: float, excluding: Array) -> AthleteData:
	var best: AthleteData = null
	var best_gap: float = 0.0
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or excluding.has(athlete):
			continue
		var from: Vector3 = _tracked_position(ctx, athlete)
		var distance := Vector2(point.x - from.x, point.z - from.z).length()
		var gap: float = distance - MovementModel.distance_in(athlete, time - MovementModel.reaction_time(athlete)) - MovementModel.LUNGE_REACH
		if gap <= 0.0 and (best == null or gap < best_gap):
			best = athlete
			best_gap = gap
	return best

func _nearest_to(ctx: RallyState, point: Vector3, excluding: Array) -> AthleteData:
	var best: AthleteData = null
	var best_distance: float = INF
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or excluding.has(athlete):
			continue
		var from: Vector3 = _tracked_position(ctx, athlete)
		var distance := Vector2(point.x - from.x, point.z - from.z).length()
		if distance < best_distance:
			best = athlete
			best_distance = distance
	return best

## Whether a ball sent over crosses the net's plane outside the antennae (8.4.3).
func _crossed_outside_antennae(ctx: RallyState, flight: Dictionary) -> bool:
	if flight.is_empty():
		return false
	var crossing: Dictionary = BallFlight.net_crossing(flight["origin"], flight["velocity"], ctx.rules.net_height, float(flight["gravity_scale"]))
	return not crossing.is_empty() and not BallFlight.inside_antennae(crossing["position"])

## M6b (10.1.2): a first-hit ball gone over outside the antennae may be chased into the
## opponents' free zone, round the post, and played back through the external space on
## the same side; the team then plays it over properly. Returns true if someone got to it.
func _chase_through_external_space(ctx: RallyState, outcome: AttemptOutcome) -> bool:
	if ctx.team_touches >= MAX_TEAM_TOUCHES:
		return false
	var flight: Dictionary = ctx.incoming_flight
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var played_at: float = BallFlight.time_to_descend_to(flight["origin"], flight["velocity"], EXTERNAL_PLAY_HEIGHT, float(flight["gravity_scale"]))
	if played_at <= 0.0:
		return false
	var point: Vector3 = BallFlight.position_at(flight["origin"], flight["velocity"], played_at, float(flight["gravity_scale"]))
	var point_local: Vector3 = CourtGeometry.to_team_relative(point, side)
	var post_local := Vector3(0.0, 0.0, signf(point_local.z) * (CourtGeometry.HALF_WIDTH + POST_CLEARANCE))
	var chaser: AthleteData = null
	var best_gap: float = INF
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete == null or athlete == outcome.actor:
			continue
		var from_local: Vector3 = CourtGeometry.to_team_relative(_tracked_position(ctx, athlete), side)
		var path: float = Vector2(from_local.x, from_local.z).distance_to(Vector2(post_local.x, post_local.z)) \
			+ Vector2(post_local.x, post_local.z).distance_to(Vector2(point_local.x, point_local.z))
		var gap: float = path - MovementModel.distance_in(athlete, played_at - MovementModel.reaction_time(athlete)) - MovementModel.LUNGE_REACH
		if gap <= 0.0 and gap < best_gap:
			chaser = athlete
			best_gap = gap
	if chaser == null:
		return false
	# The ball's record ends where the chaser plays it.
	outcome.metadata["projected_target_position"] = _serialise_vector3(point)
	outcome.metadata["projected_flight_time"] = played_at
	var snapshot: Dictionary = outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = _serialise_vector3(point)
	ctx.ball_position = point
	ctx.incoming_flight = {}
	ctx.chosen_set_option = {}
	_play_back_up(ctx, chaser, point, "external_space")
	return true

## One roll for both net faults: "" for none.
func _net_fault_roll(chances: Dictionary) -> String:
	var roll := rng.randf()
	var net := float(chances["net"]) * net_fault_scale
	if roll < net:
		return AttemptResults.FAULT_NET_TOUCH
	if roll < net + float(chances["centre_line"]) * net_fault_scale:
		return AttemptResults.FAULT_CENTRE_LINE
	return ""

static func _net_rule(fault: String) -> String:
	return "11.4.4" if fault == AttemptResults.FAULT_NET_TOUCH else "11.4.3"

func _record_rule_fault(ctx: RallyState, actor: AthleteData, fault: String, rule: String,
		faulting_team: TeamData, other_team: TeamData, phase: String, details: Dictionary) -> void:
	var outcome := AttemptOutcome.new()
	outcome.actor = actor
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = other_team
	outcome.metadata["action"] = "fault"
	outcome.metadata["fault"] = fault
	outcome.metadata["rule"] = rule
	outcome.metadata["attempted_phase"] = phase
	outcome.metadata["result"] = fault
	for key in details:
		outcome.metadata[key] = details[key]
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	_record_ball_touch(ctx, outcome, "fault", faulting_team, other_team)
	_log_action(ctx, "FAULT", outcome, faulting_team)

## The touch-rule fault the next contact by `actor` would commit, or "" if it is legal.
static func touch_fault_for(ctx: RallyState, actor: AthleteData) -> String:
	if ctx.team_touches >= MAX_TEAM_TOUCHES:
		return "four_touches"
	if actor != null and actor == ctx.last_toucher:
		return "double_contact"
	return ""

func _ball_crossed_net(ctx: RallyState) -> void:
	ctx.team_touches = 0
	ctx.last_toucher = null

func _apply_outcome(ctx: RallyState, outcome: AttemptOutcome) -> void:
	if outcome.terminal:
		ctx.is_terminal = true
		ctx.point_winner = outcome.point_winner

func _log_action(ctx: RallyState, action: String, outcome: AttemptOutcome, team: TeamData) -> void:
	if not record_detail and not echo_to_console:
		return
	var athlete_name := _athlete_name(outcome.actor)
	var result := str(outcome.metadata.get("result", ""))
	_emit_step(ctx,
		"[Rally %d] %s | %s: %s (%s)"
		% [ctx.rally_number, team.team_name, athlete_name, action, result]
	)

func _log_rally_end(ctx: RallyState) -> void:
	if not record_detail and not echo_to_console:
		return
	_emit_step(ctx, "[Rally %d] RALLY END: %s wins point" % [ctx.rally_number, ctx.point_winner.team_name])

func _athlete_name(athlete: AthleteData) -> String:
	if athlete == null:
		return "Unknown Athlete"

	return "%s %s" % [athlete.first_name, athlete.last_name]

func _record_ball_touch(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, target_team: TeamData) -> void:
	ctx.touch_count += 1
	# M12 change 1: whoever played the ball was at it when they did. Their plan for the
	# window that led here ends at the contact, so the next window starts from it. Not a
	# blocker: their hands reach from where they jumped, and one who missed wasn't at the ball.
	# Not a landing either: that is the ball reaching the floor, and its actor is only the
	# last to send it (R2b.1: the spiker was drawn wherever the ball came down).
	var actor_contact: Dictionary = {}
	if outcome.actor != null and phase != "block" and phase != "landing" \
			and str(outcome.metadata.get("result", "")) != AttemptResults.DIG_NOT_REACHED:
		var contact: Vector3 = _vector3_from_metadata(outcome.metadata.get("flight_origin", {}), ctx.ball_position)
		if PlayerMovementPlannerScript.place_at_contact(ctx, outcome.actor, contact):
			actor_contact = {"athlete": MatchStatsRecorder.athlete_key(outcome.actor),
				"position": {"x": contact.x, "y": 0.0, "z": contact.z}}
	var flight: Dictionary = {}
	if not outcome.metadata.has("projected_velocity"):
		flight = _planned_ball_flight(ctx, outcome, phase, source_team, target_team)
	ctx.ball_time += _ball_flight_time(ctx, outcome, flight)
	var snapshot := _build_ball_snapshot(ctx, outcome, phase, source_team, flight)
	ctx.ball_position = snapshot["position"]
	ctx.ball_velocity = snapshot["velocity"]
	ctx.ball_topspin = snapshot["topspin"]
	PlayerMovementPlannerScript.advance_phase(ctx, phase, source_team, target_team, outcome, ctx.ball_time)
	outcome.metadata["ball_snapshot"] = _serialise_ball_snapshot(snapshot)
	ctx.event_log.add_ball_touch(outcome.metadata["ball_snapshot"])
	if not record_detail:
		# Background match (P2): only the timing the stats and the timeline read.
		ctx.event_log.add_context_snapshot({"phase": phase, "timestamp": ctx.ball_time})
		return
	# Built once and shared: nothing changes a snapshot after it is recorded (P2).
	var phase_context: Dictionary = _build_phase_context_snapshot(ctx, phase, outcome, source_team, target_team)
	if not actor_contact.is_empty():
		phase_context["actor_contact"] = actor_contact
	if ctx.touch_count == 1:
		# M12: where everyone stood at the first contact (the serve), for the replay. Later
		# touches take theirs from the snapshot before, built at the end of that flight.
		phase_context["contact_teams"] = _contact_teams(ctx, phase, outcome, source_team, target_team)
	ctx.phase_context = phase_context
	ctx.phase_context_history.append(phase_context)
	ctx.event_log.add_context_snapshot(phase_context)

	_emit_step(ctx,
		"[Rally %d] BALL %s | pos=%s vel=%s topspin=%.3f"
		% [
			ctx.rally_number,
			phase.to_upper(),
			str(snapshot["position"]),
			str(snapshot["velocity"]),
			snapshot["topspin"]
		]
	)

func _ball_flight_time(_ctx: RallyState, outcome: AttemptOutcome, flight: Dictionary) -> float:
	if outcome.metadata.has("projected_flight_time"):
		return maxf(float(outcome.metadata.get("projected_flight_time", 0.0)), 0.0)
	return float(flight.get("travel_time", 0.0))

func _build_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData, flight: Dictionary) -> Dictionary:
	if outcome.metadata.has("projected_velocity"):
		return _projected_ball_snapshot(ctx, outcome, phase, source_team)

	var origin: Vector3 = flight["origin"]
	var target: Vector3 = flight["target"]
	var travel_time: float = maxf(float(flight["travel_time"]), 0.01)
	# Straight-line velocity plus the lift needed to cancel gravity over the flight.
	var velocity: Vector3 = (target - origin) / travel_time
	velocity.y += 0.5 * GRAVITY * travel_time

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"team_name": source_team.team_name if source_team != null else "",
		"position": target,
		"velocity": velocity,
		"topspin": 1.0,
		"result": str(outcome.metadata.get("result", ""))
	}

func _projected_ball_snapshot(ctx: RallyState, outcome: AttemptOutcome, phase: String, source_team: TeamData) -> Dictionary:
	var position: Vector3 = ctx.ball_position
	var velocity: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_velocity", {}), Vector3.ZERO)
	var target_position: Vector3 = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), position)
	# The replay's "topspin" is the flight's gravity scale (legacy's name for it).
	var topspin: float = float(outcome.metadata.get("gravity_scale", 1.0))

	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"team_name": source_team.team_name if source_team != null else "",
		"position": target_position,
		"velocity": velocity,
		"topspin": topspin,
		"result": str(outcome.metadata.get("result", ""))
	}

func _build_phase_context_snapshot(ctx: RallyState, phase: String, outcome: AttemptOutcome, source_team: TeamData, target_team: TeamData) -> Dictionary:
	var source_match_data: TeamMatchData = _match_data_for_team(ctx, source_team)
	var target_match_data: TeamMatchData = _match_data_for_team(ctx, target_team)
	var source_side: float = ctx.court_side_for(source_team)
	var target_side: float = ctx.court_side_for(target_team)
	var source_context: Dictionary = {}
	var target_context: Dictionary = {}

	if source_match_data != null:
		source_context = source_match_data.build_phase_context(
			phase,
			source_side,
			outcome.actor,
			true,
			ctx.player_tracking_states,
			ctx.ball_time
		)
	if target_match_data != null:
		target_context = target_match_data.build_phase_context(
			phase,
			target_side,
			outcome.actor,
			false,
			ctx.player_tracking_states,
			ctx.ball_time
		)

	var position: Vector3 = ctx.ball_position
	var velocity: Vector3 = ctx.ball_velocity
	var target_position := Vector3.ZERO
	match phase:
		"serve":
			target_position = ctx.serve_target
		"receive", "dig":
			target_position = _vector3_from_metadata(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
		"set":
			target_position = _vector3_from_metadata(outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
		"attack":
			target_position = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	var target_snapshot := {}
	if target_position != Vector3.ZERO:
		target_snapshot = {"x": target_position.x, "y": target_position.y, "z": target_position.z}
	return {
		"touch_index": ctx.touch_count,
		"phase": phase,
		"actor_name": _athlete_name(outcome.actor),
		"timestamp": ctx.ball_time,
		"ball_state": {
			"position": {"x": position.x, "y": position.y, "z": position.z},
			"velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z},
			"topspin": ctx.ball_topspin
		},
		"target_position": target_snapshot,
		"teams": [source_context, target_context]
	}

## Each team's players as they stood at the rally's start (M12), from the tracking states
## the planner set up before anyone moved.
func _contact_teams(ctx: RallyState, phase: String, outcome: AttemptOutcome, source_team: TeamData, target_team: TeamData) -> Array:
	var teams: Array = []
	for pair in [[source_team, true], [target_team, false]]:
		var match_data: TeamMatchData = _match_data_for_team(ctx, pair[0])
		teams.append({} if match_data == null else match_data.build_phase_context(phase, ctx.court_side_for(pair[0]),
			outcome.actor, pair[1], ctx.initial_player_tracking_states, 0.0))
	return teams

## Where a touch without its own projected trajectory (a missed dig, a touch-rule fault)
## leaves the ball. Like the projected touches, the snapshot's position is where the ball
## is going.
func _planned_ball_flight(ctx: RallyState, _outcome: AttemptOutcome, phase: String, _source_team: TeamData, _target_team: TeamData) -> Dictionary:
	var travel_time: float = float(PLANNED_FLIGHT_TIMES.get(phase, 0.0))
	match phase:
		"dig":
			# A dig that never reached the ball: the ball stays where it was; its landing
			# is recorded next.
			return {"origin": ctx.ball_position, "target": ctx.ball_position, "travel_time": 0.0}
	return {"origin": ctx.ball_position, "target": ctx.ball_position, "travel_time": travel_time}

## Where the server hits the ball: behind the end line for a standing serve, just inside
## it for a jump serve (taken off behind the line), at a height from the athlete.
func _serve_contact_point(ctx: RallyState, server: AthleteData, serving_team: TeamData, serving_side: float) -> Vector3:
	var height: float = ServeAttempt.contact_height_for(server, ctx.serve_type)
	var depth: float = CourtGeometry.HALF_LENGTH + 0.9
	var lateral: float = 0.0
	var match_data: TeamMatchData = _match_data_for_team(ctx, serving_team)
	if match_data != null and server != null:
		var stand: Vector3 = CourtGeometry.to_team_relative(
			match_data.get_phase_position_for_player(server, "serve", serving_side, server, true),
			serving_side
		)
		depth = maxf(stand.x, CourtGeometry.HALF_LENGTH)
		lateral = stand.z
	if ctx.serve_type == "jump":
		depth = CourtGeometry.HALF_LENGTH - 0.6
	return CourtGeometry.to_world(Vector3(depth, height, lateral), serving_side)

func _match_data_for_team(ctx: RallyState, team: TeamData) -> TeamMatchData:
	if team == ctx.team_without_ball:
		return ctx.team_without_ball_match_data
	if team == ctx.team_with_ball:
		return ctx.team_with_ball_match_data
	if team == ctx.serving_team:
		return ctx.serving_team_match_data
	if team == ctx.receiving_team:
		return ctx.receiving_team_match_data
	return null

func _assess_set_phase(ctx: RallyState, provided_setter: AthleteData = null) -> void:
	if ctx == null or ctx.team_with_ball == null or ctx.team_with_ball_match_data == null:
		return

	var setter: AthleteData = provided_setter
	if setter == null:
		setter = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	if setter == null:
		return

	var side_with_ball := ctx.court_side_for(ctx.team_with_ball)
	var set_origin := ctx.last_pass_target
	if set_origin == Vector3.ZERO:
		set_origin = Vector3(side_with_ball * 1.0, max(float(setter.jump_set_height), 2.4), 0.0)

	ctx.set_options = SetPlayAnalysisScript.evaluate_attacking_options(
		set_origin,
		side_with_ball,
		ctx.team_with_ball_match_data,
		setter,
		ctx.strategy_for(ctx.team_with_ball)
	)
	ctx.set_options = _refine_set_options_for_pass(ctx.set_options)
	ctx.set_options = _hitters_in_time(ctx, ctx.set_options)
	var blocking_side: float = ctx.court_side_for(ctx.team_without_ball)
	var blocking_strategy: TeamStrategy = ctx.strategy_for(ctx.team_without_ball)
	ctx.defensive_positioning_plan = SetPlayAnalysisScript.build_defensive_positioning_plan(
		blocking_side,
		ctx.team_without_ball_match_data,
		blocking_strategy,
		ctx.set_options
	)
	# M3b: the setter reads each option against the block it would meet; the blockers read
	# the threats and move to them.
	var lane_blockers: Dictionary = ThreatModel.blockers_by_lane(ctx.defensive_positioning_plan)
	ctx.set_options = ThreatModel.setter_view(ctx.set_options, setter, ctx.last_toucher, lane_blockers, rng)
	ctx.set_options = SetPlayAnalysisScript.weigh_attacking_options(ctx.set_options, ctx.strategy_for(ctx.team_with_ball))
	ctx.chosen_set_option = SetPlayAnalysisScript.pick_weighted_option(ctx.set_options, rng)
	ctx.chosen_set_option = _decide_set_option(ctx, setter)
	if not ctx.defensive_positioning_plan.is_empty() and not ctx.set_options.is_empty():
		var option_threats: Array[float] = ThreatModel.threats(
			ctx.set_options, lane_blockers, _blocking_read(ctx.defensive_positioning_plan),
			ctx.team_with_ball_match_data.set_lane_history, rng)
		ThreatModel.apply_to_plan(ctx.defensive_positioning_plan, ctx.set_options, option_threats,
			blocking_strategy.block_commit_tendency if blocking_strategy != null else 1.0, blocking_side)
	ctx.chosen_blocker = SetPlayAnalysisScript.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	ctx.chosen_blocker = _decide_blocker(ctx)

	if record_detail or echo_to_console:
		_emit_step(ctx, _set_assessment_summary(ctx))

## How well the blocking team reads the setter: its blockers' mean game_read.
func _blocking_read(plan: Dictionary) -> float:
	var total: float = 0.0
	var count: int = 0
	for blocker_plan in plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete != null:
			total += float(athlete.game_read)
			count += 1
	return total / float(count) if count > 0 else 0.5

func _set_assessment_summary(ctx: RallyState) -> String:
	if ctx.chosen_set_option.is_empty():
		return "[Rally %d] SET READ | no viable set options found after pass trajectory assessment" % ctx.rally_number

	return "[Rally %d] SET READ | > %s selected (difficulty=%.2f, time=%.2fs, lane=%s)" % [
		ctx.rally_number,
		str(ctx.chosen_set_option.get("attacker_name", "")),
		float(ctx.chosen_set_option.get("set_difficulty", 0.0)),
		float(ctx.chosen_set_option.get("set_time", 0.0)),
		str(ctx.chosen_set_option.get("attack_lane", ""))
	]

func _reset_sideout_assessment(ctx: RallyState) -> void:
	ctx.last_pass_target = Vector3.ZERO
	ctx.set_options.clear()
	ctx.chosen_set_option = {}
	ctx.defensive_positioning_plan = {}
	ctx.chosen_blocker = null
	ctx.available_blockers.clear()
	ctx.available_blocker_plans.clear()

## Decision 40 (a, b): who plays the second ball. The setter takes it if they can get there
## with no more of a lunge than the manager's `setter_chase`; otherwise the fallback chain
## in the manager's order (the libero, the nearest player who can set it on their feet,
## anyone who can play it), and whoever plays it from the end of a long lunge plays it over
## as a free ball. Reach is judged from where each player stood when the pass was played,
## over its flight (MovementModel). With nobody in reach, the nearest player dives for it
## and plays it over.
func _choose_second_ball(ctx: RallyState, first_contact: AthleteData) -> Dictionary:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	if match_data == null or strategy == null:
		return {}
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin: Vector3 = ctx.last_pass_target
	var time: float = ctx.time_to_set_contact
	var lunge_of := func(athlete: AthleteData) -> float:
		var key: String = "%s::%s" % [match_data.team.team_name, match_data.player_key_for_athlete(athlete)]
		var position: Vector3 = ctx.player_tracking_states[key]["position"] if ctx.player_tracking_states.has(key) \
			else match_data.get_phase_position_for_player(athlete, "receive", side)
		var distance := Vector2(position.x - origin.x, position.z - origin.z).length()
		var on_feet: float = MovementModel.distance_in(athlete, time - MovementModel.reaction_time(athlete))
		return (distance - on_feet) / MovementModel.LUNGE_REACH
	var setter: AthleteData = strategy.choose_setter(match_data, rng, first_contact)
	if setter != null and setter != first_contact:
		var lunge: float = lunge_of.call(setter)
		if lunge <= strategy.setter_chase:
			return {"player": setter, "lunge": clampf(lunge, 0.0, 1.0), "free_ball": false}
	var others: Array = []
	for athlete in match_data.court_players:
		if athlete != null and athlete != first_contact and athlete != setter:
			others.append([athlete, float(lunge_of.call(athlete))])
	others.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	for step in strategy.setter_fallback:
		for pair in others:
			var athlete: AthleteData = pair[0]
			var lunge: float = pair[1]
			var fits: bool
			match step:
				"libero":
					fits = match_data.is_libero(athlete) and lunge < 1.0
				"standing_setter":
					fits = not match_data.is_libero(athlete) and lunge <= 0.0
				_:
					fits = lunge < 1.0
			if fits:
				return {"player": athlete, "lunge": clampf(lunge, 0.0, 1.0), "free_ball": lunge > FREE_BALL_LUNGE}
	if others.is_empty():
		return {}
	return {"player": others[0][0], "lunge": 1.0, "free_ball": true}

## A second ball nobody can set (decision 40(b)): played high and soft into the middle of
## the other court, which plays it as a free ball.
## `from` is where it is played (default: where the pass went); `rescue` marks a free ball
## off a set the hitter couldn't reach ("free_ball", decision 40(e)), or one played out of
## the net or back through the external space ("out_of_net", "external_space", M6b).
func _play_free_ball(ctx: RallyState, player: AthleteData, from: Vector3 = Vector3.ZERO, rescue: String = "") -> RallyState:
	_log_phase(ctx, "set", "Free ball over.", ctx.team_with_ball, player)
	if _touch_fault(ctx, player, "set"):
		return ctx
	var origin: Vector3 = from if from != Vector3.ZERO else (ctx.last_pass_target if ctx.last_pass_target != Vector3.ZERO else ctx.ball_position)
	var target: Vector3 = CourtGeometry.to_world(Vector3(FREE_BALL_DEPTH, 0.0, 0.0), ctx.court_side_for(ctx.team_without_ball))
	var over := Vector3(0.0, ctx.rules.net_height + FREE_BALL_CLEARANCE, lerpf(origin.z, target.z, 0.5))
	var velocity: Vector3 = BallFlight.velocity_through(origin, over, target, 1.0)
	var flight: Dictionary = BallFlight.judge(origin, velocity, 1.0, ctx.rules.net_height, AttackAttempt.DIG_CONTACT_HEIGHT)
	var outcome := AttemptOutcome.new()
	outcome.actor = player
	outcome.success = true
	outcome.terminal = false
	outcome.metadata["action"] = "set"
	outcome.metadata["result"] = AttemptResults.SET_FREE_BALL_OVER
	outcome.metadata["technique"] = "forearm"
	outcome.metadata["gravity_scale"] = 1.0
	outcome.metadata["projected_topspin"] = 1.0
	outcome.metadata["projected_velocity"] = _serialise_vector3(velocity)
	outcome.metadata["projected_target_position"] = _serialise_vector3(flight["end"])
	outcome.metadata["projected_flight_time"] = float(flight["end_time"])
	if rescue == "free_ball":
		outcome.metadata["bad_set_rescue"] = rescue
	elif rescue != "":
		# M6b: "out_of_net" or "external_space".
		outcome.metadata[rescue] = true
	ctx.event_log.add(outcome)
	ctx.second_ball = {}
	# It counts towards the rally's safety cap like an attack, so free balls back and forth
	# can't go on for ever.
	ctx.attack_count += 1
	_record_ball_touch(ctx, outcome, "set", ctx.team_with_ball, ctx.team_without_ball)
	_log_action(ctx, "FREE BALL", outcome, ctx.team_with_ball)
	ctx.incoming_flight = _flight_from_record(origin, outcome, ctx.team_with_ball)
	_send_over_as_free_ball(ctx)
	return ctx

## Decision 40(e): a hitter more than this late for the best point of a bad set can't make
## it up in the air (a jump drifts about half a metre), so someone else plays it.
const BAD_SET_LATE_TOLERANCE: float = 0.5
## Reaction and a small hop before a down ball or a free ball off a bad set.
const RESCUE_REACTION: float = 0.3
const RESCUE_HOP: float = 0.15
## A down ball is hit standing or with a small jump: no higher than the jump-set reach, and
## at least this far above the tape to be hit over.
const DOWN_BALL_CLEARANCE: float = 0.1
## How much of a player's spike a down ball off a bad set keeps.
const DOWN_BALL_SKILL: float = 0.7
## Lowest point anyone plays a bad set over from.
const RESCUE_FLOOR: float = 0.4

## Whether the last set came out so badly that the planned hitter can't get to it.
func _hitter_misses_set(ctx: RallyState) -> bool:
	if ctx.event_log.events.is_empty() or bool(ctx.chosen_set_option.get("dump", false)):
		return false
	var set_outcome: AttemptOutcome = ctx.event_log.events.back()
	if str(set_outcome.metadata.get("action", "")) != "set" or str(set_outcome.metadata.get("set_quality", "")) != "imperfect":
		return false
	var adjustment := str(set_outcome.metadata.get("contact_adjustment", ""))
	return adjustment == "scramble" or (adjustment == "adjusted" and float(set_outcome.metadata.get("hitter_late_by", 0.0)) > BAD_SET_LATE_TOLERANCE)

## Decision 40(e): the planned hitter can't reach the bad set. Another hitter who can get to
## it in time attacks it; else whoever can get to it highest enough rolls or pushes it over
## (a down ball); else whoever can reach it plays a free ball over; else the nearest player
## does, at full stretch.
func _rescue_bad_set(ctx: RallyState, planned: AthleteData) -> RallyState:
	var set_outcome: AttemptOutcome = ctx.event_log.events.back()
	var flight := _set_flight(set_outcome)
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var players: Array[AthleteData] = []
	for athlete in match_data.court_players:
		if athlete != null and athlete != ctx.last_toucher:
			players.append(athlete)
	# Another hitter.
	var best: Dictionary = {}
	for athlete in players:
		if athlete == planned or match_data.is_libero(athlete):
			continue
		var back_row := not CourtCoordinateSystem.is_front_court(athlete.rotation_position)
		var contact: Dictionary = SetAttempt.choose_contact(flight["origin"], flight["velocity"], athlete, side, back_row, _tracked_position(ctx, athlete))
		if str(contact["adjustment"]) != "adjusted" or float(contact.get("late_by", 0.0)) > BAD_SET_LATE_TOLERANCE:
			continue
		if best.is_empty() or float(contact["late_by"]) < float(best["contact"]["late_by"]):
			best = {"athlete": athlete, "contact": contact, "back_row": back_row}
	if not best.is_empty():
		var contact: Dictionary = best["contact"]
		_move_set_end(ctx, set_outcome, flight, contact["position"])
		ctx.chosen_set_option["attacker"] = best["athlete"]
		ctx.chosen_set_option["attacker_name"] = _athlete_name(best["athlete"])
		ctx.chosen_set_option["contact_position"] = contact["position"]
		ctx.chosen_set_option["horizontal_share"] = float(contact["share"])
		ctx.chosen_set_option["court_bucket"] = "back" if bool(best["back_row"]) else "front"
		ctx.chosen_set_option["bad_set_rescue"] = "other_hitter"
		_log_phase(ctx, "attack", "Another hitter takes the bad set.", ctx.team_with_ball, best["athlete"])
		return _play_attack(ctx, best["athlete"])
	# A down ball: rolled or pushed over from as high as they can get to it.
	var down: Dictionary = {}
	for athlete in players:
		if match_data.is_libero(athlete):
			continue
		var back_row := not CourtCoordinateSystem.is_front_court(athlete.rotation_position)
		var point: Dictionary = _rescue_point(ctx, flight, athlete, side, ctx.rules.net_height + DOWN_BALL_CLEARANCE,
			maxf(float(athlete.jump_set_height), ctx.rules.net_height + DOWN_BALL_CLEARANCE), CourtGeometry.ATTACK_LINE if back_row else 0.0, true)
		if not point.is_empty() and (down.is_empty() or float(point["position"].y) > float(down["point"]["position"].y)):
			down = {"athlete": athlete, "point": point}
	if not down.is_empty():
		var position: Vector3 = down["point"]["position"]
		_move_set_end(ctx, set_outcome, flight, position)
		ctx.chosen_set_option["attacker"] = down["athlete"]
		ctx.chosen_set_option["attacker_name"] = _athlete_name(down["athlete"])
		ctx.chosen_set_option["contact_position"] = position
		ctx.chosen_set_option["horizontal_share"] = 0.0
		ctx.chosen_set_option["bad_set_rescue"] = "down_ball"
		_log_phase(ctx, "attack", "Down ball off a bad set.", ctx.team_with_ball, down["athlete"])
		return _play_attack(ctx, down["athlete"], AttackAttempt.TYPE_CONTROLLED, DOWN_BALL_SKILL * float(down["athlete"].spike))
	# A free ball: whoever gets to it, at any playable height; the nearest at full stretch.
	var free: Dictionary = {}
	for athlete in players:
		var point: Dictionary = _rescue_point(ctx, flight, athlete, side, RESCUE_FLOOR, maxf(float(athlete.standing_set_height), 2.0), 0.0, true)
		if not point.is_empty() and (free.is_empty() or float(point["position"].y) > float(free["point"]["position"].y)):
			free = {"athlete": athlete, "point": point}
	if free.is_empty():
		for athlete in players:
			var point: Dictionary = _rescue_point(ctx, flight, athlete, side, RESCUE_FLOOR, 2.5, 0.0, false)
			if not point.is_empty() and (free.is_empty() or float(point["gap"]) < float(free["point"]["gap"])):
				free = {"athlete": athlete, "point": point}
	if free.is_empty():
		return _play_attack(ctx, planned)
	var from: Vector3 = free["point"]["position"]
	_move_set_end(ctx, set_outcome, flight, from)
	ctx.chosen_set_option = {}
	return _play_free_ball(ctx, free["athlete"], from, "free_ball")

## The best point on the set's path (on our side, `min_depth` or more off the net, between
## `low` and `high`) that `athlete` gets to from where they are: the highest one in time, or
## with `in_time` false the one they are nearest to. {} if there is none.
## Returns {"position", "gap"} (gap: metres short of getting there, 0 when in time).
func _rescue_point(ctx: RallyState, flight: Dictionary, athlete: AthleteData, side: float, low: float, high: float,
		min_depth: float, in_time: bool) -> Dictionary:
	var origin: Vector3 = flight["origin"]
	var velocity: Vector3 = flight["velocity"]
	var from: Vector3 = _tracked_position(ctx, athlete)
	var end_time: float = BallFlight.time_to_descend_to(origin, velocity, low, 1.0)
	var best: Dictionary = {}
	var t: float = 0.1
	while t <= end_time:
		var point: Vector3 = BallFlight.position_at(origin, velocity, t, 1.0)
		var local: Vector3 = CourtGeometry.to_team_relative(point, side)
		if point.y <= high and point.y >= low and local.x >= min_depth and absf(local.z) <= CourtGeometry.HALF_WIDTH + 1.0:
			var distance := Vector2(point.x - from.x, point.z - from.z).length()
			var gap: float = maxf(distance - MovementModel.distance_in(athlete, t - RESCUE_REACTION - RESCUE_HOP) - MovementModel.LUNGE_REACH, 0.0)
			if in_time and gap <= 0.0 and (best.is_empty() or point.y > float(best["position"].y)):
				best = {"position": point, "gap": 0.0}
			elif not in_time and (best.is_empty() or gap < float(best["gap"])):
				best = {"position": point, "gap": gap}
		t += SetAttempt.CONTACT_SAMPLE_STEP
	return best

## The set's flight from its record: where it left the setter and its velocity.
func _set_flight(set_outcome: AttemptOutcome) -> Dictionary:
	var velocity: Vector3 = _vector3_from_metadata(set_outcome.metadata.get("projected_velocity", {}), Vector3.ZERO)
	var duration: float = float(set_outcome.metadata.get("projected_flight_time", 0.0))
	var arrival: Vector3 = _vector3_from_metadata(set_outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
	var origin: Vector3 = arrival - velocity * duration - Vector3(0.0, -0.5 * BallFlight.GRAVITY * duration * duration, 0.0)
	return {"origin": origin, "velocity": velocity, "duration": duration}

## Ends the set's record where the ball is now played, and moves the rally clock with it.
func _move_set_end(ctx: RallyState, set_outcome: AttemptOutcome, flight: Dictionary, point: Vector3) -> void:
	var velocity: Vector3 = flight["velocity"]
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var travelled := Vector2(point.x - flight["origin"].x, point.z - flight["origin"].z).length()
	var time: float = travelled / horizontal if horizontal > 0.01 else float(flight["duration"])
	set_outcome.metadata["projected_target_position"] = _serialise_vector3(point)
	set_outcome.metadata["projected_flight_time"] = time
	var snapshot: Dictionary = set_outcome.metadata.get("ball_snapshot", {})
	if not snapshot.is_empty():
		snapshot["position"] = _serialise_vector3(point)
	ctx.ball_time += time - float(flight["duration"])
	ctx.ball_position = point

## Where a player of the team with the ball is now (tracked), else their receive spot.
func _tracked_position(ctx: RallyState, athlete: AthleteData) -> Vector3:
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var key: String = "%s::%s" % [match_data.team.team_name, match_data.player_key_for_athlete(athlete)]
	if ctx.player_tracking_states.has(key):
		return ctx.player_tracking_states[key]["position"]
	return match_data.get_phase_position_for_player(athlete, "receive", ctx.court_side_for(ctx.team_with_ball))

## M12 change 2: only hitters who can get to their approach in time are set. From where
## they stand now, a hitter needs to get to the run-up start and run up in one move, then
## rise to the contact (MovementModel), before the pass and the set have flown. Their move
## is planned (their job in transition), so there is no ball to react to. A late option is
## dropped; if every option is late, the least late stays (the hitter scrambles, and
## adjusts to the set as best they can).
func _hitters_in_time(ctx: RallyState, options: Array[Dictionary]) -> Array[Dictionary]:
	if options.is_empty() or ctx.team_with_ball_match_data == null:
		return options
	var match_data: TeamMatchData = ctx.team_with_ball_match_data
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	var in_time: Array[Dictionary] = []
	var least_late: Dictionary = {}
	var least_lateness: float = INF
	for option in options:
		var attacker: AthleteData = option.get("attacker", null)
		var contact: Vector3 = option.get("contact_position", Vector3.ZERO)
		if attacker == null or contact == Vector3.ZERO or strategy == null:
			in_time.append(option)
			continue
		var key: String = "%s::%s" % [match_data.team.team_name, match_data.player_key_for_athlete(attacker)]
		var position: Vector3 = ctx.player_tracking_states[key]["position"] if ctx.player_tracking_states.has(key) \
			else match_data.get_phase_position_for_player(attacker, "receive", side)
		var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, side)
		var runup_start: Vector3 = strategy.attack_strategy.attack_runup_start_local(contact_local, attacker, match_data)
		var from_local: Vector3 = CourtGeometry.to_team_relative(position, side)
		var to_runup: float = Vector2(from_local.x, from_local.z).distance_to(Vector2(runup_start.x, runup_start.z))
		var runup: float = Vector2(runup_start.x, runup_start.z).distance_to(Vector2(contact_local.x, contact_local.z))
		var needed: float = MovementModel.cover_time(attacker, to_runup + runup) + SpikeJump.time_to_apex(float(attacker.vertical_jump))
		var available: float = ctx.time_to_set_contact + float(option.get("set_time", 0.0))
		var lateness: float = needed - available
		if lateness <= 0.0:
			in_time.append(option)
		elif lateness < least_lateness:
			least_lateness = lateness
			least_late = option
	if in_time.is_empty() and not least_late.is_empty():
		in_time.append(least_late)
	return in_time

func _refine_set_options_for_pass(options: Array[Dictionary]) -> Array[Dictionary]:
	if options.is_empty():
		return options

	var difficulty_limit: float = 1.0
	var back_row_penalty: float = 1.0


	var refined: Array[Dictionary] = []
	for option_variant in options:
		var option: Dictionary = option_variant.duplicate(true)
		var difficulty: float = float(option.get("set_difficulty", 1.0))
		var is_back_row: bool = str(option.get("court_bucket", "")) == "back"
		if difficulty > difficulty_limit and refined.size() >= 2:
			continue
		var availability: float = clamp(1.1 - difficulty, 0.12, 1.35)
		if is_back_row:
			availability *= back_row_penalty
		option["availability_weight"] = availability
		option["tendency_weight"] = max(float(option.get("tendency_weight", 1.0)) * availability, 0.01)
		refined.append(option)

	if refined.is_empty():
		var fallback: Array[Dictionary] = options.duplicate(true)
		fallback.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("set_difficulty", 1.0)) < float(b.get("set_difficulty", 1.0))
		)
		return fallback.slice(0, min(2, fallback.size()))

	return refined

func _vector3_from_metadata(serialised: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(serialised) != TYPE_DICTIONARY:
		return fallback
	return Vector3(
		float(serialised.get("x", fallback.x)),
		float(serialised.get("y", fallback.y)),
		float(serialised.get("z", fallback.z))
	)

func _serialise_ball_snapshot(snapshot: Dictionary) -> Dictionary:
	var position: Vector3 = snapshot["position"]
	var velocity: Vector3 = snapshot["velocity"]
	return {
		"touch_index": snapshot["touch_index"],
		"phase": snapshot["phase"],
		"actor_name": snapshot["actor_name"],
		"team_name": snapshot["team_name"],
		"position": {"x": position.x, "y": position.y, "z": position.z},
		"velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z},
		"topspin": snapshot["topspin"],
		#"timestamp": snapshot["timestamp"],
	}


func _choose_receiving_strategy(ctx: RallyState) -> void:
	if ctx.receiving_team == null or ctx.strategy_for(ctx.receiving_team) == null:
		return
	_emit_step(ctx, "To do: have the receiving team decide on a serve reception layout")

func _choose_serving_strategy(ctx: RallyState) -> void:
	if ctx.serving_team == null or ctx.strategy_for(ctx.serving_team) == null:
		return


	if ctx.server == null and ctx.serving_team_match_data != null:
		ctx.server = ctx.serving_team_match_data.get_server()
	if ctx.server == null:
		ctx.server = ctx.serving_team.get_server()
	if ctx.server == null:
		return

	var plan: Dictionary = ctx.strategy_for(ctx.serving_team).choose_serve_plan(
		ctx.server,
		ctx.serving_team_match_data,
		ctx.receiving_team_match_data,
		rng
	)
	# The serve plan's target is relative to the receiving team's half.
	plan = _decide_serve_plan(ctx, plan)
	var planned_target: Vector3 = plan.get("target", Vector3.ZERO)
	ctx.serve_target = CourtGeometry.to_world(planned_target, ctx.court_side_for(ctx.receiving_team)) if planned_target != Vector3.ZERO else Vector3.ZERO
	ctx.serve_type = str(plan.get("serve_type", "float"))
	ctx.serve_aggression = str(plan.get("aggression", "moderate"))
	ctx.serve_target_strategy = str(plan.get("strategy", ""))
	ctx.serve_target_receiver_name = str(plan.get("target_player_name", ""))
	ctx.serve_target_reception = float(plan.get("target_player_reception", 0.0))

	var target_summary := "target=%s type=%s aggression=%s strategy=%s" % [
		str(ctx.serve_target),
		ctx.serve_type,
		ctx.serve_aggression,
		ctx.serve_target_strategy
	]
	if ctx.serve_target_receiver_name != "":
		target_summary += " receiver=%s" % ctx.serve_target_receiver_name
	_emit_step(ctx, "[Sim][serve] Serve plan locked in | %s" % target_summary)

func _log_phase(ctx: RallyState, phase: String, message: String, team: TeamData = null, athlete: AthleteData = null) -> void:
	if ctx != null and workflow_log != null and workflow_log.verbosity >= SimulationEventLog.Verbosity.BASIC:
		var team_name := "N/A"
		var athlete_name := "N/A"
		if team != null:
			team_name = team.team_name
		if athlete != null:
			athlete_name = "%s %s" % [athlete.first_name, athlete.last_name]
		_emit_step(ctx, "[Sim][%s] %s | Team=%s | Player=%s" % [phase, message, team_name, athlete_name])

	if workflow_log == null:
		return
	workflow_log.log(phase, message, team, athlete)

func _emit_step(ctx: RallyState, message: String) -> void:
	if ctx != null:
		ctx.step_messages.append(message)
	if echo_to_console:
		print(message)
