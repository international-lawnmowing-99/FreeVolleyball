extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## F8: the RulesProfile. Every number the rulebook fixes comes from the match's profile:
## net height by gender, the match format, per-set limits and the squad size.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]


func test_default_profile_is_fivb_men() -> void:
	var rules := RulesProfile.new()
	check_eq(rules.net_height, 2.43, "men's net")
	check_eq([rules.sets_to_win, rules.points_per_set, rules.points_deciding_set, rules.lead_needed], [3, 25, 15, 2],
		"best of five to 25, deciding set to 15, win by 2")
	check_eq([rules.substitutions_per_set, rules.timeouts_per_set, rules.max_squad_size], [6, 2, 12], "FIVB limits")
	check_eq(rules.deciding_set_number(), 5, "fifth set decides")
	check_eq(rules.validate(), "", "playable")

func test_women_play_under_a_lower_net() -> void:
	check_eq(RulesProfile.fivb_women().net_height, 2.24, "women's net")
	var world := SimulationWorldState.new()
	world.gender = RulesProfile.Gender.WOMEN
	check_eq(world.rules_for_competition().net_height, 2.24, "the world's gender picks the net")
	check_eq(world.rules_for_competition("fivb_senior_event").max_squad_size, 14, "senior events dress 14")

	var sim := MatchSimulation.new(_team("Alpha", 31), _team("Bravo", 131), 31, null, world.rules_for_competition())
	sim.record_detail = false
	check_eq(sim._create_rally_context().rules.net_height, 2.24, "the rally reads the match's net")

	# A serve aimed at the same clearance crosses lower over the women's net.
	var start := Vector3(-10.0, 3.0, 0.0)
	var target := Vector3(6.0, 0.0, 0.0)
	var men := ServeAttempt.intended_velocity(start, target, 30.0, 0.3, 1.0, 2.43)
	var women := ServeAttempt.intended_velocity(start, target, 30.0, 0.3, 1.0, 2.24)
	var men_crossing: Dictionary = BallFlight.net_crossing(start, men, 2.43)
	var women_crossing: Dictionary = BallFlight.net_crossing(start, women, 2.24)
	check(women_crossing["position"].y < men_crossing["position"].y, "lower crossing for the lower net")
	check(absf(float(women_crossing["clearance"]) - float(men_crossing["clearance"])) < 0.05,
		"the same clearance over each net")

	sim.play_match()
	check(sim.match_over, "a women's match plays to the end")

func test_world_gender_survives_a_save() -> void:
	var world := SimulationWorldState.new()
	world.gender = RulesProfile.Gender.WOMEN
	var loaded := SimulationWorldState.new()
	loaded.apply_save_data(world.create_save_data())
	check_eq(loaded.gender, RulesProfile.Gender.WOMEN, "gender restored")

func test_best_of_three_from_a_non_default_profile() -> void:
	var rules := _league_rules()
	var team_a := _team("Alpha", 7, 14)
	var team_b := _team("Bravo", 107, 14)
	var sim := MatchSimulation.new(team_a, team_b, 7, null, rules)
	sim.record_detail = false
	check_eq(sim.team_a_match_data.squad_size(), 14, "all fourteen dress")
	check_eq(sim.team_b_match_data.squad_size(), 14, "all fourteen dress")

	sim.play_point()
	check_eq(sim.command_queue.ledger("a").substitutions_left(), 9, "nine substitutions a set")
	check_eq(sim.command_queue.ledger("a").timeouts_left(), 1, "one timeout a set")

	var rallies := 0
	while not sim.match_over and rallies < 400:
		sim.play_point()
		rallies += 1
	check(sim.match_over, "the match finishes")
	var sets: Array = sim.score.previous_set_scores
	check(sets.size() >= 2 and sets.size() <= 3, "two or three sets, got %d" % sets.size())
	for i in range(sets.size()):
		var a_points: int = sets[i][team_a]
		var b_points: int = sets[i][team_b]
		var target: int = 11 if i == 2 else 21
		check(maxi(a_points, b_points) >= target, "set %d reaches %d" % [i + 1, target])
		check(absi(a_points - b_points) >= 2, "set %d won by two" % [i + 1])
		check(absi(a_points - b_points) == 2 or maxi(a_points, b_points) == target, "set %d stops when won" % [i + 1])
	var result := sim.build_match_result()
	check_eq(int(sim.score.sets_won[team_a if result.winner_slot == "a" else team_b]), 2, "the winner took two sets")

