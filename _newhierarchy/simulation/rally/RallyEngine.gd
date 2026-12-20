class_name RallyEngine
extends RefCounted

## Plays one rally on a RallyState: `resolve()` goes phase by phase from the serve until
## someone wins the point. The parts it calls on are static functions that take the engine (for
## its rng and settings) and the RallyState: RallyFaults (rule faults), RallySetPlanner (the
## second ball and the dump), RallyRescues (balls that went wrong) and RallyRecorder (what is
## written down). Rolls come from the one `rng`, so moving a roll changes every seeded match:
## check a refactor with tests/framework/fingerprint_probe.gd.

var rng:RandomNumberGenerator
var workflow_log: SimulationEventLog
## When true, rally step messages are also printed to stdout (debug scenes).
var echo_to_console: bool = false

const CONTACT_HEIGHT_MARGIN: float = 0.35
const RECEIVE_CONTACT_HEIGHT: float = 0.9
const DIG_CONTACT_HEIGHT: float = 0.8
## Contacts a team may make before the ball must cross the net.
const MAX_TEAM_TOUCHES: int = 3
## The serve clock (rule 12.4.4): seconds the server has to serve after the whistle.
const SERVE_CLOCK_SECONDS: float = 8.0

## False for background matches (P2): the rally plays exactly the same, but the per-touch
## player snapshots and step messages that only replays and debug views read are not built.
var record_detail: bool = true

