extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3c: receivers decide between them who takes a serve. A serve in the seam can be
## called, sorted out by talking, collided on or left by both.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_rallies_record_each_call"]

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const TRIALS := 2000

# --- the call model ---

func test_a_serve_well_inside_one_area_needs_no_call() -> void:
	var near := _receiver(0.5)
	var far := _receiver(0.5)
	var rng := _rng(1)
	var state_before := rng.state
	var call := ReceiverCall.resolve([_c(far, 3.0), _c(near, 0.5)], rng)
	check_eq(call["taker"], near, "the nearer receiver")
	check_eq(call["call"], ReceiverCall.CLEAN, "no call needed")
	check_eq(rng.state, state_before, "no roll when nothing is contested")
	check_eq(ReceiverCall.resolve([_c(near, 2.0)], rng)["taker"], near, "a single receiver takes it")

func test_poor_readers_who_dont_talk_collide_and_leave_it() -> void:
	var counts := _seam_counts(0.15, 0.0, 0.0)
	check(counts[ReceiverCall.COLLISION] > 0, "some collisions: %s" % str(counts))
	check(counts[ReceiverCall.BOTH_LEAVE] > 0, "some balls left by both: %s" % str(counts))
	check(counts[ReceiverCall.CALLED] > counts[ReceiverCall.COLLISION], "most are still called: %s" % str(counts))

func test_reading_and_communication_reduce_mix_ups() -> void:
	var poor := _seam_counts(0.15, 0.0, 0.0)
	var good := _seam_counts(1.0, 1.0, 1.0)
	var poor_mixups: int = poor[ReceiverCall.COLLISION] + poor[ReceiverCall.BOTH_LEAVE]
	var good_mixups: int = good[ReceiverCall.COLLISION] + good[ReceiverCall.BOTH_LEAVE]
	check(good_mixups < poor_mixups, "good readers who talk mix up less: %d vs %d" % [good_mixups, poor_mixups])
	check(ReceiverCall.sort_chance(1.0, 1.0) > ReceiverCall.sort_chance(0.0, 0.0), "talking sorts more clashes out")
	check(ReceiverCall.sort_chance(1.0, 1.0) < 1.0, "never certain")
	check(ReceiverCall.sort_chance(1.0, 0.0) > ReceiverCall.sort_chance(0.0, 0.0), "communication helps")
	check(ReceiverCall.sort_chance(0.0, 1.0) > ReceiverCall.sort_chance(0.0, 0.0), "familiarity helps")

func test_a_collision_makes_the_pass_harder_and_one_of_them_plays_it() -> void:
	var a := _receiver(0.15)
	var b := _receiver(0.15)
	var rng := _rng(7)
	for _i in range(TRIALS):
		var call := ReceiverCall.resolve([_c(a, 1.0), _c(b, 1.1)], rng, 0.0, 0.0)
		if call["call"] == ReceiverCall.COLLISION:
			check(call["taker"] == a or call["taker"] == b, "one of the two plays it")
			check(float(call["extra_difficulty"]) > 0.0, "and it is harder")
			return
	fail("expected a collision in %d trials" % TRIALS)

# --- built on the role resolver's receivers ---

func test_candidates_come_from_the_resolved_receivers() -> void:
	var match_data := F.match_data(F.team())
	var strategy: TeamStrategy = match_data.strategy if match_data.strategy != null else match_data.team.team_strategy
	var allowed := match_data.get_serve_receive_candidates()
	var ball := CourtGeometry.to_world(Vector3(6.0, 0.9, 0.0), 1.0)
	var candidates: Array = strategy.receive_strategy.receiver_candidates_for_ball(match_data, ball, 1.0)
	check(not candidates.is_empty(), "someone may take it")
	for candidate in candidates:
		check(allowed.has(candidate["athlete"]), "only resolved receivers: %s" % candidate["athlete"].last_name)
	var nearest: Dictionary = candidates[0]
	for candidate in candidates:
		if float(candidate["distance"]) < float(nearest["distance"]):
			nearest = candidate
	check_eq(strategy.choose_passer_for_ball(match_data, ball, 1.0), nearest["athlete"], "the default passer is the nearest of them")

# --- seeded rallies ---

func test_seeded_rallies_record_each_call() -> void:
	var rng := _rng(17)
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, 18)
	var calls := {}
	var bad_points := 0
	for _i in range(100):
		if sim.match_over:
			break
		var point: Dictionary = sim.play_point()
		# Who served this rally: read after play_point, since a set break inside it can
		# change the first server.
		var rally_starts: Array = sim.timeline.of_type("rally_start")
		var serving_name: String = (team_a if str(rally_starts.back().team) == "a" else team_b).team_name
		var events: Array = point["replay"].get("events", [])
		for event in events:
			var call := str(event.get("metadata", {}).get("receive_call", ""))
			if call.is_empty():
				continue
			calls[call] = int(calls.get(call, 0)) + 1
			# A serve both receivers left: it lands, in for the server or out for the receivers.
			if call == ReceiverCall.BOTH_LEAVE:
				var landed_in: bool = str(event.get("result", "")) == "in"
				var winner := str(point.get("point_winner_name", ""))
				if (winner == serving_name) != landed_in:
					bad_points += 1
	check(calls.has(ReceiverCall.CLEAN), "clean receptions: %s" % str(calls))
	check(calls.has(ReceiverCall.CALLED) or calls.has(ReceiverCall.SORTED), "seam serves get called: %s" % str(calls))
	check_eq(bad_points, 0, "a left serve scores by where it lands")

# --- helpers ---

func _seam_counts(game_read: float, communication: float, familiarity: float) -> Dictionary:
	var counts := {ReceiverCall.CALLED: 0, ReceiverCall.SORTED: 0, ReceiverCall.COLLISION: 0, ReceiverCall.BOTH_LEAVE: 0, ReceiverCall.CLEAN: 0}
	var a := _receiver(game_read)
	var b := _receiver(game_read)
	var rng := _rng(3)
	for _i in range(TRIALS):
		var call := ReceiverCall.resolve([_c(a, 1.5), _c(b, 1.7)], rng, communication, familiarity)
		counts[call["call"]] += 1
	return counts

func _receiver(game_read: float) -> AthleteData:
	var athlete := AthleteData.new()
	athlete.game_read = game_read
	return athlete

func _c(athlete: AthleteData, distance: float) -> Dictionary:
	return {"athlete": athlete, "distance": distance}

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
