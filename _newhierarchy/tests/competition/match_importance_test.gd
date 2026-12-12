extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E5/A3.2: how much a match matters (MatchImportance), on hand-built tables.

## A ranked table of `points` (best first), every club having played `played`.
func _table(points: Array, played: int) -> Array:
	var rows: Array = []
	for i in range(points.size()):
		rows.append({"team": "c%d" % i, "rank": i + 1, "played": played, "match_points": points[i]})
	return rows

func test_knockouts_matter_more_near_the_final() -> void:
	check_eq(MatchImportance.cup(0), 1.0, "a cup final matters fully")
	check(MatchImportance.cup(1) < MatchImportance.cup(0) and MatchImportance.cup(3) < MatchImportance.cup(1), "earlier rounds less")
	check_eq(MatchImportance.cup(10), MatchImportance.CUP_MIN, "never below the floor")
	check_eq(MatchImportance.playoff(0), 1.0, "a play-off final matters fully")
	check(MatchImportance.playoff(2) > MatchImportance.cup(2), "play-offs matter more than a cup's early rounds")

func test_the_league_table() -> void:
	# Twelve clubs, double round robin (22 games), eight in the play-offs, two go down.
	var lines := MatchImportance.league_lines(12, 8, 0, 2)
	check_eq(lines.size(), 3, "top seed, play-offs and relegation (no promotion in the top tier)")
	var early := _table([3, 3, 3, 3, 3, 3, 0, 0, 0, 0, 0, 0], 1)
	var first := MatchImportance.league(_table([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0), "c5", 22, lines)
	check_eq(first, MatchImportance.LEAGUE_EARLY, "the season's first match")
	check(MatchImportance.league(early, "c5", 22, lines) < 0.45, "early on, little more")
	# Two games left (20 played): a tight relegation race, a dead rubber in mid-table.
	var late := _table([55, 50, 45, 44, 40, 38, 36, 34, 33, 20, 19, 18], 20)
	var relegation := MatchImportance.league(late, "c10", 22, lines)
	check(relegation > 0.8, "fighting to stay up with two games left: %.2f" % relegation)
	var playoff_line := MatchImportance.league(late, "c7", 22, lines)
	check(playoff_line > 0.8, "a point above the play-off line: %.2f" % playoff_line)
	check_eq(MatchImportance.league(late, "c3", 22, lines), MatchImportance.DEAD_RUBBER, "safe in the play-offs, out of first place's reach: nothing left")
	check_eq(MatchImportance.league(late, "c11", 22, lines) > MatchImportance.DEAD_RUBBER, true, "two points from safety still counts")
	var down := _table([55, 50, 45, 44, 40, 38, 36, 34, 33, 30, 19, 4], 20)
	check_eq(MatchImportance.league(down, "c11", 22, lines), MatchImportance.DEAD_RUBBER, "already relegated: a dead rubber")
	check_eq(MatchImportance.league(late, "c0", 22, lines) > MatchImportance.DEAD_RUBBER, true, "first place still open")
	# Promotion in a lower tier, no play-offs: first place is the title.
	var lower := MatchImportance.league_lines(10, 0, 2, 2)
	check_eq(lower[0]["weight"], MatchImportance.LINE_TITLE, "the title without play-offs")
	var race := _table([40, 38, 37, 20, 18, 17, 16, 15, 14, 13], 16)
	check(MatchImportance.league(race, "c2", 18, lower) > 0.8, "a point off promotion with two games left")