## Scales the chance of net faults (M6b); tests force them with a large value.
var net_fault_scale: float = 1.0
## Attacking an overpass (M3): the contact is this far into the attackers' own side, at
## least this far over the tape, by a hitter who can get up for it in time. The chance of taking it rises from the base with game_read.
const OVERPASS_CONTACT_DEPTH: float = 0.5
const OVERPASS_MIN_OVER_TAPE: float = 0.2
const OVERPASS_ATTACK_BASE: float = 0.5
const OVERPASS_DIFFICULTY: float = 0.5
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
			match_data.refresh_resolved_behaviours()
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
	ctx.tracing = record_detail
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	RallyRecorder.log_phase(self, ctx, "pre serve", "Choosing serving strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_serving_strategy(ctx)
	if not ctx.awaiting_decision.is_empty():
		return ctx
	RallyRecorder.log_phase(self, ctx, "pre serve - receiving team", "Choosing serve-receive strategy for this rally.", ctx.serving_team, ctx.server)
	_choose_receiving_strategy(ctx)

	var current_result: RallyState = ctx
	if ctx.serve_clock_expired:
		RallyRecorder.record_rule_fault(self, ctx, ctx.server, AttemptResults.FAULT_SERVE_DELAY, "12.4.4",
			ctx.serving_team, ctx.receiving_team, "serve", {"serve_clock": SERVE_CLOCK_SECONDS})
	elif not RallyFaults.positional_fault(self, ctx):
		current_result = _resolve_serve(ctx)

	while not current_result.is_terminal and current_result.awaiting_decision.is_empty():
		match current_result.next_phase:
			SimEnums.Phase.Receive:

				RallyRecorder.log_phase(self, ctx, "receive", "Executing receive. Choosing serve receiver/resolving outcome", current_result.team_with_ball)
				current_result = _resolve_pass(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Set:
				if current_result.chosen_set_option.is_empty():
					RallySetPlanner.assess_set_phase(self, current_result)
				RallyRecorder.log_phase(self, ctx, "pass", "Defending team assessing likely set threats.", current_result.team_without_ball)
				RallyRecorder.log_phase(self, ctx, "set", "Choosing set option.", current_result.team_with_ball)
				current_result = _resolve_set(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Attack:
				RallyRecorder.log_phase(self, ctx, "attack", "Attackers reacting to the actual set trajectory.", current_result.team_with_ball)
				RallyRecorder.log_phase(self, ctx, "defence", "Defending team reacting to set.", current_result.team_without_ball)
				RallyRecorder.log_phase(self, ctx, "attack", "Attacker assessing defence and attack type.", current_result.team_with_ball)
				current_result = _resolve_attack(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Block:
				current_result = _resolve_block(current_result)
				if current_result.is_terminal: break

				RallyRecorder.log_phase(self, ctx, "rally", "Resolving continuation after block phase.")
				current_result = _resolve_defence_phase(current_result)
				if current_result.is_terminal: break

			SimEnums.Phase.Dig:
				RallyRecorder.log_phase(self, ctx, "dig", "Executing dig or block cover.", current_result.team_with_ball)
				current_result = _resolve_dig(current_result)
				if current_result.is_terminal: break

			_:
				push_error("RallyEngine: no handler for phase %d" % current_result.next_phase)
				break

	if current_result.awaiting_decision.is_empty():
		RallyRecorder.log_rally_end(self, current_result)
	return current_result

func _resolve_serve(ctx: RallyState) -> RallyState:
	RallyRecorder.log_phase(self, ctx, "serve", "Executing serve.", ctx.serving_team, ctx.server)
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
	RallyFaults.check_screening(ctx, outcome)
	_apply_outcome(ctx, outcome)
	ctx.serve_read = _read_serve(ctx, outcome)
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(self, ctx, outcome, "serve", ctx.serving_team, ctx.team_with_ball)
	RallyRecorder.log_action(self, ctx, "SERVE", outcome, ctx.serving_team)
	_ball_crossed_net(ctx)
	if outcome.metadata.has("net_cord"):
		RallyRecorder.record_net_cord(self, ctx, outcome.metadata["net_cord"])

	ctx.next_phase = SimEnums.Phase.Receive
	return ctx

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
	var rows: Variant = ctx.trace_rows()
	if rows != null:
		for candidate in candidates:
			rows.append(RallyTrace.player_row(ctx, ctx.team_with_ball, candidate["athlete"], "%s is %.2f m from it" % [
				RallyTrace.name_of(candidate["athlete"]), float(candidate["distance"])]))
	# Communication and familiarity have no data yet (ReceiverCall): neutral for now.
	var call: Dictionary = ReceiverCall.resolve(candidates, rng, ReceiverCall.NEUTRAL, ReceiverCall.NEUTRAL, rows)
	call = _decide_receiver(ctx, candidates, call)
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "receive", ctx.team_with_ball, call["taker"], "both leave it to the other" if call["taker"] == null \
			else "take the serve (%s)" % RallyTrace.plain(str(call["call"])), rows)
	var call_note := {"receive_call": str(call["call"])}
	if not (call["contested"] as Array).is_empty():
		call_note["contested_by"] = (call["contested"] as Array).map(func(a: AthleteData) -> String: return RallyRecorder.athlete_name(a))
	if call["taker"] == null:
		RallyRecorder.log_phase(self, ctx, "pass", "Both receivers left it.", ctx.team_with_ball)
		_ball_lands(ctx, call_note)
		return ctx
	call["taker"] = _who_can_reach(ctx, call["taker"])
	if _dog_shoots(ctx, call["taker"], float(call["extra_difficulty"])):
		return _play_dog_shot(ctx, call["taker"])
	RallyRecorder.log_phase(self, ctx, "pass", "Executing pass.", ctx.team_with_ball, call["taker"])
	_play_first_contact(ctx, call["taker"], "receive", float(call["extra_difficulty"]), call_note)
	return ctx

## M15: the receiver whose ball it is, or if they can't get to it (a net cord, a short serve),
## the team-mate nearest to it on their feet who can: a front-row player at the net plays a
## ball that drops beside them. With nobody in reach the receiver still goes for it.
func _who_can_reach(ctx: RallyState, taker: AthleteData) -> AthleteData:
	if ctx.movement_time <= 0.0 or not ctx.tracking_by_athlete.has(taker) or _short_of_ball(ctx, taker) <= MovementModel.LUNGE_REACH:
		return taker
	var best: AthleteData = taker
	var least: float = MovementModel.LUNGE_REACH
	for athlete in ctx.team_with_ball_match_data.court_players:
		var short: float = _short_of_ball(ctx, athlete)
		if short < least:
			best = athlete
			least = short
	if ctx.tracing and best != taker:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "receive", ctx.team_with_ball, best, "take the serve %s can't get to" % RallyTrace.name_of(taker))
	return best

## Whether the receiver dog-shots this serve (M3): the team's tactic, an easy enough
## serve and a ball the receiver means to play (not one they'd leave). The receiving
## team's provider may call it either way (decision kind "dog_shot").
func _dog_shoots(ctx: RallyState, receiver: AthleteData, extra_difficulty: float) -> bool:
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	if receiver == null or strategy == null or ctx.incoming_flight.is_empty() or _short_of_ball(ctx, receiver) > MovementModel.LUNGE_REACH:
		return false
	var difficulty: float = PassAttempt.difficulty_for(PassAttempt.describe_incoming(ctx.incoming_flight, ctx.ball_velocity)) + extra_difficulty
	var specialist: bool = is_dog_shot_specialist(receiver)
	var window: float = DOG_SHOT_SPECIALIST_DIFFICULTY if specialist else DOG_SHOT_MAX_DIFFICULTY
	var ai_choice := false
	if strategy.dog_shot_rate > 0.0 and difficulty < window:
		var chance: float = strategy.dog_shot_rate * (1.0 - difficulty / window)
		if specialist:
			chance *= DOG_SHOT_SPECIALIST_RATE
		var dog_roll: float = rng.randf()
		ai_choice = dog_roll < chance
		if ctx.tracing:
			RallyTrace.note(ctx, RallyTrace.INTENTION, "receive", ctx.team_with_ball, receiver, "attack the serve on the first contact (a dog shot)" if ai_choice \
				else "no dog shot: pass it", [RallyTrace.against(dog_roll, chance), "the serve's difficulty is %.2f; under %.2f can be attacked" % [difficulty, window]])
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
	if contact_local.z > RallySetPlanner.DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -RallySetPlanner.DUMP_LANE_EDGE:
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
	ctx.defensive_positioning_plan = SetPlayAnalysis.build_defensive_positioning_plan(
		ctx.court_side_for(ctx.team_without_ball), ctx.team_without_ball_match_data,
		ctx.strategy_for(ctx.team_without_ball), ctx.set_options)
	ctx.chosen_blocker = SetPlayAnalysis.choose_reacting_blocker(ctx.defensive_positioning_plan, option)
	ctx.incoming_flight = {}
	RallyRecorder.log_phase(self, ctx, "attack", "Dog shot off the serve.", ctx.team_with_ball, receiver)
	return _play_attack(ctx, receiver, AttackAttempt.TYPE_CONTROLLED, skill)

## One first contact (M2d), whoever plays it and whatever sent the ball: the player may
## leave a ball the other team sent; otherwise PassAttempt plays it, with its difficulty
## read from the incoming ball.
func _play_first_contact(ctx: RallyState, player: AthleteData, phase: String, extra_difficulty: float = 0.0, note: Dictionary = {}) -> void:
	if _leaves_ball(ctx, player):
		_ball_lands(ctx, note)
		return
	if RallyFaults.touch_fault(self, ctx, player, phase):
		return
	var attempt := PassAttempt.new(player, ctx, rng)
	attempt.reach_distance = _distance_to_ball(ctx, ctx.team_with_ball_match_data, player)
	attempt.forced_miss = ctx.attack_count >= MAX_ATTACKS_PER_RALLY
	attempt.extra_difficulty = extra_difficulty
	var outcome := attempt.resolve()
	# M15: planned to the ball now, before the next plans are made from where they are. One who
	# doesn't reach it is seen trying.
	if player != null and ctx.movement_time > 0.0:
		PlayerMovementPlanner.meet_ball(ctx, player, ctx.ball_position, "pass", float(ctx.incoming_flight.get("readability", 1.0)), _read_already(ctx))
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
		ctx.last_pass_target = VectorData.from_dict(outcome.metadata.get("reception_target", {}), ctx.last_pass_target)
		ctx.time_to_set_contact = float(outcome.metadata.get("projected_flight_time", 0.0))
		var rows: Variant = ctx.trace_rows()
		ctx.second_ball = RallySetPlanner.choose_second_ball(self, ctx, outcome.actor, rows)
		if ctx.tracing:
			RallyTrace.second_ball(ctx, rows)
		RallySetPlanner.assess_set_phase(self, ctx, ctx.second_ball.get("player"))
		ctx.time_to_set_contact = 0.0
	RallyRecorder.record_ball_touch(self, ctx, outcome, phase, ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(self, ctx, label, outcome, ctx.team_with_ball)
	if outcome.terminal:
		return
	if playable:
		ctx.incoming_flight = {}
	elif result in AttemptResults.OVERPASS_IN_PLAY or result == AttemptResults.PASS_OVERPASS_OUT:
		ctx.incoming_flight = _flight_from_record(origin, outcome, ctx.team_with_ball)
		if RallyFaults.crossed_outside_antennae(ctx, ctx.incoming_flight):
			# M6b (8.4.3, 10.1.2): out of the crossing space. A first hit may be chased into
			# the opponents' free zone and played back the same way; otherwise it is out.
			if not RallyRescues.chase_through_external_space(self, ctx, outcome):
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
		"velocity": VectorData.from_dict(outcome.metadata.get("projected_velocity", {}), Vector3.ZERO),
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
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.READ, "receive" if str(flight.get("source", "")) == "serve" else "dig", ctx.team_with_ball, player,
			"judges it in and plays it" if BallFlight.lands_in(perceived, ctx.court()) else "judges it out and leaves it",
			["reads it landing at %s; it is really going to %s, %s" % [RallyTrace.at(perceived), RallyTrace.at(landing["position"]),
				"in" if BallFlight.lands_in(landing["position"], ctx.court()) else "out"],
			"game read %.2f: off by about %.2f m" % [float(player.game_read), misjudgement]])
	return not BallFlight.lands_in(perceived, ctx.court())

## M12 change 6: the receivers move on what they read of a serve in play, not on its true
## flight. The receiver whose zone it looks like reads where it will meet them and where it
## would land, off by an amount that shrinks with game_read (as when leaving a ball), and
## judges it in or out before moving.
func _read_serve(ctx: RallyState, outcome: AttemptOutcome) -> Dictionary:
	if str(outcome.metadata.get("result", "")) != AttemptResults.SERVE_IN_PLAY or ctx.receiving_team_match_data == null:
		return {}
	var side: float = ctx.court_side_for(ctx.receiving_team)
	var meets: Vector3 = VectorData.from_dict(outcome.metadata.get("projected_target_position", {}), Vector3.ZERO)
	var landing: Vector3 = VectorData.from_dict(outcome.metadata.get("landing_position", {}), meets)
	var candidates: Array = ctx.strategy_for(ctx.receiving_team).receive_strategy.receiver_candidates_for_ball(
		ctx.receiving_team_match_data, meets, side)
	if candidates.is_empty():
		return {}
	var reader: AthleteData = candidates[0]["athlete"]
	var read: float = clampf(float(reader.game_read), 0.2, 1.0)
	var misjudgement: float = LEAVE_READ_BEST + LEAVE_READ_SPREAD * (1.0 - read)
	var error: Vector3 = CourtGeometry.direction_to_world(Vector3(rng.randfn(0.0, misjudgement), 0.0, rng.randfn(0.0, misjudgement)), side)
	if ctx.tracing:
		RallyTrace.note_after(ctx, RallyTrace.READ, "receive", ctx.receiving_team, reader, "reads the serve %s" % [
			"in, and moves to it" if BallFlight.lands_in(landing + error, ctx.court()) else "going out, and lets it go"],
			["reads it coming to %s; really %s (landing at %s, %s)" % [RallyTrace.at(meets + error), RallyTrace.at(meets), RallyTrace.at(landing),
				"in" if BallFlight.lands_in(landing, ctx.court()) else "out"],
			"game read %.2f: off by about %.2f m" % [float(reader.game_read), misjudgement]])
	return {"reader": reader, "point": meets + error, "in": BallFlight.lands_in(landing + error, ctx.court())}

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
	var inside: bool = BallFlight.lands_in(landing, ctx.court())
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
	outcome.metadata["flight_origin"] = VectorData.to_dict(origin)
	outcome.metadata["gravity_scale"] = gravity_scale
	outcome.metadata["projected_topspin"] = gravity_scale
	outcome.metadata["projected_velocity"] = VectorData.to_dict(velocity)
	outcome.metadata["projected_target_position"] = VectorData.to_dict(landing)
	outcome.metadata["projected_flight_time"] = time
	outcome.metadata.merge(note, true)
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	var other_team: TeamData = ctx.team_with_ball if sender_team == ctx.team_without_ball else ctx.team_without_ball
	RallyRecorder.record_ball_touch(self, ctx, outcome, "landing", sender_team, other_team)
	RallyRecorder.log_action(self, ctx, "BALL DOWN", outcome, sender_team)
	ctx.incoming_flight = {}

## The ball crossed the net without being attacked (an overpass, or a set over the net):
## the other team plays it as its first contact, or attacks it (M3, _plan_overpass_attack).
func _send_over_as_free_ball(ctx: RallyState) -> void:
	_ball_crossed_net(ctx)
	_swap_team_with_ball(ctx)
	RallySetPlanner.reset_sideout_assessment(ctx)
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
	if flight.is_empty() or match_data == null or not BallFlight.lands_in(_flight_landing(flight)["position"], ctx.court()):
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
		# M15: who gets up for it in time, from where they are and how they are moving.
		var chance_to_hit := PlayerMovementPlanner.meeting_for(ctx, athlete, contact, ctx.window_start + time, false,
			PlayerMovementPlanner.hitting_reach(athlete))
		if chance_to_hit == null or chance_to_hit.gap > PlayerMovementPlanner.HITTING_ARM or chance_to_hit.low_by > 0.0:
			continue
		var gap: float = chance_to_hit.gap
		if gap < attacker_gap:
			attacker = athlete
			attacker_gap = gap
	if attacker == null:
		return
	var take_roll: float = rng.randf()
	var take_chance: float = OVERPASS_ATTACK_BASE + (1.0 - OVERPASS_ATTACK_BASE) * clampf(float(attacker.game_read), 0.0, 1.0)
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "attack", ctx.team_with_ball, attacker, "attack the overpass" if take_roll <= take_chance \
			else "miss the chance to attack the overpass", [RallyTrace.against(take_roll, take_chance), "gets up for it, %.2f m short" % attacker_gap])
	if take_roll > take_chance:
		return
	var lane: String = "middle"
	if contact_local.z > RallySetPlanner.DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -RallySetPlanner.DUMP_LANE_EDGE:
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
		RallyRecorder.end_flight_at(ctx, ctx.event_log.events.back(), contact, time)
	ctx.ball_position = contact
	ctx.chosen_set_option = option
	var options: Array[Dictionary] = [option]
	ctx.set_options = options
	ctx.defensive_positioning_plan = SetPlayAnalysis.build_defensive_positioning_plan(
		ctx.court_side_for(ctx.team_without_ball), ctx.team_without_ball_match_data,
		ctx.strategy_for(ctx.team_without_ball), ctx.set_options)
	ctx.chosen_blocker = SetPlayAnalysis.choose_reacting_blocker(ctx.defensive_positioning_plan, option)
	ctx.incoming_flight = {}
	ctx.next_phase = SimEnums.Phase.Attack

func _resolve_set(ctx:RallyState) -> RallyState:

	ctx.next_phase = SimEnums.Phase.Attack

	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng)
	var chosen: AthleteData = ctx.second_ball.get("player")
	if chosen != null and chosen != ctx.last_toucher:
		# Decision 40: who could get to it was settled when the pass was played.
		if bool(ctx.second_ball.get("out_of_reach", false)):
			return RallyRescues.let_drop(self, ctx)
		if bool(ctx.second_ball.get("free_ball", false)):
			return RallyRescues.play_free_ball(self, ctx, chosen)
		setter = chosen
	if setter != null and setter == ctx.last_toucher:
		# The setter took the first ball, so someone else sets: the backup, else the best
		# hands (their roles' set priorities, M5e). The set options were read for the usual
		# setter; read them again so the stand-in isn't also the attacker.
		setter = ctx.strategy_for(ctx.team_with_ball).choose_setter(ctx.team_with_ball_match_data, rng, setter)
		RallySetPlanner.assess_set_phase(self, ctx, setter)
	elif ctx.chosen_set_option.is_empty():
		RallySetPlanner.assess_set_phase(self, ctx, setter)
	var set_origin: Vector3 = ctx.last_pass_target if ctx.last_pass_target != Vector3.ZERO else ctx.ball_position
	PlayerMovementPlanner.place_block_starts(ctx)
	if RallySetPlanner.setter_dumps(self, ctx, setter, set_origin):
		return _resolve_dump(ctx, setter, set_origin)
	RallyRecorder.log_phase(self, ctx, "set", "Executing set.", ctx.team_with_ball, setter)
	if RallyFaults.touch_fault(self, ctx, setter, "set"):
		return ctx
	var attempt := SetAttempt.new(setter, ctx, rng)

	var outcome := attempt.resolve()
	ctx.second_ball = {}
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(self, ctx, outcome, "set", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(self, ctx, "SET", outcome, ctx.team_with_ball)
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
	if RallyRescues.hitter_misses_set(ctx):
		return RallyRescues.rescue_bad_set(self, ctx, attacker)
	RallyRecorder.log_phase(self, ctx, "attack", "Executing spike.", ctx.team_with_ball, attacker)
	return _play_attack(ctx, attacker)

## One attack hit by `attacker` from `ctx.chosen_set_option`'s contact: the touch rules,
## the attack-hit and net faults, then the flight to the block.
func _play_attack(ctx: RallyState, attacker: AthleteData, forced_type: String = "", skill_override: float = -1.0) -> RallyState:
	ctx.next_phase = SimEnums.Phase.Block
	if RallyFaults.touch_fault(self, ctx, attacker, "attack"):
		return ctx
	if forced_type.is_empty() and _hitter_notices_libero_set(ctx, attacker):
		# Attacked from below the top of the net, which is legal (19.3.1.4): a soft ball over.
		# The hitter lets the set drop under the tape, so the set's record ends there.
		var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
		contact = _let_set_drop_to(ctx, attacker, contact, ctx.rules.net_height - LIBERO_SET_UNDER_TAPE)
		# M15: one who can't hold up for it any more hits it where it is, which is a fault.
		if contact.y <= ctx.rules.net_height:
			ctx.chosen_set_option["contact_position"] = contact
			ctx.chosen_set_option["libero_set_noticed"] = true
			forced_type = AttackAttempt.TYPE_TIP
	if RallyFaults.attack_rule_fault(self, ctx, attacker):
		return ctx
	if RallyFaults.hitter_net_fault(self, ctx, attacker):
		return ctx
	if RallyFaults.reaches_beyond_net(self, ctx, attacker):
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
	if RallyRescues.ball_out_of_net(self, ctx, attacker, outcome):
		return ctx
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(self, ctx, outcome, "attack", ctx.team_with_ball, ctx.team_without_ball)
	RallyRecorder.log_action(self, ctx, "DUMP" if outcome.metadata.has("dump") else "SPIKE", outcome, ctx.team_with_ball)
	_ball_crossed_net(ctx)
	ctx.incoming_flight = {}

	return ctx

## Where the last set is when it has come down to `height` (M6d's under-the-tape attack),
## with the set's record and the rally clock moved on to that moment. The set flew from
## its origin with its recorded velocity; returns `contact` unchanged if it was already low
## enough or the hitter can't be there for it then, and just lowered if the set's record is
## missing.
func _let_set_drop_to(ctx: RallyState, attacker: AthleteData, contact: Vector3, height: float) -> Vector3:
	if contact.y <= height:
		return contact
	var set_outcome: AttemptOutcome = null if ctx.event_log.events.is_empty() else ctx.event_log.events.back()
	if set_outcome == null or str(set_outcome.metadata.get("action", "")) != "set" or not set_outcome.metadata.has("projected_velocity"):
		contact.y = height
		return contact
	var velocity: Vector3 = VectorData.from_dict(set_outcome.metadata["projected_velocity"], Vector3.ZERO)
	var gravity_scale: float = float(set_outcome.metadata.get("gravity_scale", 1.0))
	var duration: float = float(set_outcome.metadata.get("projected_flight_time", 0.0))
	var arrival: Vector3 = VectorData.from_dict(set_outcome.metadata.get("projected_target_position", {}), contact)
	var origin: Vector3 = arrival - velocity * duration - Vector3(0.0, -0.5 * BallFlight.GRAVITY * gravity_scale * duration * duration, 0.0)
	var time: float = BallFlight.time_to_descend_to(origin, velocity, height, gravity_scale)
	if time <= duration:
		contact.y = height
		return contact
	var lowered: Vector3 = BallFlight.position_at(origin, velocity, time, gravity_scale)
	if ctx.tracking_by_athlete.has(attacker) and ctx.movement_time > 0.0:
		# They saw who set it as it was set, so they time their approach to it from then.
		var meeting := PlayerMovementPlanner.meeting_for(ctx, attacker, lowered, ctx.window_start + time, false,
			PlayerMovementPlanner.hitting_reach(attacker), 1.0, 1.0)
		if meeting.gap > PlayerMovementPlanner.HITTING_ARM or meeting.low_by > 0.0:
			return contact
		RallyRecorder.end_flight_at(ctx, set_outcome, lowered, time)
		PlayerMovementPlanner.meet_ball(ctx, attacker, lowered, "attack", 1.0, 1.0)
		return lowered
	RallyRecorder.end_flight_at(ctx, set_outcome, lowered, time)
	return lowered

## M6d: whether the hitter notices that the ball they are about to attack came from a
## libero's finger set in the front zone (19.3.1.4), so that they take it below the top of
## the net. False when there is nothing to notice. Missing it is likelier with a poorer
## read, under score pressure and in a fast transition; a miss attacks it above the net,
## which `RallyFaults.attack_rule_fault` then calls.
func _hitter_notices_libero_set(ctx: RallyState, attacker: AthleteData) -> bool:
	if attacker == null or not bool(ctx.chosen_set_option.get("libero_front_zone_overhand_set", false)):
		return false
	var contact: Vector3 = ctx.chosen_set_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO or contact.y <= ctx.rules.net_height:
		return false
	var miss_roll: float = rng.randf()
	var miss_chance: float = libero_set_miss_chance(ctx, attacker)
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.READ, "attack", ctx.team_with_ball, attacker, "misses that the libero set it with the fingers" if miss_roll < miss_chance \
			else "notices the libero's finger set and plays it from below the tape", ["misses it? " + RallyTrace.against(miss_roll, miss_chance)])
	return miss_roll >= miss_chance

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

