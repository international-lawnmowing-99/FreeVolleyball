extends "res://_newhierarchy/tests/framework/TestCase.gd"

## F3: the match simulation must build teams and play a full match headless,
## with no autoloads or legacy UI state.

const Fixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const FIRST_NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]
const LAST_NAMES: Array[String] = ["Alves", "Brandt", "Costa", "Dubois", "Egonu", "Fujii", "Gray"]

func test_athlete_generator_is_seeded() -> void:
	var first := AthleteGenerator.generate_squad(_rng(7), FIRST_NAMES, LAST_NAMES)
	var second := AthleteGenerator.generate_squad(_rng(7), FIRST_NAMES, LAST_NAMES)
	check_eq(first.size(), AthleteGenerator.DEFAULT_SQUAD_SIZE, "squad size")
	for i in range(first.size()):
		check_eq(first[i].athlete_id, second[i].athlete_id, "athlete %d id" % i)
		check_eq(first[i].spike, second[i].spike, "athlete %d spike" % i)

func test_populate_squad_selects_six_starters() -> void:
	var team := _team("Alpha", 1)
	check_eq(team.match_players.size(), 12, "squad size")
	check_eq(team.court_players.size(), 6, "court players")
	check_eq(team.bench_players.size(), 6, "bench players")

func test_full_match_completes_with_valid_score() -> void:
	var team_a := _team("Alpha", 11)
	var team_b := _team("Bravo", 22)
	# Best of three short sets: the whole flow to a winner, in a fraction of the time.
	var rules := Fixtures.short_rules(3, 7, 5)
	var sim := MatchSimulation.new(team_a, team_b, 1234, null, rules)
	var result: Dictionary = sim.play_match()

	if not check(result.has("winner"), "result should name a winner"):
		return
	var sets_a: int = sim.score.sets_won[team_a]
	var sets_b: int = sim.score.sets_won[team_b]
	check_eq(maxi(sets_a, sets_b), rules.sets_to_win, "winner's set count")
	check(mini(sets_a, sets_b) < rules.sets_to_win, "loser has fewer sets")
	check_eq(result["winner"], team_a.team_name if sets_a == 3 else team_b.team_name, "winner name")
	check_eq(sim.score.previous_set_scores.size(), sets_a + sets_b, "recorded set count")
	check(result["total_rallies"] >= rules.sets_to_win * rules.points_per_set,
		"a %d-set match needs at least %d rallies, got %d" % [rules.sets_to_win, rules.sets_to_win * rules.points_per_set, result["total_rallies"]])
	check_eq(sim.rally_replays.size(), result["total_rallies"], "one replay per rally")

func test_next_rally_step_reaches_match_end() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 3), _team("Bravo", 4), 99, null, Fixtures.short_rules())
	var steps := 0
	var last: Dictionary = {}
	while steps < 100000:
		last = sim.next_rally_step()
		steps += 1
		if last.get("type", "") == "match_over":
			break
	check_eq(last.get("type", ""), "match_over", "stepping should end the match")

func test_create_save_data_serialises_score() -> void:
	var team_a := _team("Alpha", 5)
	var team_b := _team("Bravo", 6)
	var sim := MatchSimulation.new(team_a, team_b, 42)
	sim.record_detail = false  # the score is all this reads
	for _i in range(30):
		sim.play_point()
	var save := sim.create_save_data()
	var score_data: Dictionary = save.score_data
	var points: Dictionary = score_data.get("points", {})
	var sets_won: Dictionary = score_data.get("sets_won", {})
	var played: int = points.get("a", 0) + points.get("b", 0)
	for set_score in score_data.get("previous_set_scores", []):
		played += set_score["a"] + set_score["b"]
	check_eq(played, 30, "points recorded across sets")
	check_eq(sets_won.get("a", 0) + sets_won.get("b", 0), score_data.get("previous_set_scores", []).size(), "set count")
	check_eq(save.rally_number, 30, "rally number")

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	team.populate_squad(_rng(seed_value), FIRST_NAMES, LAST_NAMES)
	return team

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