func test_default_profile_dresses_twelve_of_a_bigger_squad() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 9, 14), _team("Bravo", 109, 14), 9)
	sim.record_detail = false
	check_eq(sim.team_a_match_data.squad_size(), 12, "twelve on the score sheet")

func test_unlimited_substitutions_without_re_entry_rules() -> void:
	var rules := RulesProfile.new()
	rules.substitutions_per_set = RulesProfile.UNLIMITED
	rules.re_entry_rules = false
	var data := TeamMatchData.new(_team("Alpha", 5))
	var ledger := TeamSetLedger.new(1, data.court_players, rules)
	var liberos: Array[AthleteData] = []
	for i in range(10):
		var outgoing := data.court_players[i % 6]
		var incoming := data.bench_players[0]
		var problem := ledger.validate_substitution(data.court_players, data.bench_players, liberos, outgoing, incoming)
		check_eq(problem, "", "substitution %d allowed" % (i + 1))
		ledger.record_substitution(outgoing, incoming)
		data.substitute(outgoing, incoming)
	check(ledger.substitutions_left() > 0, "never runs out")

func test_deciding_set_follows_the_format() -> void:
	var rules := _league_rules()
	var state := RallyState.new()
	state.rules = rules
	state.team_a = TeamData.new()
	state.team_b = TeamData.new()
	state.team_a_initial_side = -1.0
	state.set_number = 2
	check_eq(state.court_side_for(state.team_a), 1.0, "ends change after set 1")
	state.set_number = 3
	state.team_a_fifth_set_side = -1.0
	state.team_a_points = 7
	check_eq(state.court_side_for(state.team_a), -1.0, "deciding set: own end before the switch")
	state.team_a_points = 8
	check_eq(state.court_side_for(state.team_a), 1.0, "deciding set: ends change at 8")

	var t := [TeamData.new(), TeamData.new()]
	var score := Score.new(t[0], t[1], rules)
	for _i in range(21):
		score.award_point(t[0])
	for _i in range(21):
		score.award_point(t[1])
	var last: Dictionary = {}
	for _i in range(11):
		last = score.award_point(t[1])
	check_eq([last["type"], last["winner"]], ["match_over", t[1]], "1-1, then 11-0 in the third wins")

func test_unplayable_profiles_are_rejected() -> void:
	var rules := RulesProfile.new()
	rules.sets_to_win = 0
	check(rules.validate() != "", "no sets to win")

## F8.1: smaller courts down to the minimum are playable; larger, tinier or with the
## attack line out of place are not.
func test_other_courts_are_accepted_in_range() -> void:
	for size in [[9.0, 4.5, 3.0], [8.0, 4.0, 3.0], [7.0, 3.5, 2.5], [7.5, 4.5, 2.0]]:
		var rules := _court_rules(size[0], size[1], size[2])
		check_eq(rules.validate(), "", "%s is playable" % str(size))
		check_eq([rules.court().half_length, rules.court().half_width, rules.court().attack_line], size, "the court is the profile's")
	for size in [[9.5, 4.5, 3.0], [9.0, 5.0, 3.0], [6.5, 4.5, 3.0], [9.0, 3.0, 3.0], [9.0, 4.5, 1.5], [9.0, 4.5, 3.5]]:
		check(_court_rules(size[0], size[1], size[2]).validate() != "", "%s is refused" % str(size))
	check(RulesProfile.new().court() == CourtGeometry.standard(), "the default profile plays on the shared standard court")
	check(CourtGeometry.standard().is_standard(), "standard is standard")

func _court_rules(half_length: float, half_width: float, attack_line: float) -> RulesProfile:
	var rules := RulesProfile.new()
	rules.court_half_length = half_length
	rules.court_half_width = half_width
	rules.attack_line = attack_line
	return rules

func _league_rules() -> RulesProfile:
	var rules := RulesProfile.new()
	rules.profile_id = "test_league"
	rules.sets_to_win = 2
	rules.points_per_set = 21
	rules.points_deciding_set = 11
	rules.substitutions_per_set = 9
	rules.timeouts_per_set = 1
	rules.max_squad_size = 14
	return rules

func _team(team_name: String, seed_value: int, count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, count)
	return team
