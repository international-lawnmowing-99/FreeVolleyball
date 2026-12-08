extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P6: temperament and sanctions (rules 16 and 21). The scale, each sanction forced in a
## match with its point, removal and record, delays from rejected requests, and how rarely
## seeded matches see any of it.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_matches_see_sanctions_rarely"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_the_scale() -> void:
	var record := {}
	check_eq(Sanctions.sanction_for(Sanctions.MINOR, "p1", record), Sanctions.VERBAL_WARNING, "first minor misconduct")
	check_eq(Sanctions.sanction_for(Sanctions.MINOR, "p2", record), Sanctions.MISCONDUCT_WARNING, "any later one: yellow")
	check_eq(Sanctions.sanction_for(Sanctions.RUDE, "p1", record), Sanctions.PENALTY, "rude conduct: penalty")
	check_eq(Sanctions.sanction_for(Sanctions.RUDE, "p1", record), Sanctions.EXPULSION, "again by the same member: expulsion")
	check_eq(Sanctions.sanction_for(Sanctions.RUDE, "p2", record), Sanctions.PENALTY, "another member starts over")
	check_eq(Sanctions.sanction_for(Sanctions.OFFENSIVE, "p3", record), Sanctions.EXPULSION, "offensive conduct: expulsion")
	check_eq(Sanctions.sanction_for(Sanctions.OFFENSIVE, "p3", record), Sanctions.DISQUALIFICATION, "again: disqualification")
	check_eq(Sanctions.sanction_for(Sanctions.AGGRESSION, "p4", record), Sanctions.DISQUALIFICATION, "aggression: disqualification")
	check_eq(Sanctions.sanction_for(Sanctions.DELAY, "", record), Sanctions.DELAY_WARNING, "first delay: warning")
	check_eq(Sanctions.sanction_for(Sanctions.DELAY, "", record), Sanctions.DELAY_PENALTY, "later delays: penalty")
	check(Sanctions.costs_a_point(Sanctions.PENALTY) and Sanctions.costs_a_point(Sanctions.DELAY_PENALTY), "penalties cost a point")
	check_false(Sanctions.costs_a_point(Sanctions.MISCONDUCT_WARNING), "warnings don't")

func test_outbursts_follow_temperament_pressure_and_runs() -> void:
	var calm := Sanctions.outburst_chance(0.2, 0.0, 0)
	var hot := Sanctions.outburst_chance(0.9, 0.0, 0)
	check(hot > 20.0 * calm, "a hot head blows up far more often")
	check(Sanctions.outburst_chance(0.5, 1.0, 0) > Sanctions.outburst_chance(0.5, 0.0, 0), "under pressure")
	check(Sanctions.outburst_chance(0.5, 0.0, 5) > Sanctions.outburst_chance(0.5, 0.0, 0), "during a run against")
	check(Sanctions.outburst_chance(0.5, 0.0, 0) < 0.001, "rare at an even temper")

## The GDD's "stuffed repeatedly" trigger: kill blocks a hitter has just run into.
func test_being_stuffed_repeatedly_raises_the_temper() -> void:
	var calm := Sanctions.outburst_chance(0.7, 0.2, 0)
	check_eq(Sanctions.outburst_chance(0.7, 0.2, 0, 1), calm, "one stuff is part of the game")
	check(Sanctions.outburst_chance(0.7, 0.2, 0, 3) > calm * 2.0, "three in a short spell are not")
	check_eq(Sanctions.outburst_chance(0.7, 0.2, 0, 10), Sanctions.outburst_chance(0.7, 0.2, 0, 1 + Sanctions.STUFF_CAP), "capped")

func test_a_match_counts_who_was_stuffed() -> void:
	var sim := _sim(77)
	sim.record_detail = false
	for _i in range(60):
		sim.play_point()
	var blocks := sim.build_match_result().team_a.player_total(&"attacks_blocked") + sim.build_match_result().team_b.player_total(&"attacks_blocked")
	var counted := 0
	for key in sim.stuffed_rallies:
		counted += (sim.stuffed_rallies[key] as Array).size()
	check_eq(counted, blocks, "every stuffed attack is remembered against its hitter")