## The dump itself: the setter's second contact is an attack hit, a tip over the net
## from where the pass arrived, judged with their `dump` rating.
func _resolve_dump(ctx: RallyState, setter: AthleteData, origin: Vector3) -> RallyState:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var contact_local: Vector3 = CourtGeometry.to_team_relative(origin, side)
	var lane: String = "middle"
	if contact_local.z > RallySetPlanner.DUMP_LANE_EDGE:
		lane = "left"
	elif contact_local.z < -RallySetPlanner.DUMP_LANE_EDGE:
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
	RallyRecorder.log_phase(self, ctx, "attack", "Setter dumps the second ball.", ctx.team_with_ball, setter)
	return _play_attack(ctx, setter, AttackAttempt.TYPE_TIP, float(setter.dump))

func _resolve_block(ctx:RallyState) -> RallyState:
	var blocker = ctx.chosen_blocker
	if blocker == null:
				blocker = SetPlayAnalysis.choose_reacting_blocker(ctx.defensive_positioning_plan, ctx.chosen_set_option)
	if blocker == null:
		blocker = ctx.strategy_for(ctx.team_without_ball).choose_blocker(ctx.team_without_ball_match_data, rng)
	RallyRecorder.log_phase(self, ctx, "block", "Executing block.", ctx.team_without_ball, blocker)
	var attempt := BlockAttempt.new(blocker, ctx, rng)

	var outcome := attempt.resolve()
	# The blocker who played it (BlockAttempt may hand it to one who reached the ball), so
	# the planner jumps them.
	if outcome.actor != null:
		blocker = outcome.actor
		ctx.chosen_blocker = blocker
	if RallyFaults.block_rule_fault(self, ctx, blocker, outcome):
		return ctx
	_apply_outcome(ctx, outcome)
	ctx.event_log.add(outcome)
	RallyRecorder.record_ball_touch(self, ctx, outcome, "block", ctx.team_without_ball, ctx.team_with_ball)
	RallyRecorder.log_action(self, ctx, "BLOCK ATTEMPT", outcome, ctx.team_without_ball)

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
		"origin": VectorData.from_dict(block_outcome.metadata.get("flight_origin", {}), ctx.ball_position),
		"velocity": VectorData.from_dict(block_outcome.metadata.get("projected_velocity", {}), Vector3.ZERO),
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
	RallySetPlanner.reset_sideout_assessment(ctx)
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
	RallyRecorder.log_phase(self, ctx, "dig", "Executing dig.", ctx.team_with_ball, digger)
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
	var rows: Variant = ctx.trace_rows()
	for athlete in match_data.court_players:
		if athlete == null:
			continue
		var distance: float = _distance_to_ball(ctx, match_data, athlete)
		if rows != null:
			rows.append(RallyTrace.player_row(ctx, ctx.team_with_ball, athlete, "%s is %.2f m from it" % [RallyTrace.name_of(athlete), distance]))
		if distance < best_distance:
			best_distance = distance
			best = athlete
	if ctx.tracing:
		RallyTrace.note(ctx, RallyTrace.INTENTION, "dig", ctx.team_with_ball, best, "%s: the nearest to the ball" % [
			"cover our own ball off the block" if ctx.dig_is_cover else "dig it"], rows)
	return best

