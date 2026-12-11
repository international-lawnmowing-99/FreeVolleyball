extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C2: competition formats as data. Points rules, tables and tie-breakers, round robins,
## serpentine pools, knockout brackets with byes, play-off series, best third places,
## promotion and relegation, whole formats run with made-up results, and a small round
## robin played with the real match simulation.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_round_robin_with_the_match_engine"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_points_rules() -> void:
	var fivb := PointsRule.fivb()
	check_eq([fivb.points_for(3, 0), fivb.points_for(3, 1), fivb.points_for(3, 2), fivb.points_for(2, 3), fivb.points_for(1, 3)],
		[3, 3, 2, 1, 0], "3-0 / 3-1 = 3, 3-2 = 2 + 1")
	var short := PointsRule.fivb_best_of_three()
	check_eq([short.points_for(2, 0), short.points_for(2, 1), short.points_for(1, 2)], [3, 2, 1], "best of three")
	check_eq([PointsRule.wins_only().points_for(3, 2), PointsRule.wins_only().points_for(2, 3)], [1, 0], "wins only")

func test_table_and_tiebreakers() -> void:
	var results := [
		_result("A", "B", 3, 0), _result("C", "D", 3, 2), _result("A", "C", 3, 2),
		_result("B", "D", 3, 1), _result("A", "D", 0, 3), _result("B", "C", 1, 3),
	]
	var table := Standings.compute(["A", "B", "C", "D"], results, PointsRule.fivb())
	# Wins: A and C 2, B and D 1; match points: C 6, A 5, D 4, B 3.
	check_eq(_order(table), ["C", "A", "D", "B"], "wins, then match points")
	var a: Dictionary = table[1]
	check_eq([a["played"], a["wins"], a["match_points"], a["sets_won"], a["sets_lost"]], [3, 2, 5, 6, 5], "A's line")
	# A default (6.4) is an ordinary 0-3 with every set 0-25.
	var forfeit := {"home": "X", "away": "Y", "sets": [Vector2i(0, 25), Vector2i(0, 25), Vector2i(0, 25)]}
	var forfeit_table := Standings.compute(["X", "Y"], [forfeit], PointsRule.fivb())
	check_eq([forfeit_table[0]["team"], forfeit_table[0]["points_won"], forfeit_table[1]["points_won"]], ["Y", 75, 0], "default counts")

func test_head_to_head_separates_two_level_teams() -> void:
	# A and B: same wins, match points, set ratio and point ratio; A beat B.
	var results := [
		_result("A", "B", 3, 1, 25, 20), _result("B", "C", 3, 1, 25, 20),
		_result("C", "A", 3, 1, 25, 20),
	]
	var table := Standings.compute(["B", "A", "C"], results, PointsRule.fivb())
	check_eq(_order(table), ["B", "A", "C"], "three-way tie: no head-to-head, seeding order")
	var two := [_result("A", "B", 3, 2, 25, 23), _result("B", "A", 3, 2, 25, 23)]
	two.append(_result("A", "C", 3, 0))
	two.append(_result("B", "C", 3, 0))
	var level := Standings.compute(["B", "A", "C"], two, PointsRule.fivb(), ["wins", "match_points", "head_to_head"])
	check_eq(_order(level).slice(0, 2), ["B", "A"], "level head-to-head keeps seeding")

