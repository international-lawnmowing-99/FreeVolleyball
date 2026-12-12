extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false): these tests read scores,
# rolls, commands and timeline events, never per-touch player snapshots.

## A3b: injuries during a match. A roll per athlete on court per point on the match's own
## generator, more of the risk on net landings and dives with the total unchanged, a serious
## one stopping the rally (replayed, 17.1.1) and the player leaving through M7d's chain.

const SLOW_TESTS := ["test_the_total_rate_holds"]
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, AthleteGenerator.DEFAULT_SQUAD_SIZE)
	return team

func _sim(seed_value: int, rules: RulesProfile = null) -> MatchSimulation:
	var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value, null, rules)
	sim.record_detail = false
	return sim

func _fingerprint(sim: MatchSimulation) -> String:
	var parts: Array = [sim.rally_number, sim.timeline.size()]
	for set_score in sim.score.previous_set_scores:
		parts.append("%d-%d" % [int(set_score[sim.team_a]), int(set_score[sim.team_b])])
	for event in sim.timeline.events:
		parts.append("%s|%s|%s|%d" % [event.type, event.team, event.actor, event.rally])
	return str(parts).md5_text()

func _court_non_libero(data: TeamMatchData) -> AthleteData:
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			return athlete
	return null

## Makes `athlete` (the match's copy) certain to be hurt on the next roll, badly.
func _doom(athlete: AthleteData) -> void:
	athlete.brittleness = 1.0e9

func test_no_injury_means_the_same_match() -> void:
	var rules := MatchFixtures.short_rules()
	var played := _sim(41, rules)
	played.play_match()
	check(played.injuries.is_empty(), "seed 41's short match has no injury")
	check(played.injury_rolls > 100, "but every athlete on court rolled every point")
	var none := _sim(41, rules)
	none.injury_scale = 0.0
	none.play_match()
	check_eq(_fingerprint(played), _fingerprint(none), "the same match as with injuries off")
	# An injury late in the match leaves everything before it as it was.
	var hurt := _sim(41, rules)
	while hurt.rally_number < 20:
		hurt.play_point()
	var before := hurt.timeline.size()
	var other := _sim(41, rules)
	while other.rally_number < 20:
		other.play_point()
	check_eq(_fingerprint(hurt), _fingerprint(other), "the same up to rally 20")
	_doom(_court_non_libero(hurt.team_a_match_data))
	hurt.play_point()
	check_eq(hurt.injuries.size(), 1, "then one injury")
	check(hurt.timeline.size() > before, "recorded in the timeline")

func test_net_landings_are_riskier() -> void:
	check(MatchInjuries.weight(1, 0) > 2.0 * MatchInjuries.weight(0, 0), "a point with a net landing carries more than twice a quiet one's")
	check(MatchInjuries.weight(0, 1) > 2.0 * MatchInjuries.weight(0, 0), "and one with a dive")
	check(absf(MatchInjuries.REST_SHARE + MatchInjuries.NET_SHARE + MatchInjuries.DIVE_SHARE - 1.0) <= 1e-9, "the shares add up")
	check_eq(MatchInjuries.during(1, 0, 0.0), MatchInjuries.DURING_NET, "drawn by its share: the net first")
	check_eq(MatchInjuries.during(0, 0, 0.5), MatchInjuries.DURING_PLAY, "a quiet point's injury is in play")
	# Counted from a real match: blockers and hitters at the net land there, defenders dive.
	var sim := _sim(42, MatchFixtures.short_rules())
	sim.play_match()
	check(sim.injury_net_landings > 0 and sim.injury_dives > 0, "net landings and dives are counted")
	var mean_weight := MatchInjuries.REST_SHARE \
		+ MatchInjuries.NET_SHARE * float(sim.injury_net_landings) / sim.injury_rolls / MatchInjuries.MEAN_NET_LANDINGS \
		+ MatchInjuries.DIVE_SHARE * float(sim.injury_dives) / sim.injury_rolls / MatchInjuries.MEAN_DIVES
	check(absf(mean_weight - 1.0) < 0.25, "an average point keeps about the model's chance (%.2f)" % mean_weight)