func test_a_penalty_is_a_point_and_service_to_the_opponents() -> void:
	var sim := _sim(501)
	sim.play_point()
	var receiving := MatchSimulation.other_slot(sim.slot_for_team(sim.serving_team))
	var member := _court_key(sim, receiving)
	var before := sim.points_for_slot(MatchSimulation.other_slot(receiving))
	var event := sim.impose_sanction(receiving, member, Sanctions.RUDE, "test")
	check_eq(event["sanction"], Sanctions.PENALTY, "rude conduct is a penalty")
	check_eq(sim.points_for_slot(MatchSimulation.other_slot(receiving)), before + 1, "the opponents get a point")
	check_eq(sim.slot_for_team(sim.serving_team), MatchSimulation.other_slot(receiving), "and the service")
	var points := sim.timeline.of_type("point")
	check_eq(str(points.back().cause), "penalty", "the point is on the timeline")
	sim.timeline_recorder.record_decisions(sim, [event])
	check(sim.timeline.of_type("sanction").size() >= 1, "so is the sanction")
	var result := sim.build_match_result()
	check_eq(result.team(receiving).sanction_penalties, 1, "box score line")
	for slot in ["a", "b"]:
		var team := result.team(slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
			+ team.points_from_opponent_errors + team.points_from_penalties + team.points_unattributed, team.points_won, "%s: the box score adds up" % slot)

func test_expulsion_and_disqualification_remove_the_player() -> void:
	var sim := _sim(502)
	sim.play_point()
	var member := _court_key(sim, "a")
	var event := sim.impose_sanction("a", member, Sanctions.OFFENSIVE, "test")
	check_eq(event["sanction"], Sanctions.EXPULSION, "offensive conduct is an expulsion")
	var data := sim.match_data_for_slot("a")
	check(data.out_for_set.has(member), "out for the set")
	check_false(data.court_players.has(data.find_athlete(member)), "and off the court")
	check_eq(sim.build_match_result().team("a").expulsions, 1, "box score line")
	sim.impose_sanction("a", member, Sanctions.OFFENSIVE, "test")
	check(data.out_for_match.has(member), "a second offence disqualifies: out for the match")
	check_false(data.out_for_set.has(member), "no longer only for the set")

func test_aggression_disqualifies_at_once() -> void:
	var sim := _sim(503)
	sim.play_point()
	var member := _court_key(sim, "b")
	sim.impose_sanction("b", member, Sanctions.AGGRESSION, "test")
	check(sim.match_data_for_slot("b").out_for_match.has(member), "disqualified for the match")
	var removals := sim.match_events().filter(func(e: Dictionary) -> bool: return e.get("type") == "forced_removal")
	check_eq(removals.size(), 1, "through the removal chain")
	check_eq(str(removals[0].get("removal", "")), Sanctions.DISQUALIFICATION, "for disqualification")

## Bench players can lose their temper too; an expelled one just leaves the bench.
func test_bench_players_can_be_sanctioned() -> void:
	var sim := _sim(507)
	sim.sanction_scale = 3000.0
	var calm := {}
	for athlete in sim.team_a_match_data.court_players + sim.team_b_match_data.court_players:
		athlete.temperament = 0.0
		calm[MatchStatsRecorder.athlete_key(athlete)] = true
	sim.team_a_match_data.strategy.coach_temperament = 0.0
	sim.team_b_match_data.strategy.coach_temperament = 0.0
	for _i in range(6):
		sim.play_point()
	var benched := sim.match_events().filter(func(e: Dictionary) -> bool:
		return e.get("type") == "sanction" and e.get("reason") == "bench temper")
	check(not benched.is_empty(), "a bench player was sanctioned")
	check(sim.match_events().filter(func(e: Dictionary) -> bool:
		return e.get("type") == "sanction" and calm.has(str(e.get("member", "")))).is_empty(), "the calm starters kept theirs")
	var expelled := benched.filter(func(e: Dictionary) -> bool: return e["sanction"] in [Sanctions.EXPULSION, Sanctions.DISQUALIFICATION])
	for event in expelled:
		var data := sim.match_data_for_slot(str(event["team"]))
		check_false(data.is_available(data.find_athlete(str(event["member"]))), "an expelled bench player can't come on")