func test_round_robins() -> void:
	var six := ["A", "B", "C", "D", "E", "F"]
	var rounds := Fixtures.round_robin(six)
	check_eq(rounds.size(), 5, "five rounds for six teams")
	var met := {}
	for pairs in rounds:
		var playing := {}
		for pair in pairs:
			check(not playing.has(pair[0]) and not playing.has(pair[1]), "one match per team per round")
			playing[pair[0]] = true
			playing[pair[1]] = true
			var key := "%s%s" % [mini(pair[0].unicode_at(0), pair[1].unicode_at(0)), maxi(pair[0].unicode_at(0), pair[1].unicode_at(0))]
			met[key] = int(met.get(key, 0)) + 1
	check_eq(met.size(), 15, "every pair meets")
	check(met.values().max() == 1, "once")
	var odd := Fixtures.round_robin(["A", "B", "C", "D", "E"])
	var rests := {}
	for pairs in odd:
		check_eq(pairs.size(), 2, "two matches a round, one team rests")
	var double := Fixtures.round_robin(six, true)
	check_eq(double.size(), 10, "double: ten rounds")
	check_eq(double[5][0], [double[0][0][1], double[0][0][0]], "home and away swap in the second half")

func test_serpentine_pools_and_brackets() -> void:
	var seeds: Array = []
	for i in range(1, 13):
		seeds.append(str(i))
	check_eq(Fixtures.serpentine(seeds, 3), [["1", "6", "7", "12"], ["2", "5", "8", "11"], ["3", "4", "9", "10"]], "snake")
	check_eq(Fixtures.bracket_seed_order(8), [1, 8, 4, 5, 2, 7, 3, 6], "1 and 2 meet only in the final")
	var with_byes := Fixtures.knockout_first_round(["1", "2", "3", "4", "5", "6"])
	check_eq(with_byes[0], ["1", ""], "the top seed has a bye")
	check_eq(with_byes[2], ["2", ""], "so does the second")
	check_eq(with_byes[1], ["4", "5"], "4 plays 5")

func test_first_round_keeps_pools_apart() -> void:
	var seeded := ["A1", "B1", "A2", "B2"]
	var pool_of := {"A1": 0, "A2": 0, "B1": 1, "B2": 1}
	check_eq(Fixtures.knockout_first_round(seeded), [["A1", "B2"], ["B1", "A2"]], "1 v 4 and 2 v 3 are already apart")
	check_eq(Fixtures.knockout_first_round_apart(seeded, pool_of), [["A1", "B2"], ["B1", "A2"]], "so nothing moves")
	var clashing := ["A1", "B1", "B2", "A2"]
	check_eq(Fixtures.knockout_first_round_apart(clashing, pool_of), [["A1", "B2"], ["B1", "A2"]],
		"1 v 4 and 2 v 3 from one pool each swap their lower seeds")
	var with_bye := Fixtures.knockout_first_round_apart(["A1", "B1", "A2"], {"A1": 0, "A2": 0, "B1": 1})
	check_eq(with_bye, [["A1", ""], ["B1", "A2"]], "byes stay with the top seed")
	var stuck := Fixtures.knockout_first_round_apart(["A1", "A2"], {"A1": 0, "A2": 0})
	check_eq(stuck, [["A1", "A2"]], "with nowhere to swap, the pair stays")

func test_a_competition_summary_keeps_tables_and_bracket() -> void:
	var teams: Array = []
	for i in range(1, 13):
		teams.append("T%02d" % i)
	var run := CompetitionRunner.run(CompetitionFormat.olympics(), teams, _stronger_seed_wins(teams))
	var stages := CompetitionSummary.compact(run)
	check_eq(stages.size(), 2, "pools, then the knockout")
	var pools: Dictionary = stages[0]
	check_eq(pools["type"], "pools", "pools first")
	check_eq((pools["tables"] as Array).size(), 3, "three pools")
	var first_row: Dictionary = pools["tables"][0][0]
	check_eq([first_row["team"], first_row["wins"], first_row["losses"], first_row["points"]], ["T01", 3, 0, 9], "T01 tops pool A")
	var knockout: Dictionary = stages[1]
	var sizes: Array = (knockout["rounds"] as Array).map(func(ties: Array) -> int: return ties.size())
	check_eq(sizes, [4, 2, 1], "quarter-finals, semi-finals, final")
	var final: Dictionary = knockout["rounds"][2][0]
	check_eq(final["winner"], "T01", "T01 wins the final")
	check_eq(final["games"], ["3-1"] if final["home"] == "T01" else ["1-3"], "one game, from the first-named side")
	check(knockout.has("third_place"), "and a bronze match")
	check_eq(JSON.parse_string(JSON.stringify(stages)).size(), 2, "plain data a save can keep")

