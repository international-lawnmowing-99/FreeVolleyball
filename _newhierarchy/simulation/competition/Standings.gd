class_name Standings
extends RefCounted

## A table from match results (C2). Results are plain data:
##   {"home": team id, "away": team id, "sets": [Vector2i(home points, away points), …]}
## so a default (rule 6.4) is just a result with every set 0–25.
##
## Ranking applies the tie-breakers in order; each is data:
##   "wins", "match_points", "set_ratio", "point_ratio", "sets_won", "head_to_head"
## (head-to-head only separates exactly two teams, by their own match points between
## them). Teams still level keep their seeding order (the order `teams` is given in).

const TIEBREAKERS_FIVB: Array[String] = ["wins", "match_points", "set_ratio", "point_ratio", "head_to_head"]
const TIEBREAKERS_LEAGUE: Array[String] = ["match_points", "wins", "set_ratio", "point_ratio", "head_to_head"]

## Ranked rows: {"team", "rank", "played", "wins", "losses", "match_points", "sets_won",
## "sets_lost", "points_won", "points_lost", "set_ratio", "point_ratio"}.
static func compute(teams: Array, results: Array, points_rule: PointsRule,
		tiebreakers: Array[String] = TIEBREAKERS_FIVB) -> Array[Dictionary]:
	var rows := {}
	for team in teams:
		rows[team] = _empty_row(team)
	for result in results:
		var home: String = result["home"]
		var away: String = result["away"]
		if not rows.has(home) or not rows.has(away):
			continue
		var totals := totals_of(result)
		_add(rows[home], totals["home_sets"], totals["away_sets"], totals["home_points"], totals["away_points"], points_rule)
		_add(rows[away], totals["away_sets"], totals["home_sets"], totals["away_points"], totals["home_points"], points_rule)
	var ranked: Array[Dictionary] = []
	for team in teams:
		var row: Dictionary = rows[team]
		row["set_ratio"] = _ratio(row["sets_won"], row["sets_lost"])
		row["point_ratio"] = _ratio(row["points_won"], row["points_lost"])
		row["seed"] = ranked.size()
		ranked.append(row)
	# Head-to-head only separates two teams level on everything before it.
	var level_counts := {}
	for row in ranked:
		var key := _key_before_head_to_head(row, tiebreakers)
		level_counts[key] = int(level_counts.get(key, 0)) + 1
	for row in ranked:
		row["_level"] = int(level_counts[_key_before_head_to_head(row, tiebreakers)])
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _before(a, b, tiebreakers, results, points_rule))
	for row in ranked:
		row.erase("_level")
	for i in range(ranked.size()):
		ranked[i]["rank"] = i + 1
	return ranked

## Sets and points of one result: {"home_sets", "away_sets", "home_points", "away_points"}.
static func totals_of(result: Dictionary) -> Dictionary:
	var totals := {"home_sets": 0, "away_sets": 0, "home_points": 0, "away_points": 0}
	for set_score in result.get("sets", []):
		var score: Vector2i = set_score
		totals["home_points"] += score.x
		totals["away_points"] += score.y
		if score.x > score.y:
			totals["home_sets"] += 1
		elif score.y > score.x:
			totals["away_sets"] += 1
	return totals

## The winner of a result, or "" for a result with no winner yet.
static func winner_of(result: Dictionary) -> String:
	var totals := totals_of(result)
	if totals["home_sets"] == totals["away_sets"]:
		return ""
	return str(result["home"]) if totals["home_sets"] > totals["away_sets"] else str(result["away"])

static func loser_of(result: Dictionary) -> String:
	var won := winner_of(result)
	if won.is_empty():
		return ""
	return str(result["away"]) if won == str(result["home"]) else str(result["home"])

## A per-match view of a row, so teams from pools of different sizes can be compared
## (best third places): match points and wins per match, then the ratios.
static func per_match(row: Dictionary) -> Dictionary:
	var played := maxi(int(row.get("played", 0)), 1)
	var view := row.duplicate()
	for key in ["match_points", "wins", "sets_won"]:
		view[key] = float(row.get(key, 0)) / played
	return view

static func _before(a: Dictionary, b: Dictionary, tiebreakers: Array[String], results: Array, points_rule: PointsRule) -> bool:
	for key in tiebreakers:
		if key == "head_to_head":
			if int(a.get("_level", 0)) != 2:
				continue
			var edge := _head_to_head(str(a["team"]), str(b["team"]), results, points_rule)
			if edge != 0:
				return edge > 0
			continue
		var x: float = float(a.get(key, 0.0))
		var y: float = float(b.get(key, 0.0))
		if not is_equal_approx(x, y):
			return x > y
	return int(a.get("seed", 0)) < int(b.get("seed", 0))

static func _key_before_head_to_head(row: Dictionary, tiebreakers: Array[String]) -> String:
	var parts: Array = []
	for key in tiebreakers:
		if key == "head_to_head":
			break
		parts.append("%.6f" % float(row.get(key, 0.0)))
	return "|".join(parts)

## +1 if `a` took more match points than `b` in their matches against each other, −1 if
## fewer, 0 if level or they haven't met.
static func _head_to_head(a: String, b: String, results: Array, points_rule: PointsRule) -> int:
	var a_points := 0
	var b_points := 0
	for result in results:
		var home := str(result["home"])
		var away := str(result["away"])
		if not ((home == a and away == b) or (home == b and away == a)):
			continue
		var totals := totals_of(result)
		var a_home := home == a
		var a_sets: int = totals["home_sets"] if a_home else totals["away_sets"]
		var b_sets: int = totals["away_sets"] if a_home else totals["home_sets"]
		a_points += points_rule.points_for(a_sets, b_sets)
		b_points += points_rule.points_for(b_sets, a_sets)
	return signi(a_points - b_points)

static func _empty_row(team: String) -> Dictionary:
	return {"team": team, "rank": 0, "played": 0, "wins": 0, "losses": 0, "match_points": 0,
		"sets_won": 0, "sets_lost": 0, "points_won": 0, "points_lost": 0}

static func _add(row: Dictionary, sets_won: int, sets_lost: int, points_won: int, points_lost: int, points_rule: PointsRule) -> void:
	if sets_won == sets_lost:
		return
	row["played"] += 1
	if sets_won > sets_lost:
		row["wins"] += 1
	else:
		row["losses"] += 1
	row["match_points"] += points_rule.points_for(sets_won, sets_lost)
	row["sets_won"] += sets_won
	row["sets_lost"] += sets_lost
	row["points_won"] += points_won
	row["points_lost"] += points_lost

## A ratio where nothing lost counts as better than any finite ratio.
static func _ratio(won: int, lost: int) -> float:
	if lost == 0:
		return 1.0e9 + won if won > 0 else 0.0
	return float(won) / float(lost)
