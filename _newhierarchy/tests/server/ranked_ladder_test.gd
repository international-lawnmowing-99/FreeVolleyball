extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N8: Glicko-2 against Glickman's worked example, the ladder's periods, matchmaking and
## leaderboard.

func test_glicko2_matches_glickmans_example() -> void:
	var player := {"rating": 1500.0, "deviation": 200.0, "volatility": 0.06}
	var games := [
		{"rating": 1400.0, "deviation": 30.0, "score": 1.0},
		{"rating": 1550.0, "deviation": 100.0, "score": 0.0},
		{"rating": 1700.0, "deviation": 300.0, "score": 0.0},
	]
	var after := Glicko2.update(player, games)
	check(absf(float(after["rating"]) - 1464.06) < 0.05, "rating 1464.06 (%.3f)" % float(after["rating"]))
	check(absf(float(after["deviation"]) - 151.52) < 0.05, "deviation 151.52 (%.3f)" % float(after["deviation"]))
	check(absf(float(after["volatility"]) - 0.05999) < 0.00001, "volatility 0.05999 (%.6f)" % float(after["volatility"]))
	var idle := Glicko2.idle(player)
	check(float(idle["deviation"]) > 200.0 and is_equal_approx(float(idle["rating"]), 1500.0), "idle: only less sure")

func test_periods_rate_winners_up_and_build_a_leaderboard() -> void:
	var ladder := RankedLadder.new()
	for _period in range(6):
		for _game in range(3):
			ladder.record("ace", "bench")
			ladder.record("ace", "middle")
			ladder.record("middle", "bench")
		# A few upsets, so the ratings settle.
		ladder.record("middle", "ace")
		ladder.record("bench", "middle")
		ladder.player("idle")
		ladder.close_period()
	var ace: Dictionary = ladder.players["ace"]
	var bench: Dictionary = ladder.players["bench"]
	check(float(ace["rating"]) > float(ladder.players["middle"]["rating"]) and float(ladder.players["middle"]["rating"]) > float(bench["rating"]),
		"ratings follow results")
	check_eq(int(ace["games"]), 42, "games counted")
	check_eq(int(ace["wins"]), 36, "wins counted")
	var board := ladder.leaderboard()
	check_eq(board.map(func(row: Dictionary) -> String: return row["account"]), ["ace", "middle", "bench"],
		"the leaderboard lists established players by rating, not the idle one")
	check_eq(RankedLadder.from_dict(ladder.to_dict()).leaderboard(), board, "saved and loaded")

func test_matchmaking_pairs_close_ratings_and_widens_with_waiting() -> void:
	var ladder := RankedLadder.new()
	ladder.player("a")["rating"] = 1500.0
	ladder.player("b")["rating"] = 1550.0
	ladder.player("c")["rating"] = 1900.0
	ladder.player("d")["rating"] = 1880.0
	ladder.player("far")["rating"] = 1100.0
	for account in ["a", "b", "c", "d", "far"]:
		ladder.join_queue(account, 0.0)
	var pairs := ladder.match_players(0.0, func(x: String, y: String) -> bool: return [x, y].has("c") and [x, y].has("d"))
	check_eq(pairs, [["a", "b"]], "close ratings pair at once; a blocked pair never does")
	check(ladder.queue.has("far") and ladder.queue.has("c"), "the rest wait")
	ladder.leave_queue("c")
	ladder.leave_queue("d")
	ladder.join_queue("e", 0.0)
	ladder.player("e")["rating"] = 1400.0
	check(ladder.match_players(1.0).is_empty(), "300 points apart: not yet")
	var opened := ladder.match_players(100.0)
	check_eq(opened.size(), 1, "but after waiting the window opens")
	if opened.size() == 1:
		var pair: Array = opened[0]
		pair.sort()
		check_eq(pair, ["e", "far"], "for those two")
	check_eq(RankedLadder.RANKED_RULES["squad_min"], 12, "ranked rules are data")
