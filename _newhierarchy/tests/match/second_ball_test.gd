extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Decision 40 (a, b): who plays the second ball. The setter takes it if they can reach it
## with no more of a lunge than the manager's setter_chase; otherwise the fallback chain
## (libero, nearest player who can set it on their feet, anyone), and a long lunge by a
## stand-in becomes a free ball over.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_play_has_free_balls_over"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_the_setter_takes_a_ball_in_reach() -> void:
	var setup := _setup(501)
	var ctx: RallyState = setup["ctx"]
	var setter: AthleteData = setup["setter"]
	_place(ctx, setter, ctx.last_pass_target + Vector3(0.5, 0.0, 0.0))
	var choice: Dictionary = RallySetPlanner.choose_second_ball(setup["sim"].rally_engine, ctx, setup["passer"])
	check(choice.get("player") == setter, "the setter")
	check_eq(float(choice["lunge"]), 0.0, "on their feet")
	check_false(bool(choice["free_ball"]), "and sets it")

func test_how_far_the_setter_chases_is_the_managers_call() -> void:
	var setup := _setup(502)
	var ctx: RallyState = setup["ctx"]
	var setter: AthleteData = setup["setter"]
	var on_feet: float = MovementModel.distance_in(setter, ctx.time_to_set_contact - MovementModel.reaction_time(setter))
	_place(ctx, setter, ctx.last_pass_target + Vector3(on_feet + 0.8, 0.0, 0.0))
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	strategy.setter_chase = 1.0
	var engine: RallyEngine = setup["sim"].rally_engine
	check(RallySetPlanner.choose_second_ball(engine, ctx, setup["passer"]).get("player") == setter, "a setter told to dive goes for it")
	strategy.setter_chase = 0.0
	var other: Dictionary = RallySetPlanner.choose_second_ball(engine, ctx, setup["passer"])
	check(other.get("player") != setter and other.get("player") != setup["passer"], "one told not to leaves it to the next in the chain")

func test_the_chain_follows_the_managers_order() -> void:
	var setup := _setup(503)
	var ctx: RallyState = setup["ctx"]
	var strategy: TeamStrategy = ctx.strategy_for(ctx.team_with_ball)
	strategy.setter_chase = 0.0
	_place(ctx, setup["setter"], ctx.last_pass_target + Vector3(8.0, 0.0, 0.0))
	var engine: RallyEngine = setup["sim"].rally_engine
	var near: AthleteData = null
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete != setup["setter"] and athlete != setup["passer"] and not ctx.team_with_ball_match_data.is_libero(athlete):
			near = athlete
			break
	for athlete in ctx.team_with_ball_match_data.court_players:
		if athlete != setup["setter"]:
			_place(ctx, athlete, ctx.last_pass_target + Vector3(7.0, 0.0, 0.0))
	_place(ctx, near, ctx.last_pass_target + Vector3(0.3, 0.0, 0.0))
	strategy.setter_fallback.assign(["standing_setter", "anyone"])
	check(RallySetPlanner.choose_second_ball(engine, ctx, setup["passer"]).get("player") == near, "the nearest who can set it on their feet")
	_place(ctx, near, ctx.last_pass_target + Vector3(6.5, 0.0, 0.0))
	var desperate: Dictionary = RallySetPlanner.choose_second_ball(engine, ctx, setup["passer"])
	check(bool(desperate.get("free_ball", false)), "nobody near: it goes over as a free ball")

func test_seeded_play_has_free_balls_over() -> void:
	var sim := _sim(504)
	sim.record_detail = false
	while not sim.match_over:
		sim.play_point()
	var free_balls := sim.timeline.of_type("set").filter(func(e: TimelineEvent) -> bool: return e.cause == AttemptResults.SET_FREE_BALL_OVER)
	var sets := sim.timeline.of_type("set").size()
	check(free_balls.size() * 20 < sets, "free balls are the exception (%d of %d second balls)" % [free_balls.size(), sets])

func _setup(seed_value: int) -> Dictionary:
	var sim := _sim(seed_value)
	var ctx := sim._create_rally_context()
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	var match_data := ctx.team_with_ball_match_data
	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(match_data, sim.rng)
	var passer: AthleteData = null
	for athlete in match_data.court_players:
		if athlete != setter and not match_data.is_libero(athlete):
			passer = athlete
	ctx.last_pass_target = CourtGeometry.to_world(Vector3(1.7, 2.5, 0.0), ctx.court_side_for(ctx.team_with_ball))
	ctx.time_to_set_contact = 1.0
	return {"sim": sim, "ctx": ctx, "setter": setter, "passer": passer}

func _place(ctx: RallyState, athlete: AthleteData, position: Vector3) -> void:
	PlayerMovementPlanner.place_at_contact(ctx, athlete, position)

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
