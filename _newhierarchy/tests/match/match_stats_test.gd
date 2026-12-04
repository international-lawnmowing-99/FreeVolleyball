extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M9: the box score is read from rally records and always reconciles with the score.

const FIRST_NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]
const LAST_NAMES: Array[String] = ["Alves", "Brandt", "Costa", "Dubois", "Egonu", "Fujii", "Gray"]


# --- hand-built records ---

func test_kill_after_side_out_credits_attacker_and_setter() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "b", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "perfect"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"terminal": true, "blocker_ids": ["a4", "a5"]}),
	]))
	var result := recorder.result
	var b := result.team_b
	check_eq(b.player_for("b3").kills, 1, "kill")
	check_eq(b.player_for("b3").attack_attempts, 1, "attack attempt")
	check_eq(b.player_for("b2").set_assists, 1, "set assist")
	check_eq(b.player_for("b1").reception_attempts, 1, "reception attempt")
	check_eq(b.player_for("b1").reception_perfect, 1, "perfect pass")
	check_eq(result.team_a.player_for("a1").serve_attempts, 1, "serve attempt")
	check_eq(result.team_a.player_for("a4"), null, "a beaten blocker gets no line")
	check_eq(b.points_from_kills, 1, "team kill points")
	check_eq([b.receive_rallies, b.side_outs, result.team_a.serve_rallies, result.team_a.break_points],
		[1, 1, 1, 0], "side-out / break-point counts")

func test_attack_and_service_errors_concede_points() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "b", [_ev("serve", "a1", "a", {"terminal": true})]))
	recorder.record_rally(_rally("b", "b", [
		_ev("serve", "b1", "b"),
		_ev("receive", "a2", "a", {"reception_grade": "poor"}),
		_ev("set", "a3", "a"),
		_ev("spike", "a4", "a", {"terminal": true}),
	]))
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b2", "b", {"reception_grade": "good"}),
		_ev("set", "b3", "b", {"terminal": true}),
	]))
	var result := recorder.result
	check_eq(result.team_a.player_for("a1").service_errors, 1, "service error")
	check_eq(result.team_a.player_for("a1").serve_attempts, 2, "serve attempts")
	check_eq(result.team_a.player_for("a4").attack_errors, 1, "attack error")
	check_eq(result.team_a.player_for("a4").kills, 0, "no kill")
	check_eq(result.team_b.player_for("b3").setting_errors, 1, "setting error")
	check_eq(result.team_b.points_from_opponent_errors, 2, "b points from a's errors")
	check_eq(result.team_a.points_from_opponent_errors, 1, "a points from b's errors")
	check_eq(result.team_b.points_won, 2, "b points")
	check_eq(result.team_a.break_points, 1, "a's serve broke b's set error")
	check(is_equal_approx(result.team_a.player_for("a4").attack_efficiency(), -1.0), "attack % of one error")

func test_ace_and_stuff_block() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "error", "terminal": true, "success": false}),
	]))
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "good"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"terminal": true, "blocker_ids": ["a4"]}),
	]))
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "good"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"terminal": true, "blocker_ids": ["a5", "a4", "a6"]}),
	]))
	var result := recorder.result
	var a := result.team_a
	check_eq(a.player_for("a1").aces, 1, "ace")
	check_eq(result.team_b.player_for("b1").reception_errors, 1, "reception error")
	check_eq(result.team_b.player_for("b1").reception_attempts, 3, "reception attempts")
	check_eq(a.player_for("a4").block_solos, 1, "solo block")
	check_eq(a.player_for("a4").block_assists, 1, "assist")
	check_eq(a.player_for("a5").block_assists, 1, "assist")
	check_eq(a.player_for("a6").block_assists, 1, "assist")
	check_eq(result.team_b.player_for("b3").attacks_blocked, 2, "attacks blocked")
	check_eq(result.team_b.player_for("b3").attack_errors, 0, "blocked is not an error")
	check_eq([a.points_from_aces, a.points_from_blocks, a.break_points], [1, 2, 3], "team breakdown")
	check(is_equal_approx(a.player_for("a4").total_blocks(), 1.5), "solo + half an assist")

func test_dig_counts_and_reception_rating() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "perfect"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("dig", "a2", "a"),
		_ev("set", "a3", "a"),
		_ev("spike", "a4", "a", {"terminal": true}),
	]))
	var result := recorder.result
	check_eq(result.team_a.player_for("a2").digs, 1, "dig")
	check_eq(result.team_a.player_for("a4").kills, 1, "transition kill")
	check_eq(result.team_a.player_for("a3").set_assists, 1, "transition assist")
	check(is_equal_approx(result.team_b.player_for("b1").reception_rating(), 3.0), "perfect pass rates 3")