## The done-when's measure: injuries per 1,000 player hours on court in seeded matches, for
## athletes of average brittleness, from the chances rolled (an injury is too rare to count
## in a test's few matches; the actual ones are reported too).
func test_the_total_rate_holds() -> void:
	var chance := 0.0
	var rolls := 0
	var net := 0
	var dives := 0
	var count := 0
	for i in range(12):
		var sim := _sim(500 + i)
		for slot in ["a", "b"]:
			var data := sim.match_data_for_slot(slot)
			for athlete in data.court_players + data.bench_players:
				athlete.brittleness = InjuryModel.AVERAGE
		sim.play_match()
		chance += sim.injury_chance_total
		rolls += sim.injury_rolls
		net += sim.injury_net_landings
		dives += sim.injury_dives
		count += sim.injuries.size()
	var hours := rolls * MatchInjuries.SECONDS_PER_POINT / 3600.0
	var rate := chance / hours * 1000.0
	print("    A3b: %.2f injuries per 1,000 player hours (%d rolls, %.0f h, %d injuries), net landings %.3f and dives %.3f a point"
		% [rate, rolls, hours, count, float(net) / rolls, float(dives) / rolls])
	check(rate >= 3.6 and rate <= 5.4, "within 20 %% of the model's 4.5 (%.2f)" % rate)
	check(absf(float(net) / rolls - MatchInjuries.MEAN_NET_LANDINGS) <= 0.15 * MatchInjuries.MEAN_NET_LANDINGS, "the net landings' mean holds")
	check(absf(float(dives) / rolls - MatchInjuries.MEAN_DIVES) <= 0.15 * MatchInjuries.MEAN_DIVES, "the dives' mean holds")

func test_the_rally_is_replayed() -> void:
	var sim := _sim(43)
	sim.play_point()
	var data := sim.team_a_match_data
	var hurt := _court_non_libero(data)
	var key := MatchStatsRecorder.athlete_key(hurt)
	_doom(hurt)
	var rallies := sim.rally_number
	var counted := sim.build_match_result().total_rallies
	sim.play_point()
	check_eq(sim.injuries.size(), 1, "one injury")
	var injury: Dictionary = sim.injuries[0]
	check_eq(str(injury["athlete"]), key, "his")
	check(bool(injury["serious"]) and int(injury["days"]) >= MatchInjuries.SERIOUS_DAYS, "a serious one")
	check_eq(sim.rally_number, rallies + 1, "the stopped rally doesn't count: one rally was played")
	check_eq(sim.build_match_result().total_rallies, counted + 1, "and one in the box score")
	check_false(data.court_players.has(hurt), "he is off")
	check(not data.is_available(hurt), "for the match")
	var types: Array = []
	for event in sim.timeline.events:
		if event.type in ["injury", "forced_removal"]:
			types.append(event.type)
			if event.type == "injury":
				check(bool(event.details.get("replayed", false)), "the timeline says the rally is played again")
				check_eq(event.rally, rallies + 1, "before the rally it stopped")
				check(TimelineTextPrinter.new().describe(event).contains("INJURY"), "and prints it")
	check_eq(types, ["injury", "forced_removal"], "an injury, then the removal")
	var removal: Dictionary = sim.command_queue.events.filter(func(e): return str(e.get("type", "")) == "forced_removal")[0]
	check_eq(str(removal.get("outcome", "")), "substitution", "a legal substitution first")

func test_a_knock_is_played_through() -> void:
	var knocks := 0
	for seed_value in range(44, 54):
		var sim := _sim(seed_value)
		sim.play_point()
		var data := sim.team_b_match_data
		var hurt := _court_non_libero(data)
		var key := MatchStatsRecorder.athlete_key(hurt)
		# Brittle enough to be hurt every few points on court, the injury's depth spread as usual.
		hurt.brittleness = 50.0 / (InjuryModel.BASE_PER_POINT * 2.0)
		for _point in range(60):
			var rallies := sim.rally_number
			sim.play_point()
			for injury in sim.last_point_injuries:
				if str(injury["athlete"]) != key or bool(injury["serious"]):
					continue
				knocks += 1
				check(data.is_available(hurt) and data.out_for_match.is_empty(), "a knock of a day or two is played through")
				check_eq(sim.rally_number, rallies + 1, "and the rally stands")
			if not data.is_available(hurt) or sim.match_over:
				break
	check(knocks > 0, "knocked at least once (%d)" % knocks)

func test_the_chain_ends_in_an_incomplete_team() -> void:
	var sim := _sim(45)
	sim.play_point()
	var data := sim.team_a_match_data
	sim.command_queue.ledger("a").substitutions_used = 6
	for athlete in data.bench_players:
		if not data.is_libero(athlete):
			data.out_for_match[MatchStatsRecorder.athlete_key(athlete)] = "test"
	var hurt := _court_non_libero(data)
	_doom(hurt)
	sim.play_point()
	var outcome := ""
	for event in sim.command_queue.events:
		if str(event.get("type", "")) == "forced_removal":
			outcome = str(event.get("outcome", ""))
	check_eq(outcome, "incomplete_match", "no substitute and no recovery from a serious injury: five left")
	check(sim.match_over, "the match is over")
	check_eq(sim.build_match_result().winner_slot, "b", "the opponents win it")
	check_false(data.recovery_used.has(MatchStatsRecorder.athlete_key(hurt)), "no three minutes for him")