func test_series() -> void:
	var series := Series.new("H", "L", 5)
	check_eq(series.wins_needed(), 3, "best of five: three wins")
	check_eq(series.next_game(), ["H", "L"], "game 1 at the high seed")
	series.add_result(_result("H", "L", 0, 3))
	check_eq(series.next_game(), ["L", "H"], "game 2 at the low seed")
	series.add_result(_result("L", "H", 3, 1))
	series.add_result(_result("H", "L", 3, 0))
	series.add_result(_result("L", "H", 1, 3))
	check(not series.is_over(), "2-2")
	series.add_result(_result("H", "L", 3, 2))
	check_eq([series.winner(), series.loser()], ["H", "L"], "decided in game 5")
	check_eq(series.next_game(), [], "no more games")

func test_best_third_places_compare_per_match() -> void:
	# Pool 1 has five teams (four matches each), pool 2 has four (three each).
	var big := [{"team": "P", "rank": 3, "played": 4, "wins": 2, "match_points": 6, "set_ratio": 1.0, "point_ratio": 1.0}]
	var small := [{"team": "Q", "rank": 3, "played": 3, "wins": 2, "match_points": 5, "set_ratio": 1.0, "point_ratio": 1.0}]
	check_eq(Qualification.best_of_rank([big, small], 3, Standings.TIEBREAKERS_FIVB), ["Q", "P"], "2 wins in 3 beats 2 in 4")

func test_promotion_and_relegation() -> void:
	var top := [_row("A"), _row("B"), _row("C"), _row("D")]
	var bottom := [_row("E"), _row("F"), _row("G"), _row("H")]
	var tiers := Qualification.promote_and_relegate([top, bottom], 1, 1)
	check(tiers[0].has("E") and not tiers[0].has("D"), "E goes up, D goes down")
	check(tiers[1].has("D") and not tiers[1].has("E"), "the tiers swap one team")
	check_eq([tiers[0].size(), tiers[1].size()], [4, 4], "sizes kept")

func test_olympic_format_with_made_up_results() -> void:
	var teams: Array = []
	for i in range(1, 13):
		teams.append("T%02d" % i)
	var run := CompetitionRunner.run(CompetitionFormat.olympics(), teams, _stronger_seed_wins(teams))
	check_eq(run["champion"], "T01", "the strongest wins")
	check_eq(run["results"].size(), 18 + 4 + 2 + 1 + 1, "pools, quarter-finals, semis, final, bronze")
	check_eq(run["ranking"].size(), 12, "everyone ranked")
	check_eq(run["ranking"].slice(0, 3), ["T01", "T02", "T03"], "medals")
	# T04 was runner-up in T03's pool, so the bracket's 3 v 6 would have been a rematch; the
	# first round keeps pools apart (C2.1), and T03 meets T05 instead.
	var quarters: Array = (run["results"] as Array).filter(func(r: Dictionary) -> bool: return int(r["stage"]) == 1 and str(r["round"]).begins_with("round 1 "))
	var pairs: Array = quarters.map(func(r: Dictionary) -> Array: return [r["home"], r["away"]])
	check(pairs.has(["T03", "T05"]) or pairs.has(["T05", "T03"]), "T03 plays T05, not its pool's T04 (%s)" % str(pairs))
	var pools: Array = run["stages"][0]["pools"]
	for pair in pairs:
		var same := pools.any(func(pool: Array) -> bool: return pool.has(pair[0]) and pool.has(pair[1]))
		check(not same, "no quarter-final between teams from one pool (%s)" % str(pair))
	var unique := {}
	for team in run["ranking"]:
		unique[team] = true
	check_eq(unique.size(), 12, "no team twice")
	check_eq(CompetitionFormat.olympics(RulesProfile.Gender.WOMEN).rules_profile.net_height, 2.24, "women's Olympics: women's net")
	check_eq(CompetitionFormat.pan_american_games().rules_profile.max_squad_size, 14, "Pan-Am: 14 players")