func test_results_add_across_matches() -> void:
	var first := MatchStatsRecorder.new()
	first.record_rally(_rally("a", "a", [_ev("serve", "a1", "a"), _ev("spike", "a2", "a", {"terminal": true})]))
	var second := MatchStatsRecorder.new()
	second.record_rally(_rally("b", "a", [_ev("serve", "b1", "b"), _ev("spike", "a2", "a", {"terminal": true})]))
	var totals := TeamMatchStats.new()
	totals.add(first.result.team_a)
	totals.add(second.result.team_a)
	check_eq(totals.points_won, 2, "points")
	check_eq(totals.player_for("a2").kills, 2, "kills merged by athlete id")
	check_eq(totals.players.size(), 2, "one line per athlete")
	check(is_equal_approx(totals.break_point_rate(), 1.0) and is_equal_approx(totals.side_out_rate(), 1.0), "rates")

# --- full seeded match ---

func test_seeded_match_box_score_reconciles() -> void:
	var team_a := _team("Alpha", 11)
	var team_b := _team("Bravo", 22)
	var sim := MatchSimulation.new(team_a, team_b, 1234)
	sim.record_detail = false
	var summary: Dictionary = sim.play_match()
	var result: MatchResult = summary.get("match_result")
	if not check_not_null(result, "play_match returns a MatchResult"):
		return

	var total_points := 0
	for set_score in result.set_scores:
		total_points += set_score.x + set_score.y
	check_eq(result.total_rallies, sim.rally_number, "one record per rally")
	# A sanction's penalty point (21.2) is won without a rally.
	var penalties: int = result.team_a.points_from_penalties + result.team_b.points_from_penalties
	check_eq(total_points, sim.rally_number + penalties, "set scores cover every rally and penalty")
	check_eq(result.winner_slot, "a" if sim.score.get_match_winner() == team_a else "b", "winner")
	check_eq(result.team_a.team_name, "Alpha", "team name")

	for slot in ["a", "b"]:
		var team := result.team(slot)
		var opponent := result.opponent(slot)
		var won_in_sets := 0
		for set_score in result.set_scores:
			won_in_sets += set_score.x if slot == "a" else set_score.y
		check_eq(team.points_won, won_in_sets, "%s points vs set scores" % slot)
		check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
			+ team.points_from_opponent_errors + team.points_from_penalties + team.points_unattributed, team.points_won,
			"%s point breakdown" % slot)
		check_eq(team.player_total(&"kills"), team.points_from_kills, "%s kills" % slot)
		check_eq(team.player_total(&"aces"), team.points_from_aces, "%s aces" % slot)
		var opponent_errors := 0
		for line in opponent.players:
			opponent_errors += line.errors_conceding_points()
		check_eq(opponent_errors, team.points_from_opponent_errors, "%s points from opponent errors" % slot)
		check(team.player_total(&"block_solos") + team.player_total(&"block_assists") >= team.points_from_blocks,
			"%s every block point has a blocker" % slot)
		check_eq(team.side_outs + team.break_points + team.points_from_penalties, team.points_won, "%s side-outs + break points" % slot)
		check_eq(team.serve_rallies + team.receive_rallies, sim.rally_number, "%s rally phases" % slot)
		check_eq(team.player_total(&"serve_attempts"), team.serve_rallies, "%s one serve per serving rally" % slot)
		# Every serve in play is received unless the receivers left it to land: if it lands
		# in that is an ace with no reception, so receptions can fall short by at most the
		# opponent's aces (a serve left to land out is a service error).
		var serves_in_play: int = team.receive_rallies - opponent.player_total(&"service_errors")
		var receptions: int = team.player_total(&"reception_attempts")
		check(receptions <= serves_in_play and receptions >= serves_in_play - opponent.player_total(&"aces"),
			"%s one reception per serve in play, less untouched aces: %d receptions, %d serves in play, %d aces"
			% [slot, receptions, serves_in_play, opponent.player_total(&"aces")])
		check(team.points_unattributed * 20 <= team.points_won, "%s almost every point is attributed" % slot)
		var grades := team.player_total(&"reception_perfect") + team.player_total(&"reception_good") \
			+ team.player_total(&"reception_poor") + team.player_total(&"reception_errors")
		check_eq(grades, team.player_total(&"reception_attempts"), "%s every reception graded" % slot)
		for line in team.players:
			check_eq(line.team_slot, slot, "%s line slot" % line.player_name)

	check(result.format_box_score().contains("Alpha"), "box score text")

func test_match_result_survives_save_round_trip() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "b", [_ev("serve", "a1", "a", {"terminal": true})]))
	var path := "user://m9_match_result_test.tres"
	check_eq(ResourceSaver.save(recorder.finish({"previous_set_scores": [{"a": 25, "b": 20}]}), path), OK, "save")
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MatchResult
	if check_not_null(loaded, "load"):
		check_eq(loaded.team_a.player_for("a1").service_errors, 1, "player stat survives")
		check_eq(loaded.set_scores, [Vector2i(25, 20)] as Array[Vector2i], "set scores survive")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# --- helpers ---

func _rally(serving: String, winner: String, events: Array) -> Dictionary:
	return {"serving_team": serving, "point_winner": winner, "events": events}

func _ev(action: String, actor_id: String, team: String, extra: Dictionary = {}) -> Dictionary:
	var event := {"action": action, "actor_id": actor_id, "actor_name": actor_id, "team": team,
		"success": true, "terminal": false}
	event.merge(extra, true)
	return event

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, FIRST_NAMES, LAST_NAMES)
	return team
