extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M6b, the rules that needed M3's play near the net: reaching beyond the net (an early
## block on a tight set, 14.6.1; attacking an overpass before it has crossed, 13.3.1), a
## ball driven into the net and played out of it (10.3), and a first-hit ball chased back
## through the external space (10.1.2) or out for crossing outside the antennae (8.4.3).

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_play_stays_whole"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_chances() -> void:
	check_eq(NetFaults.early_block_chance(0.5, 1.0), 0.0, "no early block off a set at a normal distance")
	check(NetFaults.early_block_chance(0.05, 1.0) > NetFaults.early_block_chance(0.3, 1.0), "the tighter, the likelier")
	check(NetFaults.early_block_chance(0.1, 1.7) > NetFaults.early_block_chance(0.1, 0.5), "a committing block reaches more")
	check(NetFaults.overpass_early_chance(0.2) > NetFaults.overpass_early_chance(0.9), "a poor reader goes early more often")

func test_a_blocker_reaching_over_on_a_tight_set_is_a_fault() -> void:
	var sim := _sim(91)
	var ctx := sim._create_rally_context()
	var attacker := _front(ctx.team_with_ball_match_data)
	ctx.chosen_blocker = _front(ctx.team_without_ball_match_data)
	ctx.chosen_set_option = {"attacker": attacker, "contact_position": _world(ctx, Vector3(0.05, 3.2, 1.0))}
	sim.rally_engine.net_fault_scale = 1000.0
	check(RallyFaults.reaches_beyond_net(sim.rally_engine, ctx, attacker), "forced")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq([fault.metadata.get("result"), fault.metadata.get("rule")], [AttemptResults.FAULT_BLOCK_BEYOND_NET, "14.6.1"], "recorded")
	check_eq(fault.actor, ctx.chosen_blocker, "the blocker's fault")
	check(ctx.point_winner == ctx.team_with_ball, "point to the attackers")

func test_attacking_an_overpass_before_it_crosses_is_a_fault() -> void:
	var sim := _sim(92)
	var ctx := sim._create_rally_context()
	var attacker := _front(ctx.team_with_ball_match_data)
	ctx.chosen_set_option = {"attacker": attacker, "contact_position": _world(ctx, Vector3(0.5, 3.0, 0.0)),
		"overpass_attack": true, "reached_over": true}
	sim.rally_engine._play_attack(ctx, attacker)
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq([fault.metadata.get("result"), fault.metadata.get("rule")], [AttemptResults.FAULT_ATTACK_BEYOND_NET, "13.3.1"], "recorded")
	check(ctx.point_winner == ctx.team_without_ball, "point to the other team")

func test_a_ball_in_the_net_is_played_out_of_it() -> void:
	for touches in [1, 2]:
		var sim := _sim(93 + touches)
		var ctx := sim._create_rally_context()
		PlayerMovementPlanner.initialise_rally_tracking(ctx)
		var match_data := ctx.team_with_ball_match_data
		var attacker := _front(match_data)
		var saver: AthleteData = null
		for athlete in match_data.court_players:
			if athlete != attacker and saver == null:
				saver = athlete
		PlayerMovementPlanner.place_at_contact(ctx, saver, _world(ctx, Vector3(0.8, 0.0, 1.0)))
		ctx.team_touches = touches
		ctx.last_toucher = attacker
		var outcome := _into_net(ctx, attacker)
		check(RallyRescues.ball_out_of_net(sim.rally_engine, ctx, attacker, outcome), "saved with %d touch(es) used" % touches)
		check_eq(str(outcome.metadata["result"]), AttemptResults.SPIKE_INTO_NET, "not an attack error")
		check_false(ctx.is_terminal, "the rally goes on")
		var last: AttemptOutcome = ctx.event_log.events.back()
		check_eq(str(last.metadata.get("result", "")), AttemptResults.SET_FREE_BALL_OVER, "and the ball goes over")
		check(bool(last.metadata.get("out_of_net", false)), "out of the net")
		var after: Array = ctx.event_log.events.slice(ctx.event_log.events.find(outcome) + 1)
		check_eq(after.size(), 3 - touches, "one touch each that was left")
		check(after.all(func(e: AttemptOutcome) -> bool: return e.actor != attacker), "never by the player who drove it in")
	# A third touch in the net is an attack error.
	var sim := _sim(97)
	var ctx := sim._create_rally_context()
	var attacker := _front(ctx.team_with_ball_match_data)
	ctx.team_touches = 3
	check_false(RallyRescues.ball_out_of_net(sim.rally_engine, ctx, attacker, _into_net(ctx, attacker)), "no touch left")