## How far the player must move to the ball, as the reach model counts it (PassAttempt): from
## where they were when the ball arriving was sent, over its flight. A player who was running
## another way, or in the air, gets less far than one standing ready; how far short the
## planner leaves them (PlayerMovementPlanner.meeting) counts, so what the engine allows is
## what the replay shows.
func _distance_to_ball(ctx: RallyState, match_data: TeamMatchData, athlete: AthleteData) -> float:
	if match_data == null or athlete == null:
		return 0.0
	if not ctx.tracking_by_athlete.has(athlete):
		var position: Vector3 = match_data.get_phase_position_for_player(athlete, "receive", ctx.court_side_for(match_data.team))
		return Vector2(position.x - ctx.ball_position.x, position.z - ctx.ball_position.z).length()
	var from: Vector3 = PlayerMovementPlanner.standing_at(ctx, athlete, false)
	var distance: float = Vector2(from.x - ctx.ball_position.x, from.z - ctx.ball_position.z).length()
	if ctx.movement_time <= 0.0:
		return distance
	var on_feet: float = MovementModel.distance_in(athlete, float(ctx.incoming_flight.get("read_time", PassAttempt.AMPLE_READ_TIME)) \
		- MovementModel.reaction_time(athlete, float(ctx.incoming_flight.get("readability", 1.0))))
	var short: float = _short_of_ball(ctx, athlete)
	return on_feet + short if short > 0.01 else minf(distance, on_feet)

