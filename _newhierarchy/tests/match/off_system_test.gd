extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3: off-system play. Attack types (spike, controlled spike, tip, tooling the block,
## recycling off the block) and the snick, a block touch that leaves the flight as it was
## but makes the blockers the last to touch it (decision 19).

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _played: MatchSimulation

func test_tooling_aims_through_the_outside_hand() -> void:
	# Defending frame: the contact is across the net (negative x).
	var contact := Vector3(-0.6, 3.3, 2.6)
	var blocker := {"z": 2.4, "reach": 3.3}
	var spot: Vector3 = AttackAttempt._tool_spot(contact, [blocker])
	check(spot.z > blocker["z"], "aimed off the outside (sideline) edge, not inside")
	var share: float = (AttackAttempt.BLOCK_PLANE_DEPTH - contact.x) / (spot.x - contact.x)
	var z_at_block: float = lerpf(contact.z, spot.z, share)
	check(absf(z_at_block - float(blocker["z"])) <= AttackAttempt.BLOCK_HALF_WIDTH, "the line passes through the hands")
	check_false(BallFlight.lands_in(spot), "and is aimed out (%s)" % str(spot))
	var mirrored: Vector3 = AttackAttempt._tool_spot(Vector3(-0.6, 3.3, -2.6), [{"z": -2.4, "reach": 3.3}])
	check(is_equal_approx(mirrored.z, -spot.z), "the other wing mirrors it")

func test_a_snicked_ball_landing_out_is_the_attackers_point() -> void:
	var sim := _sim(301)
	var ctx := sim._create_rally_context()
	var attackers: TeamData = ctx.team_with_ball
	var blockers: TeamData = ctx.team_without_ball
	var blocker: AthleteData = ctx.team_without_ball_match_data.court_players[2]
	# The defence now has the ball: a hard ball going well out off the blocker's fingers.
	sim.rally_engine._swap_team_with_ball(ctx)
	var side: float = ctx.court_side_for(blockers)
	var origin := CourtGeometry.to_world(Vector3(0.25, 2.9, 3.0), side)
	var velocity := CourtGeometry.direction_to_world(Vector3(14.0, -2.0, 4.0), side)
	ctx.incoming_flight = {"origin": origin, "velocity": velocity, "gravity_scale": 1.0, "now": 0.0,
		"read_time": 0.5, "source": "attack", "readability": PassAttempt.READABILITY["attack"],
		"sender": blocker, "sender_team": blockers, "snick": true}
	ctx.ball_position = origin
	var leaves := 0
	var reader := AthleteData.new()
	reader.game_read = 1.0
	for _i in range(20):
		if sim.rally_engine._leaves_ball(ctx, reader):
			leaves += 1
	check(leaves >= 18, "the defence doesn't see the touch and leaves a ball going well out (%d/20)" % leaves)
	ctx.incoming_flight["snick"] = false
	check_false(sim.rally_engine._leaves_ball(ctx, reader), "a touch they saw they never leave")
	ctx.incoming_flight["snick"] = true
	sim.rally_engine._ball_lands(ctx)
	var landing: AttemptOutcome = ctx.event_log.events.back()
	check_eq(landing.metadata["result"], AttemptResults.LANDING_OUT, "it lands out")
	check(ctx.point_winner == attackers, "off the block, out is the attackers' point")

func test_seeded_play_shows_every_attack_type_and_snicks() -> void:
	var sim := _match()
	var types := {}
	var spikes := 0
	var events: Array = sim.timeline.of_type("spike")
	# Recycling is rare (about one attack in sixty), so two matches.
	events.append_array(_play(_sim(303)).timeline.of_type("spike"))
	for event in events:
		spikes += 1
		var attack_type := str(event.details.get("attack_type", ""))
		types[attack_type] = int(types.get(attack_type, 0)) + 1
	for attack_type in AttackAttempt.TYPES:
		check(types.has(attack_type), "%s appears in seeded play (%s)" % [attack_type, str(types)])
	check(float(types.get(AttackAttempt.TYPE_SPIKE, 0)) > 0.55 * spikes, "most attacks are still hard spikes (%s)" % str(types))
	var snicks := 0
	for event in sim.timeline.of_type("block"):
		if str(event.cause) == AttemptResults.BLOCK_SNICK or str(event.details.get("block_result", "")) == AttemptResults.BLOCK_SNICK:
			snicks += 1
	check(snicks > 0, "blocks are sometimes snicked (%d)" % snicks)

func test_box_score_matches_the_score_with_the_new_attacks() -> void:
	var sim := _match()
	var result := sim.build_match_result()
	for slot in ["a", "b"]:
		var team := result.team(slot)
		check(team.points_unattributed * 20 <= team.points_won, "%s: almost every point is attributed" % slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
			+ team.points_from_opponent_errors + team.points_unattributed, team.points_won, "%s: the box score adds up" % slot)

func _match() -> MatchSimulation:
	if _played != null:
		return _played
	_played = _play(_sim(302))
	return _played

func _play(sim: MatchSimulation) -> MatchSimulation:
	sim.record_detail = false
	var rallies := 0
	while not sim.match_over and rallies < 400:
		sim.play_point()
		rallies += 1
	return sim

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
