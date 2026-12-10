class_name CompetitionSummary
extends RefCounted

## A finished competition's tables and bracket, small enough to keep in a circuit's history
## and its save (G6.1): plain strings and ints only. CompetitionRunner's outcome holds every
## result, which a season of club and international competitions can't afford to keep.
##
## compact(outcome) gives [stage], each {"type": "pools" | "round_robin" | "knockout", …}:
## - pools and round robins: "tables", one per pool, of rows
##   {"team", "played", "wins", "losses", "points", "sets_won", "sets_lost"} in finishing order,
##   and for the VNL's weekly pools (C5.3) "weeks", [week][pool] -> team ids;
## - knockouts: "rounds", each a list of ties {"home", "away", "winner", "games"} in bracket
##   order, where "games" is each game's score from the first-named team's side ("3-1");
##   then a "third place" tie, if one was played, under "third_place".

static func compact(outcome: Dictionary) -> Array:
	var stages: Array = []
	for stage in outcome.get("stages", []):
		var kind := str(stage.get("type", ""))
		if kind == "pools" or kind == "round_robin":
			var tables: Array = []
			for table in stage.get("tables", []):
				var rows: Array = []
				for row in table:
					rows.append({"team": str(row["team"]), "played": int(row["played"]), "wins": int(row["wins"]),
						"losses": int(row["losses"]), "points": int(row["match_points"]), "sets_won": int(row["sets_won"]),
						"sets_lost": int(row["sets_lost"])})
				tables.append(rows)
			var compact_stage := {"type": kind, "tables": tables}
			if stage.has("weeks"):
				# C5.3: the VNL's weekly pools, [week][pool] -> team ids.
				compact_stage["weeks"] = (stage["weeks"] as Array).duplicate(true)
			stages.append(compact_stage)
		elif kind == "knockout":
			stages.append(_knockout(stage.get("results", [])))
	return stages

## Rounds of ties from a knockout stage's results ("round N game G" and "third place").
static func _knockout(results: Array) -> Dictionary:
	var rounds: Array = []
	var ties_by_round: Array = []  # per round: pair key -> tie
	var third_place := {}
	for result in results:
		var label := str(result.get("round", ""))
		var home := str(result["home"])
		var away := str(result["away"])
		var score := _score(result.get("sets", []))
		if label == "third place":
			third_place = {"home": home, "away": away, "winner": home if score.x > score.y else away,
				"games": ["%d-%d" % [score.x, score.y]]}
			continue
		var round_index := SeasonSchedule.round_number(result) - 1
		while rounds.size() <= round_index:
			rounds.append([])
			ties_by_round.append({})
		var pair := [home, away]
		pair.sort()
		var key := "|".join(pair)
		var ties: Dictionary = ties_by_round[round_index]
		if not ties.has(key):
			# The first game's home team names the tie.
			ties[key] = {"home": home, "away": away, "winner": "", "games": [], "wins": {home: 0, away: 0}}
			rounds[round_index].append(ties[key])
		var tie: Dictionary = ties[key]
		var first_home := home == str(tie["home"])
		tie["games"].append("%d-%d" % [score.x, score.y] if first_home else "%d-%d" % [score.y, score.x])
		var game_winner := home if score.x > score.y else away
		tie["wins"][game_winner] = int(tie["wins"][game_winner]) + 1
	for round_ties in rounds:
		for tie in round_ties:
			var wins: Dictionary = tie["wins"]
			tie["winner"] = tie["home"] if int(wins[tie["home"]]) > int(wins[tie["away"]]) else tie["away"]
			tie.erase("wins")
	var stage := {"type": "knockout", "rounds": rounds}
	if not third_place.is_empty():
		stage["third_place"] = third_place
	return stage

static func _score(sets: Array) -> Vector2i:
	var home := 0
	var away := 0
	for set_score in sets:
		if set_score.x > set_score.y:
			home += 1
		else:
			away += 1
	return Vector2i(home, away)