## Metres short of the ball now arriving that `athlete` ends on their feet (0: they get there).
func _short_of_ball(ctx: RallyState, athlete: AthleteData) -> float:
	var meeting := PlayerMovementPlanner.meeting_for(ctx, athlete, ctx.ball_position, ctx.movement_time, false, INF,
		float(ctx.incoming_flight.get("readability", 1.0)), _read_already(ctx))
	return meeting.gap if meeting != null else 0.0

## Seconds of the ball's flight the players had been reading before the window they play it in
## opened: a spike's, before it passed the block.
func _read_already(ctx: RallyState) -> float:
	return maxf(float(ctx.incoming_flight.get("read_time", 0.0)) - (ctx.movement_time - ctx.window_start), 0.0)

## Asks the team's DecisionProvider (M7b). The AI's choice is worked out first, always, so
## the random numbers drawn never depend on who decides. Returns the choice to use; a
## pending answer records the request (the rally stops) and returns the AI's choice so
## the rest of this attempt runs harmlessly until the engine notices.
func _decide(ctx: RallyState, kind: String, team: TeamData, options: Variant, ai_choice: Variant,
		actor: AthleteData = null) -> Variant:
	var match_data := ctx.match_data_for(team)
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
	if ctx.tracing and not bool(answer.get("ai", false)):
		RallyTrace.note(ctx, RallyTrace.CALL, str({"serve_plan": "serve", "receiver": "receive", "dog_shot": "receive", "set_option": "set",
			"dump": "set", "block": "block"}.get(kind, "attack")), team, actor, "the manager called the %s" % RallyTrace.plain(kind),
			["the AI would have chosen %s; the call was %s" % [str(ai_choice), str(answer.get("choice", ai_choice))]])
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

