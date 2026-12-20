extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3: off-system play. Attack types (spike, controlled spike, tip, tooling the block,
## recycling off the block) and the snick, a block touch that leaves the flight as it was
## but makes the blockers the last to touch it (decision 19).

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_play_shows_every_attack_type_and_snicks"]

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

func test_only_a_front_row_setter_dumps_a_tight_pass() -> void:
	var sim := _sim(304)
	var ctx := sim._create_rally_context()
	var engine := sim.rally_engine
	var data := ctx.team_with_ball_match_data
	var setter: AthleteData = RoleResolver.setter_for(data)
	setter.dump = 100.0
	var side: float = ctx.court_side_for(ctx.team_with_ball)
	var tight := CourtGeometry.to_world(Vector3(0.2, ctx.rules.net_height + 0.1, -1.0), side)
	var off_net := CourtGeometry.to_world(Vector3(2.5, ctx.rules.net_height + 0.1, -1.0), side)
	var saved_position := setter.rotation_position
	setter.rotation_position = 2
	var dumps := 0
	for _i in range(200):
		if RallySetPlanner.setter_dumps(engine, ctx, setter, tight):
			dumps += 1
		check_false(RallySetPlanner.setter_dumps(engine, ctx, setter, off_net), "never off a pass 2.5 m from the net")
	check(dumps > 0, "a front-row setter with a good dump rating dumps a ball on the net sometimes (%d/200)" % dumps)
	check(dumps < 200, "but not every time")
	setter.rotation_position = 1
	for _i in range(50):
		check_false(RallySetPlanner.setter_dumps(engine, ctx, setter, tight), "never from the back row")
	setter.rotation_position = saved_position
	var hitter: AthleteData = null
	for athlete in data.court_players:
		if athlete != setter and not bool(RoleResolver.behaviours_for(data, athlete).get("can_dump", false)):
			hitter = athlete
	hitter.rotation_position = 3
	for _i in range(50):
		check_false(RallySetPlanner.setter_dumps(engine, ctx, hitter, tight), "only a role that may dump")

## Dumps are about 2 % of attacks, so a match can go without one: up to three are played.
func test_seeded_dumps_are_the_setters_attacks() -> void:
	var dumps := 0
	for seed_value in [302, 303, 304]:
		var sim := _match() if seed_value == 302 else _play(_sim(seed_value))
		for event in sim.timeline.of_type("spike"):
			if bool(event.details.get("dump", false)):
				dumps += 1
				check_eq(str(event.details.get("attack_type", "")), AttackAttempt.TYPE_TIP, "a dump is a tip")
		if dumps > 0:
			break
	check(dumps > 0, "setters dump in seeded matches (%d)" % dumps)

func test_an_attackable_overpass_is_attacked_on_the_attackers_side() -> void:
	var sim := _sim(305)
	var ctx := sim._create_rally_context()
	var passers: TeamData = ctx.team_with_ball
	var passer_side: float = ctx.court_side_for(passers)
	var origin := CourtGeometry.to_world(Vector3(2.0, 1.0, 0.5), passer_side)
	var over_net := Vector3(0.0, 3.1, 0.5)
	var target := CourtGeometry.to_world(Vector3(-4.0, 0.0, 0.5), passer_side)
	var velocity := BallFlight.velocity_through(origin, over_net, target, 1.0)
	check(velocity != Vector3.ZERO, "a flight over the net")
	sim.rally_engine._swap_team_with_ball(ctx)
	for athlete in ctx.team_with_ball_match_data.court_players:
		athlete.spike_height = 3.6
		athlete.game_read = 1.0
	ctx.incoming_flight = {"origin": origin, "velocity": velocity, "gravity_scale": 1.0, "now": 0.0,
		"read_time": 0.0, "source": "free_ball", "readability": 1.0, "sender": null, "sender_team": passers}
	# M15: attacked only by someone who can get up for it from where they are.
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	var near_net := CourtGeometry.to_world(Vector3(-0.8, 0.0, 0.5), passer_side)
	for athlete in ctx.team_with_ball_match_data.court_players:
		var front: bool = CourtCoordinateSystem.is_front_court(int(athlete.rotation_position))
		PlayerMovementPlanner.place_at_contact(ctx, athlete, near_net if front else near_net + Vector3(signf(near_net.x) * 5.0, 0.0, 0.0))
	sim.rally_engine._plan_overpass_attack(ctx)
	check_eq(ctx.next_phase, SimEnums.Phase.Attack, "the overpass is attacked")
	var attacker: AthleteData = ctx.chosen_set_option.get("attacker")
	check(attacker != null and CourtCoordinateSystem.is_front_court(int(attacker.rotation_position)), "by a front-row player")
	var contact: Vector3 = ctx.chosen_set_option["contact_position"]
	check(ctx.court_side_for(ctx.team_with_ball) * contact.x > 0.0, "on their own side of the net")
	sim.rally_engine._resolve_attack(ctx)
	var attack: AttemptOutcome = ctx.event_log.events.back()
	check(bool(attack.metadata.get("overpass_attack", false)) or str(attack.metadata.get("action", "")) == "fault",
		"recorded as an overpass attack (or a fault at the net)")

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
