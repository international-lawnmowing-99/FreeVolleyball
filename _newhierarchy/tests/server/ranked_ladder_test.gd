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

# --- Rating periods (N8.1) ----------------------------------------------------------

const DAY := 86400.0

## A ladder with a, b and c, timed or by hand.
func _period_ladder(length: float) -> RankedLadder:
	var ladder := RankedLadder.new()
	for account in ["a", "b", "c"]:
		ladder.player(account)
	check_eq(ladder.set_period_length(length, 0.0), "", "a %.0f s period is allowed" % length)
	return ladder

func _ratings(ladder: RankedLadder) -> Array:
	return ["a", "b", "c"].map(func(account: String) -> Array:
		var entry: Dictionary = ladder.players[account]
		return [snappedf(float(entry["rating"]), 0.0001), snappedf(float(entry["deviation"]), 0.0001), int(entry["games"])])

func test_default_closes_periods_only_by_hand() -> void:
	var ladder := RankedLadder.new()
	check_eq(ladder.period_length, 0.0, "by default periods aren't timed")
	ladder.record("a", "b", 10.0 * DAY)
	check_eq(ladder.advance(400.0 * DAY), 0, "advancing the clock closes nothing")
	check_eq(ladder.period_results.size(), 1, "the result waits for close_period()")
	var by_hand := RankedLadder.new()
	by_hand.record("a", "b")
	ladder.close_period()
	by_hand.close_period()
	check_eq(ladder.players, by_hand.players, "and rates exactly as before N8.1")

func test_periods_of_different_lengths_close_at_their_boundaries() -> void:
	# The same results at the same times: a beats b early on day 0, b beats c on day 1
	# (exactly at its start), a beats c late on day 2; the clock then runs to day 4.
	var played := [[0.25 * DAY, "a", "b"], [1.0 * DAY, "b", "c"], [2.9 * DAY, "a", "c"]]
	var daily := _period_ladder(DAY)
	var two_day := _period_ladder(2.0 * DAY)
	for game in played:
		daily.record(game[1], game[2], game[0])
		two_day.record(game[1], game[2], game[0])
	# Recording a result first closes the periods that have ended.
	check_eq([daily.period_start, daily.period_results.size()], [2.0 * DAY, 1],
		"daily: days 0 and 1 closed when day 2's game came (day 1's game at its very start); day 2's waits")
	check_eq([two_day.period_start, two_day.period_results.size()], [2.0 * DAY, 1],
		"two days: days 0-1 closed when day 2's game came")
	check_eq(daily.advance(3.0 * DAY), 1, "day 2's period ends at the start of day 3")
	check_eq(daily.advance(4.0 * DAY), 1, "and day 3 at day 4, empty")
	check_eq(two_day.advance(3.9 * DAY), 0, "two days: the second period (days 2-3) is still open")
	check_eq(two_day.advance(4.0 * DAY), 1, "and closes at day 4")
	# The same periods closed by hand give the same ratings.
	var daily_by_hand := _period_ladder(0.0)
	daily_by_hand.record("a", "b")
	daily_by_hand.close_period()
	daily_by_hand.record("b", "c")
	daily_by_hand.close_period()
	daily_by_hand.record("a", "c")
	daily_by_hand.close_period()
	daily_by_hand.close_period()
	var two_day_by_hand := _period_ladder(0.0)
	two_day_by_hand.record("a", "b")
	two_day_by_hand.record("b", "c")
	two_day_by_hand.close_period()
	two_day_by_hand.record("a", "c")
	two_day_by_hand.close_period()
	check_eq(_ratings(daily), _ratings(daily_by_hand), "daily periods rate as four periods by hand")
	check_eq(_ratings(two_day), _ratings(two_day_by_hand), "two-day periods rate as two periods by hand")
	check(_ratings(daily) != _ratings(two_day), "and the two lengths give different ratings")
	# The first daily period by itself: a and b, both new, one game each.
	var a_after := Glicko2.update(Glicko2.new_player(), [{"rating": 1500.0, "deviation": 350.0, "score": 1.0}])
	var first_day := _period_ladder(DAY)
	first_day.record("a", "b", 0.25 * DAY)
	first_day.advance(DAY)
	check(absf(float(first_day.players["a"]["rating"]) - float(a_after["rating"])) < 0.0001
		and float(a_after["rating"]) > 1600.0, "a's first day is Glicko-2's one-win period (%.2f)" % float(a_after["rating"]))

func test_period_settings_are_checked_and_saved() -> void:
	var ladder := RankedLadder.new()
	check(ladder.set_period_length(1800.0, 0.0) != "", "half an hour is too short")
	check(ladder.set_period_length(400.0 * DAY, 0.0) != "", "400 days is too long")
	check_eq(ladder.period_length, 0.0, "a refused length changes nothing")
	check_eq(ladder.set_period_length(7.0 * DAY, 50.0), "", "a week is fine")
	ladder.record("a", "b", 60.0)
	var loaded := RankedLadder.from_dict(ladder.to_dict())
	check_eq([loaded.period_length, loaded.period_start], [7.0 * DAY, 50.0], "the length and the period's start are saved")
	check_eq(loaded.advance(50.0 + 7.0 * DAY), 1, "and the loaded ladder closes the period on time")
	var old_save := ladder.to_dict()
	old_save.erase("period_length")
	old_save.erase("period_start")
	check_eq(RankedLadder.from_dict(old_save).period_length, 0.0, "a ladder saved before N8.1 closes periods by hand")
	check_eq(loaded.advance(10.0), 0, "a clock that went back (a restart) closes nothing")
	check_eq(loaded.period_start, 10.0, "and starts the period again")

func test_the_server_setting_reaches_the_ladder() -> void:
	var server := RoomManager.new(Callable())
	server.ladder = RankedLadder.new()
	server.tick(5.0)
	check_eq(server.ladder.period_length, 0.0, "without the setting the ladder closes periods by hand")
	server.rating_period = 2.0 * 3600.0
	server.tick(10.0)
	check_eq([server.ladder.period_length, server.ladder.period_start], [7200.0, 10.0], "the setting times the ladder's periods")
	server.ladder.record("a", "b", 20.0)
	server.tick(7209.0)
	check_eq(server.ladder.period_results.size(), 1, "not yet")
	server.tick(7210.0)
	check(server.ladder.period_results.is_empty() and int(server.ladder.players["a"]["games"]) == 1, "the period closes on tick()'s clock")

func test_rating_period_arguments() -> void:
	var parse := func(args: Array) -> Dictionary: return ServerNode.rating_period_from_args(PackedStringArray(args))
	check_eq(parse.call(["--listen=8910"]), {"seconds": 0.0, "error": ""}, "not given: 0, the ladder's own")
	check_eq(parse.call(["--rating-period-days=7"])["seconds"], 7.0 * DAY, "days")
	check_eq(parse.call(["--rating-period-hours=6"])["seconds"], 6.0 * 3600.0, "hours")
	check_eq(parse.call(["--rating-period-days=365"])["error"], "", "a year is the longest")
	for bad in [["--rating-period-days=0"], ["--rating-period-days=-3"], ["--rating-period-days=week"],
			["--rating-period-days=1.5"], ["--rating-period-days="], ["--rating-period-days=366"],
			["--rating-period-hours=9000"], ["--rating-period-days=1", "--rating-period-hours=2"],
			["--rating-period=7"], ["--rating-period-weeks=1"]]:
		var result: Dictionary = parse.call(bad)
		check(str(result["error"]) != "" and float(result["seconds"]) == 0.0, "%s is refused (%s)" % [bad, result["error"]])
