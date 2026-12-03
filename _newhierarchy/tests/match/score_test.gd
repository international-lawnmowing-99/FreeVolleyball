extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Score: the set and match rules (sets to 25, fifth set to 15, win by 2, best of five).

func _teams() -> Array[TeamData]:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	return [a, b]

func _award(score: Score, team: TeamData, count: int) -> Dictionary:
	var last: Dictionary = {}
	for i in range(count):
		last = score.award_point(team)
	return last

func test_set_needs_25_and_a_two_point_lead() -> void:
	var t := _teams()
	var score := Score.new(t[0], t[1])
	_award(score, t[1], 24)
	check_eq(_award(score, t[0], 24)["type"], "point", "24-24 is not over")
	check_eq(score.award_point(t[0])["type"], "point", "25-24 is not over")
	var won := score.award_point(t[0])
	check_eq([won["type"], won["winner"]], ["set_over", t[0]], "26-24 wins the set")
	check_eq(score.serialise()["previous_set_scores"], [{"a": 26, "b": 24}], "set recorded")
	check_eq(score.points[t[0]] + score.points[t[1]], 0, "points reset")

func test_fifth_set_goes_to_15_and_three_sets_win() -> void:
	var t := _teams()
	var score := Score.new(t[0], t[1])
	for winner in [t[0], t[1], t[0], t[1]]:
		_award(score, winner, 25)
	check_eq(_award(score, t[1], 14)["type"], "point", "14-0 in the fifth is not over")
	var won := score.award_point(t[1])
	check_eq([won["type"], won["winner"]], ["match_over", t[1]], "15-0 in the fifth wins the match")
	check_eq(score.get_match_winner(), t[1], "match winner")
	check_eq(score.serialise()["sets_won"], {"a": 2, "b": 3}, "sets won")
