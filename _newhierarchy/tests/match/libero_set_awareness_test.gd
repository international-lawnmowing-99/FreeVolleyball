extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M6d: a hitter must notice when the ball they are about to attack came from a libero's
## overhand finger set in the front zone (rule 19.3.1.4). One who does attacks it from
## below the top of the net; one who doesn't attacks it above the net, which is a fault.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_missing_it_follows_read_pressure_and_transition() -> void:
	var sim := _sim(401)
	var ctx := sim._create_rally_context()
	var hitter := AthleteData.new()
	hitter.game_read = 0.8
	var calm: float = RallyEngine.libero_set_miss_chance(ctx, hitter)
	hitter.game_read = 0.2
	var poor_reader: float = RallyEngine.libero_set_miss_chance(ctx, hitter)
	check(poor_reader > calm, "a poorer reader misses it more often (%.2f vs %.2f)" % [poor_reader, calm])
	ctx.team_a_points = 23
	ctx.team_b_points = 23
	var pressured: float = RallyEngine.libero_set_miss_chance(ctx, hitter)
	check(pressured > poor_reader, "more under pressure (%.2f)" % pressured)
	ctx.attack_count = 2
	check(RallyEngine.libero_set_miss_chance(ctx, hitter) > pressured, "and more in a fast transition")
	hitter.game_read = 1.0
	check_eq(RallyEngine.libero_set_miss_chance(ctx, hitter), 0.0, "a perfect reader never misses it")

func test_a_hitter_who_notices_attacks_below_the_tape() -> void:
	var sim := _sim(402)
	var ctx := sim._create_rally_context()
	var hitter: AthleteData = ctx.team_with_ball_match_data.court_players[3]  # position 4, front row
	hitter.game_read = 1.0
	_libero_set(ctx)
	sim.rally_engine._play_attack(ctx, hitter)
	var attack: AttemptOutcome = ctx.event_log.events.back()
	check_eq(str(attack.metadata.get("action", "")), "spike", "an attack, not a fault")
	check(bool(attack.metadata.get("libero_set_noticed", false)), "noticed")
	check_eq(str(attack.metadata.get("attack_type", "")), AttackAttempt.TYPE_TIP, "played soft")
	var origin: Dictionary = attack.metadata["flight_origin"]
	check(float(origin["y"]) < ctx.rules.net_height, "from below the top of the net (%.2f)" % float(origin["y"]))

func test_a_hitter_who_misses_it_commits_the_fault() -> void:
	var faults := 0
	for seed_value in range(403, 423):
		var sim := _sim(seed_value)
		var ctx := sim._create_rally_context()
		var hitter: AthleteData = ctx.team_with_ball_match_data.court_players[3]
		hitter.game_read = 0.0
		ctx.attack_count = 1
		_libero_set(ctx)
		sim.rally_engine._play_attack(ctx, hitter)
		var last: AttemptOutcome = ctx.event_log.events.back()
		if str(last.metadata.get("result", "")) == AttemptResults.FAULT_LIBERO_SET_ATTACK:
			faults += 1
			check_eq(str(last.metadata.get("rule", "")), "19.3.1.4", "the libero rule is named")
			check(ctx.point_winner == ctx.team_without_ball, "point to the opponents")
	check(faults >= 8, "a poor reader in transition often misses it (%d/20)" % faults)

func _libero_set(ctx: RallyState) -> void:
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	ctx.chosen_set_option = {
		"contact_position": CourtGeometry.to_world(Vector3(0.9, 3.2, 3.0), side),
		"attack_lane": "left",
		"court_bucket": "front",
		"set_difficulty": 0.3,
		"horizontal_share": SpikeJump.FRONT_HORIZONTAL_SHARE,
		"libero_front_zone_overhand_set": true,
	}

func _sim(seed_value: int) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(a, b, seed_value)
	sim.rally_engine.net_fault_scale = 0.0
	return sim