func test_a_first_hit_outside_the_antenna_can_be_chased() -> void:
	var sim := _sim(98)
	var ctx := sim._create_rally_context()
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	var match_data := ctx.team_with_ball_match_data
	var passer: AthleteData = match_data.court_players[0]
	var chaser: AthleteData = match_data.court_players[1]
	var outcome := _wide_pass(ctx, passer)
	ctx.incoming_flight = sim.rally_engine._flight_from_record(outcome.metadata["origin_world"], outcome, ctx.team_with_ball)
	check(RallyFaults.crossed_outside_antennae(ctx, ctx.incoming_flight), "it crossed outside the antenna")
	for athlete in match_data.court_players:
		PlayerMovementPlanner.place_at_contact(ctx, athlete, _world(ctx, Vector3(8.5, 0.0, -4.0)))
	check_false(RallyRescues.chase_through_external_space(sim.rally_engine, ctx, outcome), "nobody near: out")
	PlayerMovementPlanner.place_at_contact(ctx, chaser, _world(ctx, Vector3(1.0, 0.0, 4.8)))
	ctx.team_touches = 1
	ctx.last_toucher = passer
	check(RallyRescues.chase_through_external_space(sim.rally_engine, ctx, outcome), "chased round the post")
	var events := ctx.event_log.events
	check(bool(events.back().metadata.get("external_space", false)), "played back and over")
	check_false(ctx.is_terminal, "in play")

func test_seeded_play_stays_whole() -> void:
	var sim := _sim(99)
	sim.record_detail = false
	sim.play_match()
	var result := sim.build_match_result()
	for slot in ["a", "b"]:
		var team := result.team(slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks + team.points_from_opponent_errors
			+ team.points_from_penalties + team.points_unattributed, team.points_won, "%s: the box score adds up" % slot)

# --- fixtures ---

func _into_net(ctx: RallyState, attacker: AthleteData) -> AttemptOutcome:
	var at_net := _world(ctx, Vector3(0.0, 1.9, 1.0))
	var outcome := AttemptOutcome.new()
	outcome.actor = attacker
	outcome.success = false
	outcome.terminal = true
	outcome.point_winner = ctx.team_without_ball
	outcome.metadata = {"action": "spike", "result": AttemptResults.SPIKE_ERROR, "error_kind": "net",
		"projected_target_position": {"x": at_net.x, "y": at_net.y, "z": at_net.z}, "projected_flight_time": 0.3}
	return outcome

## A first contact flying over the net wide of the left antenna, as a pass's record.
func _wide_pass(ctx: RallyState, passer: AthleteData) -> AttemptOutcome:
	var side := ctx.court_side_for(ctx.team_with_ball)
	var origin := _world(ctx, Vector3(2.0, 1.0, 3.8))
	var target := _world(ctx, Vector3(-3.0, 0.0, 6.5))
	var over := Vector3(0.0, 4.0, lerpf(origin.z, target.z, 0.4))
	var velocity := BallFlight.velocity_through(origin, over, target, 1.0)
	var time := BallFlight.time_to_descend_to(origin, velocity, 0.0, 1.0)
	var outcome := AttemptOutcome.new()
	outcome.actor = passer
	outcome.success = true
	outcome.metadata = {"action": "receive", "result": AttemptResults.PASS_OVERPASS_OUT, "origin_world": origin,
		"flight_origin": {"x": origin.x, "y": origin.y, "z": origin.z}, "gravity_scale": 1.0,
		"projected_velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z},
		"projected_target_position": {"x": target.x, "y": 0.0, "z": target.z}, "projected_flight_time": time}
	ctx.ball_position = origin
	return outcome

func _front(match_data: TeamMatchData) -> AthleteData:
	for athlete in match_data.court_players:
		if CourtCoordinateSystem.is_front_court(int(athlete.rotation_position)) and not match_data.is_libero(athlete):
			return athlete
	return null

func _world(ctx: RallyState, local: Vector3) -> Vector3:
	return CourtGeometry.to_world(local, ctx.court_side_for(ctx.team_with_ball))

func _sim(seed_value: int) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value)
