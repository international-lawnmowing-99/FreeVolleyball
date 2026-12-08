extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M6b: net faults from the action. Touching the net and crossing the centre line by
## hitters (tight sets) and blockers (long moves along the net), and back-row players or
## liberos completing a block. Each fault is forced and checked for its point and rule.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_chances_follow_the_action() -> void:
	var hitter := AthleteData.new()
	hitter.height = 1.95
	hitter.vertical_jump = 0.85
	var ideal := SpikeJump.ideal_contact_distance(hitter, false)
	var easy := NetFaults.hitter_chances(hitter, ideal, false)
	var tight := NetFaults.hitter_chances(hitter, ideal * 0.3, false)
	check(float(tight["net"]) > 5.0 * float(easy["net"]), "a tight set makes a net touch far likelier")
	check(float(NetFaults.hitter_chances(hitter, ideal, true)["net"]) > float(easy["net"]), "so does a bad set")
	check(float(NetFaults.blocker_chances(3.0)["net"]) > 3.0 * float(NetFaults.blocker_chances(0.0)["net"]),
		"a broad block touches the net more often")
	check(float(easy["net"]) < 0.01 and float(NetFaults.blocker_chances(0.0)["centre_line"]) < 0.01, "rare by default")

func test_a_hitter_net_touch_gives_the_blockers_the_point() -> void:
	var sim := _sim(81)
	var ctx := sim._create_rally_context()
	var attacker: AthleteData = ctx.team_with_ball_match_data.court_players[3]
	ctx.chosen_set_option = {"contact_position": CourtGeometry.to_world(Vector3(0.6, 3.2, 1.0), ctx.court_side_for(ctx.team_with_ball))}
	sim.rally_engine.net_fault_scale = 1000.0
	check(RallyFaults.hitter_net_fault(sim.rally_engine, ctx, attacker), "forced")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check(fault.metadata["result"] in [AttemptResults.FAULT_NET_TOUCH, AttemptResults.FAULT_CENTRE_LINE], "a net fault")
	check(fault.metadata["rule"] in ["11.4.4", "11.4.3"], "with its rule")
	check(ctx.point_winner == ctx.team_without_ball, "point to the blockers")

func test_a_blocker_net_fault_gives_the_attackers_the_point() -> void:
	var sim := _sim(82)
	var ctx := sim._create_rally_context()
	var blocker: AthleteData = ctx.team_without_ball_match_data.court_players[2]  # position 3, front row
	ctx.chosen_set_option = {"contact_position": CourtGeometry.to_world(Vector3(1.0, 3.2, 3.0), ctx.court_side_for(ctx.team_with_ball))}
	var outcome := BlockOutcome.new()
	outcome.metadata["result"] = AttemptResults.BLOCK_DEFLECTION
	sim.rally_engine.net_fault_scale = 1000.0
	check(RallyFaults.block_rule_fault(sim.rally_engine, ctx, blocker, outcome), "forced")
	check(ctx.point_winner == ctx.team_with_ball, "point to the attackers")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq(fault.metadata["attempted_phase"], "block", "a blocker's fault")

func test_a_back_row_block_is_a_fault() -> void:
	var sim := _sim(83)
	var ctx := sim._create_rally_context()
	var back_row: AthleteData = ctx.team_without_ball_match_data.court_players[0]  # position 1
	var outcome := BlockOutcome.new()
	outcome.metadata["result"] = AttemptResults.BLOCK_KILL
	check(RallyFaults.block_rule_fault(sim.rally_engine, ctx, back_row, outcome), "a back-row player completed a block")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq([fault.metadata["result"], fault.metadata["rule"]], [AttemptResults.FAULT_ILLEGAL_BLOCK, "14.6.2"], "recorded")
	check(ctx.point_winner == ctx.team_with_ball, "point to the attackers")
	var untouched := BlockOutcome.new()
	untouched.metadata["result"] = AttemptResults.BLOCK_NO_TOUCH
	untouched.metadata["reason"] = "no_reachable_blocker"
	check_false(RallyFaults.block_rule_fault(sim.rally_engine, sim._create_rally_context(), back_row, untouched), "no touch, no block")

func test_forced_net_faults_in_play_score_correctly() -> void:
	var sim := _sim(84)
	sim.rally_engine.net_fault_scale = 1000.0
	for _i in range(15):
		sim.play_point()
	var faults := sim.timeline.of_type("fault")
	check(faults.size() >= 10, "most rallies end in a net fault (%d)" % faults.size())
	var result := sim.build_match_result()
	var errors := 0
	for slot in ["a", "b"]:
		var team := result.team(slot)
		errors += team.player_total(&"attack_errors") + team.player_total(&"blocking_errors")
	check(errors >= faults.size() - 2, "they count as attack or blocking errors")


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