func test_league_with_playoff_series() -> void:
	var teams: Array = []
	for i in range(1, 11):
		teams.append("C%02d" % i)
	var format := CompetitionFormat.league(true, 8)
	var run := CompetitionRunner.run(format, teams, _stronger_seed_wins(teams))
	check_eq(run["champion"], "C01", "the strongest wins")
	check_eq(run["results"].size(), 90 + 4 * 3 + 2 * 3 + 3, "double round robin, then best of five throughout (SuperLega)")
	var table: Array = run["stages"][0]["tables"][0]
	check_eq(int(table[0]["match_points"]), 54, "18 wins, 3 points each")
	check_eq(run["ranking"].slice(8), ["C09", "C10"], "teams out of the play-offs rank last")

func test_a_round_robin_with_the_match_engine() -> void:
	var teams_by_id := {}
	for i in range(3):
		var team := TeamData.new()
		team.team_name = "Club %d" % i
		var rng := RandomNumberGenerator.new()
		rng.seed = 700 + i
		team.populate_squad(rng, NAMES, NAMES)
		teams_by_id["club%d" % i] = team
	var format := CompetitionFormat.league(false, 0, RulesProfile.Gender.WOMEN)
	format.rules_profile.sets_to_win = 2
	format.points_rule = PointsRule.fivb_best_of_three()
	var play := CompetitionRunner.simulated_play(teams_by_id, format.rules_profile, 99)
	var run := CompetitionRunner.run(format, teams_by_id.keys(), play)
	check_eq(run["results"].size(), 3, "three matches")
	for result in run["results"]:
		var totals := Standings.totals_of(result)
		check_eq(maxi(totals["home_sets"], totals["away_sets"]), 2, "best of three")
	# Each match's seed comes from the competition seed and the game, so replaying one game
	# gives the same score.
	var first: Dictionary = run["results"][0]
	var replayed: Array = CompetitionRunner.simulated_play(teams_by_id, format.rules_profile, 99).call(
		first["home"], first["away"], "s0|round 1|%s|%s" % [first["home"], first["away"]])
	check_eq(replayed, first["sets"], "same competition seed, same result")


## C5.3: the VNL's weekly pools: three weeks of three pools of six, four matches a week
## each, twelve different opponents, nobody met twice, and balanced pools every week.
func test_weekly_pools_give_twelve_different_opponents() -> void:
	var teams: Array = []
	for i in range(18):
		teams.append("T%02d" % i)
	check_eq(Fixtures.weekly_pools(teams.slice(0, 12)), [], "only for eighteen teams")
	var weeks := Fixtures.weekly_pools(teams)
	check_eq(weeks.size(), 3, "three weeks")
	var met := {}
	var opponents := {}
	for team in teams:
		opponents[team] = {}
	for week in weeks:
		check_eq((week as Array).size(), 3, "three pools a week")
		var seen := {}
		var seed_totals := {}
		for pool in week:
			check_eq((pool as Array).size(), 6, "of six")
			var total := 0
			for team in pool:
				check(not seen.has(team), "%s plays one pool a week" % team)
				seen[team] = true
				total += teams.find(team)
			seed_totals[total] = true
			var games := {}
			for round_pairs in Fixtures.pool_of_six_rounds(pool):
				var in_round := {}
				for pair in round_pairs:
					var key := "|".join([pair[0], pair[1]] if pair[0] < pair[1] else [pair[1], pair[0]])
					check(not met.has(key), "%s meet only once" % key)
					met[key] = true
					for team in pair:
						check(not in_round.has(team), "one match a round")
						in_round[team] = true
						games[team] = int(games.get(team, 0)) + 1
					opponents[pair[0]][pair[1]] = true
					opponents[pair[1]][pair[0]] = true
			check(games.values().all(func(n: int) -> bool: return n == 4), "four matches each a week")
		check_eq(seed_totals.size(), 1, "every pool of a week as strong by seeding")
	check_eq(met.size(), 108, "108 matches")
	check(opponents.values().all(func(o: Dictionary) -> bool: return o.size() == 12), "twelve different opponents each")

