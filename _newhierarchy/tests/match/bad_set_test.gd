extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3, decision 40(e): when a bad set leaves the planned hitter unable to get to it, another
## hitter who can attacks it, else someone rolls it over (a down ball), else someone plays it
## over as a free ball.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_rescues_are_rare_and_legal"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dee"]
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_a_late_hitter_hands_the_set_on() -> void:
	var setup := _setup(611)
	var ctx: RallyState = setup["ctx"]
	var engine: RallyEngine = setup["sim"].rally_engine
	var planned: AthleteData = setup["front"][0]
	var other: AthleteData = setup["front"][1]
	# The set drifts to the middle of the left side; the planned hitter is far off on the right.
	_place(ctx, planned, _world(ctx, Vector3(3.5, 0.0, -4.0)))
	for athlete in setup["rest"]:
		_place(ctx, athlete, _world(ctx, Vector3(8.0, 0.0, -4.0)))
	var landing := _add_bad_set(ctx, setup["setter"], planned)
	_place(ctx, other, _world(ctx, Vector3(landing.x, 0.0, landing.z)))
	check(RallyRescues.hitter_misses_set(ctx), "the planned hitter can't get there")
	RallyRescues.rescue_bad_set(engine, ctx, planned)
	var played: AttemptOutcome = ctx.event_log.events.back()
	check_eq(str(played.metadata.get("action", "")), "spike", "attacked")
	check_eq(played.actor, other, "by the hitter who could get there")
	check_eq(str(played.metadata.get("bad_set_rescue", "")), "other_hitter", "recorded as a rescue")

func test_one_who_only_just_gets_there_plays_a_free_ball() -> void:
	var played := _rescued_with_one_at(3.2)
	check_eq(str(played.metadata.get("result", "")), AttemptResults.SET_FREE_BALL_OVER, "a free ball over")
	check_eq(str(played.metadata.get("bad_set_rescue", "")), "free_ball", "recorded as a rescue")

## M15: nobody plays a ball they can't get to.
func test_with_nobody_in_reach_the_ball_drops() -> void:
	var played := _rescued_with_one_at(INF)
	check_eq(str(played.metadata.get("action", "")), "landing", "it comes down")
	check_eq(str(played.metadata.get("bad_set_rescue", "")), "", "with no rescue")

## The last record after a bad set with one player `metres` from where it comes down and
## everyone else in the far corner (all of them for INF).
func _rescued_with_one_at(metres: float) -> AttemptOutcome:
	var setup := _setup(612)
	var ctx: RallyState = setup["ctx"]
	var engine: RallyEngine = setup["sim"].rally_engine
	var planned: AthleteData = setup["front"][0]
	var everyone: Array = setup["front"] + setup["rest"]
	for athlete in everyone:
		_place(ctx, athlete, _world(ctx, Vector3(8.5, 0.0, -4.4)))
	var landing := _add_bad_set(ctx, setup["setter"], planned)
	if metres < INF:
		_place(ctx, setup["rest"][0], _world(ctx, Vector3(landing.x + metres, 0.0, landing.z)))
	RallyRescues.rescue_bad_set(engine, ctx, planned)
	var played: AttemptOutcome = ctx.event_log.events.back()
	check(played.actor != setup["setter"] or str(played.metadata.get("action", "")) == "landing", "not the setter again")
	return played

func test_seeded_rescues_are_rare_and_legal() -> void:
	var sets := 0
	var rescues: Array[TimelineEvent] = []
	for i in range(10):
		var sim := _sim(700 + i, MatchFixtures.short_rules(2, 15, 7))
		sim.record_detail = false
		sim.play_match()
		var events := sim.timeline.events
		for index in range(events.size()):
			var event: TimelineEvent = events[index]
			if event.type == "set":
				sets += 1
			if event.details.has("bad_set_rescue"):
				rescues.append(event)
				var previous: TimelineEvent = events[index - 1]
				check(previous.actor != event.actor, "the setter doesn't play it again")
	check(not rescues.is_empty(), "bad sets are rescued (%d)" % rescues.size())
	check(rescues.size() * 40 < sets, "rarely: %d of %d sets" % [rescues.size(), sets])

# --- fixtures ---

## Adds a bad set's record from the pass target, going left and dropping; returns the
## team-relative point where it comes down to 2.6 m.
func _add_bad_set(ctx: RallyState, setter: AthleteData, planned: AthleteData) -> Vector3:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var origin_local := Vector3(1.7, 2.5, 0.0)
	var velocity_local := Vector3(0.8, 4.2, 2.6)
	var origin := _world(ctx, origin_local)
	var velocity := CourtGeometry.to_world(velocity_local, side)
	var time := BallFlight.time_to_descend_to(origin, velocity, 2.6, 1.0)
	var end := BallFlight.position_at(origin, velocity, time, 1.0)
	var outcome := AttemptOutcome.new()
	outcome.actor = setter
	outcome.success = true
	outcome.metadata = {"action": "set", "set_quality": "imperfect", "contact_adjustment": "adjusted", "hitter_late_by": 2.0,
		"projected_velocity": {"x": velocity.x, "y": velocity.y, "z": velocity.z}, "projected_flight_time": time,
		"projected_target_position": {"x": end.x, "y": end.y, "z": end.z}, "result": AttemptResults.SET_IMPERFECT_OWN_SIDE}
	ctx.event_log.add(outcome)
	ctx.last_toucher = setter
	ctx.team_touches = 2
	ctx.ball_position = end
	ctx.chosen_set_option = {"attacker": planned, "contact_position": end, "court_bucket": "front", "set_difficulty": 0.6}
	return CourtGeometry.to_team_relative(end, side)

func _world(ctx: RallyState, local: Vector3) -> Vector3:
	return CourtGeometry.to_world(local, ctx.court_side_for(ctx.team_with_ball))

func _setup(seed_value: int) -> Dictionary:
	var sim := _sim(seed_value)
	var ctx := sim._create_rally_context()
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	var match_data := ctx.team_with_ball_match_data
	var setter: AthleteData = ctx.strategy_for(ctx.team_with_ball).choose_setter(match_data, sim.rng)
	var front: Array = []
	var rest: Array = []
	for athlete in match_data.court_players:
		if athlete == setter:
			continue
		if CourtCoordinateSystem.is_front_court(athlete.rotation_position) and not match_data.is_libero(athlete):
			front.append(athlete)
		else:
			rest.append(athlete)
	ctx.last_pass_target = _world(ctx, Vector3(1.7, 2.5, 0.0))
	return {"sim": sim, "ctx": ctx, "setter": setter, "front": front, "rest": rest}

func _place(ctx: RallyState, athlete: AthleteData, position: Vector3) -> void:
	PlayerMovementPlanner.place_at_contact(ctx, athlete, position)

func _sim(seed_value: int, rules: RulesProfile = null) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value, null, rules)
