class_name Qualification
extends RefCounted

## Who goes through (C2): the top places of each pool, the best teams of a given place
## across pools (best third places), and promotion and relegation between league tiers.

## The teams that finished `rank` in their pools, best first, compared per match so pools
## of different sizes are fair. `tables` are Standings.compute() results.
static func best_of_rank(tables: Array, rank: int, tiebreakers: Array[String]) -> Array:
	var rows: Array = []
	for table in tables:
		for row in table:
			if int(row["rank"]) == rank:
				rows.append(Standings.per_match(row))
	var keys: Array[String] = []
	for key in tiebreakers:
		if key != "head_to_head":
			keys.append(key)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		for key in keys:
			var x := float(a.get(key, 0.0))
			var y := float(b.get(key, 0.0))
			if not is_equal_approx(x, y):
				return x > y
		return str(a["team"]) < str(b["team"]))
	var teams: Array = []
	for row in rows:
		teams.append(row["team"])
	return teams

## The top `count` of each pool's table, in order: all the winners, then all the runners-up.
static func top_of_pools(tables: Array, count: int) -> Array:
	var teams: Array = []
	for place in range(count):
		for table in tables:
			if place < table.size():
				teams.append(table[place]["team"])
	return teams

## Promotion and relegation between tiers (tier 0 is the top). `tables` are the final
## tables per tier; the bottom `down` of each tier swap with the top `up` of the tier
## below (`up` and `down` are usually equal). Returns the new team lists per tier.
static func promote_and_relegate(tables: Array, up: int, down: int) -> Array:
	var tiers: Array = []
	for table in tables:
		var teams: Array = []
		for row in table:
			teams.append(row["team"])
		tiers.append(teams)
	var result: Array = []
	for i in range(tiers.size()):
		result.append([])
	for i in range(tiers.size()):
		var teams: Array = tiers[i]
		var keep_from := 0 if i == 0 else up
		var keep_to := teams.size() if i == tiers.size() - 1 else teams.size() - down
		for j in range(teams.size()):
			if j < keep_from:
				result[i - 1].append(teams[j])
			elif j >= keep_to:
				result[i + 1].append(teams[j])
			else:
				result[i].append(teams[j])
	return result
