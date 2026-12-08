extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3: the dog shot, a team tactic. The receiver sends an easy serve straight back over
## on the first contact, from below the top of the net. Kevin Rudd has a gift for it.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_team_with_the_tactic_dog_shots_and_one_without_never_does"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_a_team_with_the_tactic_dog_shots_and_one_without_never_does() -> void:
	var sim := _sim(411)
	sim.team_a_match_data.strategy.dog_shot_rate = 1.0
	sim.team_b_match_data.strategy.dog_shot_rate = 0.0
	sim.record_detail = false
	var rallies := 0
	while not sim.match_over and rallies < 400:
		sim.play_point()
		rallies += 1
	var by_slot := {"a": 0, "b": 0}
	for event in sim.timeline.of_type("spike"):
		if bool(event.details.get("dog_shot", false)):
			by_slot[str(event.team)] += 1
			check_eq(str(event.details.get("attack_type", "")), AttackAttempt.TYPE_CONTROLLED, "a controlled shot")
	check(int(by_slot["a"]) > 0, "the team with the tactic dog-shots (%d)" % by_slot["a"])
	check_eq(int(by_slot["b"]), 0, "the team without it never does")
	var result := sim.build_match_result()
	for slot in ["a", "b"]:
		var team := result.team(slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
			+ team.points_from_opponent_errors + team.points_unattributed, team.points_won, "%s: the box score adds up" % slot)

func test_the_dog_shot_is_played_from_under_the_tape() -> void:
	var sim := _sim(412)
	var ctx := sim._create_rally_context()
	var receiver: AthleteData = ctx.team_with_ball_match_data.court_players[4]
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	ctx.ball_position = CourtGeometry.to_world(Vector3(6.0, 2.9, 0.0), side)
	ctx.incoming_flight = _easy_serve(ctx)
	sim.rally_engine._play_dog_shot(ctx, receiver)
	var contact: Vector3 = ctx.chosen_set_option["contact_position"]
	check(contact.y < ctx.rules.net_height, "contact under the tape, so attacking the serve is legal (13.2.4)")
	var attack: AttemptOutcome = ctx.event_log.events.back()
	check(bool(attack.metadata.get("dog_shot", false)) or str(attack.metadata.get("action", "")) == "fault",
		"recorded as a dog shot (or a fault)")

func test_only_kevin_rudd_has_the_gift() -> void:
	var kevin := AthleteData.new()
	kevin.first_name = "Kevin"
	kevin.last_name = "Rudd"
	check(RallyEngine.is_dog_shot_specialist(kevin), "Kevin Rudd")
	for name in [["Kevin", "Ruddock"], ["Kev", "Rudd"], ["Therese", "Rein"]]:
		var other := AthleteData.new()
		other.first_name = name[0]
		other.last_name = name[1]
		check_false(RallyEngine.is_dog_shot_specialist(other), "%s %s" % name)
	# A serve too hard for anyone else is still in Kevin's window.
	var sim := _sim(413)
	var ctx := sim._create_rally_context()
	sim.team_a_match_data.strategy.dog_shot_rate = 1.0
	sim.team_b_match_data.strategy.dog_shot_rate = 1.0
	ctx.incoming_flight = _easy_serve(ctx)
	var base: float = PassAttempt.difficulty_for(PassAttempt.describe_incoming(ctx.incoming_flight, ctx.ball_velocity))
	var extra: float = 0.5 - base
	var ordinary: AthleteData = ctx.team_with_ball_match_data.court_players[4]
	var tries := {"ordinary": 0, "kevin": 0}
	for _i in range(200):
		if sim.rally_engine._dog_shoots(ctx, ordinary, extra):
			tries["ordinary"] += 1
		if sim.rally_engine._dog_shoots(ctx, kevin, extra):
			tries["kevin"] += 1
	check_eq(int(tries["ordinary"]), 0, "nobody else tries a serve this hard")
	check(int(tries["kevin"]) > 0, "Kevin does (%d of 200)" % tries["kevin"])

func _easy_serve(ctx: RallyState) -> Dictionary:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin := CourtGeometry.to_world(Vector3(-9.5, 2.5, 0.0), side)
	var target := CourtGeometry.to_world(Vector3(6.0, 0.0, 0.0), side)
	var velocity := BallFlight.velocity_through(origin, Vector3(0.0, 3.6, 0.0), target, 1.0)
	return {"origin": origin, "velocity": velocity, "gravity_scale": 1.0, "now": 1.4, "read_time": 1.4,
		"source": "serve", "readability": 1.0, "sender": null, "sender_team": ctx.team_without_ball}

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
