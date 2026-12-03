extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M7d: forced removals down the rules' chain (legal substitution, exceptional
## substitution, recovery, incomplete for the set, incomplete for the match) and default
## at match start, with the score following rule 6.4.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]


func test_a_legal_substitution_comes_first() -> void:
	var sim := _started(31)
	var data := sim.team_a_match_data
	var removed := _court_non_libero(data)
	var event := _remove(sim, removed, "injury")
	check_eq(event.get("outcome", ""), "substitution", "a legal substitution")
	check(data.bench_players.has(removed), "the injured player is off")
	check(not data.is_available(removed), "and can't come back this match")
	check_eq(sim.command_queue.ledger("a").substitutions_used, 1, "counts as a regular substitution")
	var back := MatchCommand.substitution("a", MatchStatsRecorder.athlete_key(data.court_players[0]), MatchStatsRecorder.athlete_key(removed))
	check(sim.submit_command(back) != "", "the removed player may not come back on")

func test_exceptional_substitution_when_no_legal_one_is_left() -> void:
	var sim := _started(32)
	var data := sim.team_a_match_data
	var ledger := sim.command_queue.ledger("a")
	ledger.substitutions_used = 6
	var removed := _court_non_libero(data)
	var event := _remove(sim, removed, "illness")
	check_eq(event.get("outcome", ""), "exceptional_substitution", "an exceptional substitution")
	check_eq([ledger.substitutions_used, ledger.exceptional_substitutions, ledger.total_substitutions()], [6, 1, 7],
		"outside the limit but in the set's total")
	check(data.out_for_match.has(MatchStatsRecorder.athlete_key(removed)), "barred for the match")
	check(not data.court_players.has(removed), "off court")

func test_recovery_then_incomplete_for_the_match() -> void:
	var sim := _started(33)
	var data := sim.team_a_match_data
	sim.command_queue.ledger("a").substitutions_used = 6
	_bench_out(data, true)
	var injured := _court_non_libero(data)
	var event := _remove(sim, injured, "injury")
	check_eq(event.get("outcome", ""), "recovery", "nobody to come on: three minutes to recover")
	check(data.court_players.has(injured), "the player stays on")
	check(data.recovery_used.has(MatchStatsRecorder.athlete_key(injured)), "recovery used")

	event = _remove(sim, injured, "injury")
	check_eq(event.get("outcome", ""), "incomplete_match", "no second recovery; five players left for the next set")
	check(sim.match_over, "the match is over")
	check_eq(int(sim.score.sets_won[sim.team_b]), 3, "the opponents get the sets they need")
	var result := sim.build_match_result()
	check_eq(result.winner_slot, "b", "MatchResult names the opponents")

func test_incomplete_for_the_set_only() -> void:
	var sim := _started(34)
	var data := sim.team_a_match_data
	sim.command_queue.ledger("a").substitutions_used = 6
	_bench_out(data, false)  # expelled: back next set
	sim.score.points[sim.team_a] = 24
	sim.score.points[sim.team_b] = 20
	var expelled := _court_non_libero(data)
	var event := _remove(sim, expelled, "expulsion")
	check_eq(event.get("outcome", ""), "incomplete_set", "loses the set only")
	var first_set: Dictionary = sim.score.previous_set_scores[0]
	check_eq([int(first_set[sim.team_a]), int(first_set[sim.team_b])], [24, 26],
		"the opponents get the points they need; the incomplete team keeps its 24")
	check_eq(int(sim.score.sets_won[sim.team_b]), 1, "one set to the opponents")
	check(not sim.match_over, "the match goes on")
	sim.play_point()  # the set break before set 2
	check(data.is_available(expelled), "an expelled player is back for the next set")
	check_eq(data.court_players.size(), 6, "six on court for the next set")

func test_a_submitted_removal_applies_at_the_next_decision_point() -> void:
	var sim := _started(37)
	var data := sim.team_a_match_data
	sim.command_queue.ledger("a").substitutions_used = 6
	_bench_out(data, false)
	var expelled := _court_non_libero(data)
	check_eq(sim.submit_command(MatchCommand.forced_removal("a", MatchStatsRecorder.athlete_key(expelled), "expulsion")), "",
		"accepted")
	var sets_before := sim.score.previous_set_scores.size()
	var point := sim.play_point()
	check_eq(sim.score.previous_set_scores.size(), sets_before + 1, "the set went to the opponents")
	check(point["point_winner"] != null, "and the next set's first rally was played")
	check(data.is_available(expelled), "the expelled player is back in the new set")

func test_libero_removed_hands_over_to_the_other_libero() -> void:
	var rules := RulesProfile.fivb_senior_event(RulesProfile.Gender.MEN)
	var sim := MatchSimulation.new(_team("Alpha", 35, 14), _team("Bravo", 135, 14), 35, null, rules)
	sim.record_detail = false
	sim.play_point()
	var data := sim.team_a_match_data
	var first := data.acting_libero
	var event := _remove(sim, first, "injury")
	check_eq(event.get("outcome", ""), "libero_removed", "the libero leaves")
	check(data.acting_libero != first and data.acting_libero != null, "the other libero takes over")
	check(not data.court_players.has(first), "the injured libero is off court")

func test_default_at_match_start() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 36), _team("Bravo", 136), 36)
	sim.record_detail = false
	var data := sim.team_a_match_data
	var eligible := data.eligible_players()
	for i in range(eligible.size() - 5):
		data.out_for_match[MatchStatsRecorder.athlete_key(eligible[i])] = "test"
	sim.play_point()
	check(sim.match_over, "a team that can't field six loses by default")
	check_eq(sim.rally_number, 0, "no rally is played")
	var result := sim.build_match_result()
	check_eq(result.winner_slot, "b", "the opponents win")
	check_eq(result.set_scores, [Vector2i(0, 25), Vector2i(0, 25), Vector2i(0, 25)], "0-3, every set 0-25")
	var kinds := []
	for event in sim.match_events():
		kinds.append(event.get("type", ""))
	check(kinds.has("default"), "recorded as a default")


func _started(seed_value: int) -> MatchSimulation:
	var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value)
	sim.record_detail = false
	sim.play_point()
	return sim

## Applies a removal of `athlete` straight away (as the decision point would) and returns
## its event.
func _remove(sim: MatchSimulation, athlete: AthleteData, why: String) -> Dictionary:
	var command := MatchCommand.forced_removal("a", MatchStatsRecorder.athlete_key(athlete), why)
	var problem := sim.command_queue.validate(sim, command)
	check_eq(problem, "", "removal accepted")
	return sim.command_queue.apply(sim, command)

func _court_non_libero(data: TeamMatchData) -> AthleteData:
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			return athlete
	return null

## Makes every non-libero bench player unavailable: for the set (expelled) or the match.
func _bench_out(data: TeamMatchData, for_match: bool) -> void:
	for athlete in data.bench_players:
		if data.is_libero(athlete):
			continue
		var key := MatchStatsRecorder.athlete_key(athlete)
		if for_match:
			data.out_for_match[key] = "test"
		else:
			data.out_for_set[key] = "expulsion"

func _team(team_name: String, seed_value: int, count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, count)
	return team