func test_the_vnl_format_plays_its_weeks() -> void:
	var teams: Array = []
	for i in range(18):
		teams.append("T%02d" % i)
	var outcome := CompetitionRunner.run(CompetitionFormat.nations_league(), teams, _stronger_seed_wins(teams))
	var first: Dictionary = outcome["stages"][0]
	check_eq((first["weeks"] as Array).size(), 3, "the preliminary round keeps its weeks")
	check_eq((first["tables"] as Array).size(), 1, "in one table")
	check_eq((first["through"] as Array).slice(0, 8), teams.slice(0, 8), "the best eight go through")
	var labels := {}
	for result in first["results"]:
		labels[SeasonSchedule.slot_key(result)] = true
	check_eq(labels.size(), 12, "twelve round slots, for a competition played round by round")
	check_eq(str((first["results"] as Array)[0]["round"]).get_slice(" ", 0), "week", "labelled by week")
	var compact := CompetitionSummary.compact(outcome)
	check_eq((compact[0]["weeks"] as Array).size(), 3, "the summary keeps the weeks")
	# Played round by round (G0's tournaments): round 1 is every pool's first round.
	var progress := CompetitionProgress.new(CompetitionFormat.nations_league(), teams)
	check_eq(progress.next_fixtures().size(), 9, "round by round: nine matches in round 1")

## C5: the VNL Final Eight's host plays it from whatever place it finished in.
func test_a_host_is_guaranteed_a_place() -> void:
	var teams: Array = []
	for i in range(12):
		teams.append("T%02d" % i)
	var format := CompetitionFormat.nations_league()
	format.stages[0]["rounds"] = 0
	format.stages[0]["host"] = "T10"
	var outcome := CompetitionRunner.run(format, teams, _stronger_seed_wins(teams))
	var first: Dictionary = outcome["stages"][0]
	check_eq(first["through"], ["T00", "T01", "T02", "T03", "T04", "T05", "T06", "T10"], "the top seven and the host")
	check_eq((first["eliminated"] as Array)[0], "T07", "the eighth makes way")
	check_eq((first["ranking"] as Array)[10], "T10", "the table itself is unchanged")
	format.stages[0]["host"] = "T03"
	first = CompetitionRunner.run(format, teams, _stronger_seed_wins(teams))["stages"][0]
	check_eq(first["through"], ["T00", "T01", "T02", "T03", "T04", "T05", "T06", "T07"], "a host in the top eight changes nothing")

## The team earlier in `teams` always wins 3-1 (25-20 sets).
func _stronger_seed_wins(teams: Array) -> Callable:
	return func(home: String, away: String, _key: String) -> Array:
		var home_wins := teams.find(home) < teams.find(away)
		var win := Vector2i(25, 20) if home_wins else Vector2i(20, 25)
		var loss := Vector2i(20, 25) if home_wins else Vector2i(25, 20)
		return [win, loss, win, win]

func _result(home: String, away: String, home_sets: int, away_sets: int, winner_points: int = 25, loser_points: int = 20) -> Dictionary:
	var sets: Array = []
	for _i in range(home_sets):
		sets.append(Vector2i(winner_points, loser_points))
	for _i in range(away_sets):
		sets.append(Vector2i(loser_points, winner_points))
	return {"home": home, "away": away, "sets": sets}

func _row(team: String) -> Dictionary:
	return {"team": team}

static func _order(table: Array) -> Array:
	var teams: Array = []
	for row in table:
		teams.append(row["team"])
	return teams