func test_a_rejected_substitution_is_a_delay() -> void:
	var sim := _sim(504)
	sim.play_point()
	var illegal := MatchCommand.substitution("a", "nobody", "nobody-else")
	sim._on_rejected_request("a", illegal)
	var sanctions := sim.match_events().filter(func(e: Dictionary) -> bool: return e.get("type") == "sanction")
	check_eq(str(sanctions.back()["sanction"]), Sanctions.DELAY_WARNING, "the first delay is a warning")
	var before := sim.points_for_slot("b")
	sim._on_rejected_request("a", illegal)
	check_eq(sim.points_for_slot("b"), before + 1, "the next is a delay penalty")
	var timeout := MatchCommand.timeout("b")
	sim._on_rejected_request("b", timeout)
	check_eq(sim.match_events().filter(func(e: Dictionary) -> bool: return e.get("type") == "sanction" and e.get("team") == "b").size(), 0,
		"a first improper request is let go")

func test_forced_outbursts_keep_the_match_whole_and_seeded() -> void:
	var first := _forced_match(505)
	var second := _forced_match(505)
	check(first.match_over, "the match finishes")
	var sanctions := first.timeline.of_type("sanction")
	check(sanctions.size() >= 5, "plenty of sanctions when forced (%d)" % sanctions.size())
	check_eq(first.timeline.content_hash(), second.timeline.content_hash(), "the same seed gives the same match")
	var result := first.build_match_result()
	for slot in ["a", "b"]:
		var team := result.team(slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
			+ team.points_from_opponent_errors + team.points_from_penalties + team.points_unattributed, team.points_won, "%s: the box score adds up" % slot)

func test_seeded_matches_see_sanctions_rarely() -> void:
	var total := 0
	var costly := 0
	for seed_value in range(510, 520):
		var sim := _sim(seed_value)
		sim.record_detail = false
		while not sim.match_over:
			sim.play_point()
		for event in sim.timeline.of_type("sanction"):
			total += 1
			if not str(event.details.get("sanction", "")).ends_with("warning"):
				costly += 1
	check(total <= 10, "at most about one sanction a match over ten short matches (%d)" % total)
	check(costly <= 4, "penalties or worse are rarer still (%d)" % costly)

func _forced_match(seed_value: int) -> MatchSimulation:
	var sim := _sim(seed_value)
	sim.record_detail = false
	sim.sanction_scale = 300.0
	var rallies := 0
	while not sim.match_over and rallies < 300:
		sim.play_point()
		rallies += 1
	return sim

func _court_key(sim: MatchSimulation, slot: String) -> String:
	var data := sim.match_data_for_slot(slot)
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			return MatchStatsRecorder.athlete_key(athlete)
	return ""

func _sim(seed_value: int) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value, null, MatchFixtures.short_rules(2, 11, 7))

func test_a_coach_can_be_sanctioned_too() -> void:
	var sim := _sim(506)
	sim.play_point()
	var before := sim.points_for_slot("b")
	var event := sim.impose_sanction("a", MatchSimulation.COACH_MEMBER, Sanctions.RUDE, "coach temper")
	check_eq(event["sanction"], Sanctions.PENALTY, "a penalty")
	check_eq(sim.points_for_slot("b"), before + 1, "the point goes to the opponents")
	sim.impose_sanction("a", MatchSimulation.COACH_MEMBER, Sanctions.RUDE, "coach temper")
	check(sim.match_events().filter(func(e: Dictionary) -> bool: return e.get("type") == "forced_removal").is_empty(),
		"an expelled coach takes no player off")
	var hot := _sim(507)
	hot.record_detail = false
	hot.team_a_match_data.team.team_strategy.coach_temperament = 1.0
	# Calm players, so their penalties can't end the match before the coach erupts.
	for slot in ["a", "b"]:
		for athlete in hot.match_data_for_slot(slot).court_players + hot.match_data_for_slot(slot).bench_players:
			athlete.temperament = 0.0
		hot.match_data_for_slot(slot).team.team_strategy.coach_temperament = 1.0 if slot == "a" else 0.0
	hot.sanction_scale = 50.0
	var coach_sanctioned := func() -> bool:
		return hot.match_events().any(func(e: Dictionary) -> bool: return e.get("type") == "sanction" and e.get("member") == MatchSimulation.COACH_MEMBER)
	# Seed-independent: play on until it happens or the match ends.
	while not hot.match_over and not coach_sanctioned.call():
		hot.play_point()
	check(coach_sanctioned.call(), "a hot-headed coach blows up when forced")