func _ball_crossed_net(ctx: RallyState) -> void:
	ctx.team_touches = 0
	ctx.last_toucher = null

func _apply_outcome(ctx: RallyState, outcome: AttemptOutcome) -> void:
	if outcome.terminal:
		ctx.is_terminal = true
		ctx.point_winner = outcome.point_winner

## Where the server hits the ball: behind the end line for a standing serve, just inside
## it for a jump serve (taken off behind the line), at a height from the athlete.
func _serve_contact_point(ctx: RallyState, server: AthleteData, serving_team: TeamData, serving_side: float) -> Vector3:
	var height: float = ServeAttempt.contact_height_for(server, ctx.serve_type)
	var court: CourtGeometry = ctx.court()
	var depth: float = court.half_length + 0.9
	var lateral: float = 0.0
	var match_data: TeamMatchData = ctx.match_data_for(serving_team)
	if match_data != null and server != null:
		var stand: Vector3 = CourtGeometry.to_team_relative(
			match_data.get_phase_position_for_player(server, "serve", serving_side, server, true),
			serving_side
		)
		# The serving spot is set for the standard court: keep its distance behind the end line.
		depth = maxf(stand.x - court.length_shortfall(), court.half_length)
		lateral = stand.z
	if ctx.serve_type == "jump":
		depth = court.half_length - 0.6
	return CourtGeometry.to_world(Vector3(depth, height, lateral), serving_side)

func _choose_receiving_strategy(ctx: RallyState) -> void:
	if ctx.receiving_team == null or ctx.strategy_for(ctx.receiving_team) == null:
		return
	RallyRecorder.emit_step(self, ctx, "To do: have the receiving team decide on a serve reception layout")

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
	if planned_target != Vector3.ZERO:
		planned_target = TeamServeStrategy.clamp_serve_target(planned_target, ctx.court())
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
	RallyRecorder.emit_step(self, ctx, "[Sim][serve] Serve plan locked in | %s" % target_summary)
	if ctx.tracing:
		RallyTrace.serve_plan(ctx, plan)
