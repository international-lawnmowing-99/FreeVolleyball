class_name CompetitionRunner
extends RefCounted

## Plays a CompetitionFormat from start to finish (C2). Matches are played by `play`, a
## Callable(home: String, away: String, game_key: String) -> Array of Vector2i set scores,
## so tests can use made-up results and C3 can use MatchSimulation (simulated_play()).
## Team ids are strings; the order of `teams` is the seeding.
##
## Returns {"results": every result in order, "stages": [per-stage output], "ranking":
## final order (champion first), "champion": id}. A result is the plain data Standings
## reads, plus "stage" and "round".

static func run(format: CompetitionFormat, teams: Array, play: Callable) -> Dictionary:
	var results: Array = []
	var stages: Array = []
	var participants: Array = teams.duplicate()
	# Teams knocked out so far, best last-eliminated first (prepended stage by stage).
	var eliminated_by_stage: Array = []
	var ranking: Array = []
	for stage_index in range(format.stages.size()):
		var stage: Dictionary = format.stages[stage_index]
		var output: Dictionary
		match str(stage.get("type", "")):
			"round_robin":
				output = _round_robin(format, stage, stage_index, participants, play)
			"pools":
				output = _pools(format, stage, stage_index, participants, play)
			"knockout":
				# After pools, the first round keeps teams from the same pool apart (C2.1).
				var pool_of := _pool_of(stages.back()) if not stages.is_empty() else {}
				output = _knockout(stage, stage_index, participants, play, pool_of)
			_:
				push_error("CompetitionRunner: unknown stage type '%s'" % str(stage.get("type", "")))
				return {}
		results.append_array(output["results"])
		stages.append(output)
		eliminated_by_stage.push_front(output["eliminated"])
		participants = output["through"]
		ranking = output["ranking"]
	# The last stage ranks its teams; everyone knocked out earlier follows, later stages first.
	var final_ranking: Array = ranking.duplicate()
	for group in eliminated_by_stage.slice(1):
		for team in group:
			if not final_ranking.has(team):
				final_ranking.append(team)
	return {"results": results, "stages": stages, "ranking": final_ranking,
		"champion": final_ranking[0] if not final_ranking.is_empty() else ""}

## A `play` Callable backed by MatchSimulation: each match has its own seed from the
## competition seed and the game key (docs/technical-notes.md §1: match-local seeds), and plays under
## the format's RulesProfile.
## `on_played` (optional) is called with (home, away, game key, the MatchSimulation) once
## each match ends, possibly on a worker thread (G3's scouting counts touches with it).
## `team_for` (club id, opponent id, team) -> TeamData, if given, says which team a club sends
## out against that opponent (G4.4: an AI manager's system kept for them,
## ManagerData.team_for_match); it may be called on a worker thread.
static func simulated_play(teams_by_id: Dictionary, rules: RulesProfile, competition_seed: int, on_played: Callable = Callable(),
		team_for: Callable = Callable()) -> Callable:
	return func(home: String, away: String, game_key: String) -> Array:
		var match_seed := absi(hash("%d|%s" % [competition_seed, game_key])) % 2147483647
		var home_team: TeamData = teams_by_id[home]
		var away_team: TeamData = teams_by_id[away]
		if team_for.is_valid():
			home_team = team_for.call(home, away, home_team)
			away_team = team_for.call(away, home, away_team)
		var sim := MatchSimulation.new(home_team, away_team, match_seed, null, rules)
		sim.record_detail = false  # nobody watches a background match (P2)
		sim.play_match()
		if on_played.is_valid():
			on_played.call(home, away, game_key, sim)
		var sets: Array = []
		for set_score in sim.score.previous_set_scores:
			sets.append(Vector2i(int(set_score[sim.team_a]), int(set_score[sim.team_b])))
		return sets

static func _key(stage_index: int, round_label: String, home: String, away: String) -> String:
	return "s%d|%s|%s|%s" % [stage_index, round_label, home, away]

static func _play(play: Callable, home: String, away: String, stage_index: int, round_label: String) -> Dictionary:
	var key := _key(stage_index, round_label, home, away)
	var sets: Array = play.call(home, away, key)
	return {"home": home, "away": away, "sets": sets, "stage": stage_index, "round": round_label}

## Plays `games` ([home, away, game key] each) on the WorkerThreadPool (P2) and returns a
## Callable answering from those results, falling back to `play` for anything else. The
## games must be independent: each has its own seed, so the results don't depend on which
## thread plays them or in what order.
static func prefetched(play: Callable, games: Array) -> Callable:
	var results: Array = []
	results.resize(games.size())
	var task := func(index: int) -> void:
		var game: Array = games[index]
		results[index] = play.call(game[0], game[1], game[2])
	var group := WorkerThreadPool.add_group_task(task, games.size(), -1, true, "competition games")
	WorkerThreadPool.wait_for_group_task_completion(group)
	var by_key := {}
	for i in range(games.size()):
		by_key[games[i][2]] = results[i]
	return func(home: String, away: String, key: String) -> Array:
		return by_key[key] if by_key.has(key) else play.call(home, away, key)

## Whether round robins play their games in parallel (P2). Only for `play` Callables that
## are safe to call from several threads at once, like simulated_play().
static var parallel_round_robins: bool = false

static func _round_robin(format: CompetitionFormat, stage: Dictionary, stage_index: int, teams: Array, play: Callable) -> Dictionary:
	var results: Array = []
	# Each round's [home, away, round label] games, in the order they are played.
	var games_by_round: Array = []
	# C5.3: the VNL's weeks of pools of six, when the stage asks for them and the teams fit.
	var weeks := Fixtures.weekly_pools(teams) if bool(stage.get("weekly_pools", false)) else []
	if not weeks.is_empty():
		for week_index in range(weeks.size()):
			var pools: Array = weeks[week_index]
			for round_index in range(Fixtures.POOL_OF_SIX_ROUNDS.size()):
				# Round numbers run on through the weeks (1–12), so a round is one slot.
				var number: int = week_index * Fixtures.POOL_OF_SIX_ROUNDS.size() + round_index + 1
				var games: Array = []
				for pool_index in range(pools.size()):
					for pair in Fixtures.pool_of_six_rounds(pools[pool_index])[round_index]:
						games.append([pair[0], pair[1], "week %d pool %s round %d" % [week_index + 1,
							char(65 + pool_index), number]])
				games_by_round.append(games)
	else:
		var rounds := Fixtures.round_robin(teams, bool(stage.get("double", false)))
		# A partial round robin (the VNL's twelve matches each of seventeen opponents, when it
		# hasn't eighteen teams): the first `rounds` rounds, in which every team still plays
		# once a round.
		if int(stage.get("rounds", 0)) > 0:
			rounds = rounds.slice(0, int(stage["rounds"]))
		for round_index in range(rounds.size()):
			var games: Array = []
			for pair in rounds[round_index]:
				games.append([pair[0], pair[1], "round %d" % (round_index + 1)])
			games_by_round.append(games)
	if parallel_round_robins:
		var keyed: Array = []
		for games in games_by_round:
			for game in games:
				keyed.append([game[0], game[1], _key(stage_index, game[2], game[0], game[1])])
		play = prefetched(play, keyed)
	for games in games_by_round:
		for game in games:
			results.append(_play(play, game[0], game[1], stage_index, game[2]))
	var table := Standings.compute(teams, results, format.points_rule, format.tiebreakers)
	var order: Array = []
	for row in table:
		order.append(row["team"])
	var advance := int(stage.get("advance", 0))
	if advance <= 0 or advance > order.size():
		advance = order.size()
	var through := order.slice(0, advance)
	var eliminated := order.slice(advance)
	# A host guaranteed a place (the VNL Final Eight's) takes the last one if it finished
	# outside them.
	var host := str(stage.get("host", ""))
	if host != "" and eliminated.has(host):
		eliminated.erase(host)
		eliminated.push_front(through.pop_back())
		through.append(host)
	var output := {"type": "round_robin", "results": results, "tables": [table], "ranking": order,
		"through": through, "eliminated": eliminated}
	if not weeks.is_empty():
		output["weeks"] = weeks
	return output

static func _pools(format: CompetitionFormat, stage: Dictionary, stage_index: int, teams: Array, play: Callable) -> Dictionary:
	var pools := Fixtures.serpentine(teams, int(stage.get("pools", 2)))
	var results: Array = []
	var tables: Array = []
	for pool_index in range(pools.size()):
		var pool: Array = pools[pool_index]
		var rounds := Fixtures.round_robin(pool, bool(stage.get("double", false)))
		var pool_results: Array = []
		for round_index in range(rounds.size()):
			for pair in rounds[round_index]:
				pool_results.append(_play(play, pair[0], pair[1], stage_index,
					"pool %s round %d" % [char(65 + pool_index), round_index + 1]))
		results.append_array(pool_results)
		tables.append(Standings.compute(pool, pool_results, format.points_rule, format.tiebreakers))
	var through := Qualification.top_of_pools(tables, int(stage.get("advance_per_pool", 2)))
	var best_count := int(stage.get("best_count", 0))
	if best_count > 0:
		var best := Qualification.best_of_rank(tables, int(stage.get("best_of_rank", 3)), format.tiebreakers)
		through.append_array(best.slice(0, best_count))
	# Everyone, ranked by place in pool and then across pools per match.
	var ranking: Array = []
	var deepest := 0
	for table in tables:
		deepest = maxi(deepest, table.size())
	for place in range(1, deepest + 1):
		for team in Qualification.best_of_rank(tables, place, format.tiebreakers):
			ranking.append(team)
	var eliminated: Array = []
	for team in ranking:
		if not through.has(team):
			eliminated.append(team)
	return {"type": "pools", "results": results, "tables": tables, "pools": pools,
		"ranking": through + eliminated, "through": through, "eliminated": eliminated}

static func _knockout(stage: Dictionary, stage_index: int, teams: Array, play: Callable,
		pool_of: Dictionary = {}) -> Dictionary:
	var results: Array = []
	var pairs := Fixtures.knockout_first_round_apart(teams, pool_of) if not pool_of.is_empty() \
		else Fixtures.knockout_first_round(teams)
	var round_number := 0
	var semi_losers: Array = []
	var losers_by_round: Array = []  # each round's losers, in seeding order
	var finalist := ""
	var champion := ""
	while true:
		round_number += 1
		var winners: Array = []
		var losers: Array = []
		var best_of := _best_of(stage, round_number)
		for pair in pairs:
			if str(pair[0]).is_empty() or str(pair[1]).is_empty():
				winners.append(pair[1] if str(pair[0]).is_empty() else pair[0])  # a bye
				continue
			var series := Series.new(pair[0], pair[1], best_of)
			var game := 0
			while not series.is_over():
				game += 1
				var home_away := series.next_game()
				var result := _play(play, home_away[0], home_away[1], stage_index, "round %d game %d" % [round_number, game])
				series.add_result(result)
				results.append(result)
			winners.append(series.winner())
			losers.append(series.loser())
		if pairs.size() == 2:
			semi_losers = losers.duplicate()
		if winners.size() == 1:
			champion = winners[0]
			finalist = losers[0] if not losers.is_empty() else ""
			break
		losers_by_round.push_front(losers)
		pairs = Fixtures.next_round(winners)
	var ranking: Array = [champion]
	if not finalist.is_empty():
		ranking.append(finalist)
	if bool(stage.get("third_place", false)) and semi_losers.size() == 2:
		var bronze := Series.new(semi_losers[0], semi_losers[1], 1)
		var result := _play(play, semi_losers[0], semi_losers[1], stage_index, "third place")
		bronze.add_result(result)
		results.append(result)
		ranking.append(bronze.winner())
		ranking.append(bronze.loser())
	for losers in losers_by_round:
		for team in _in_seed_order(losers, teams):
			if not ranking.has(team):
				ranking.append(team)
	return {"type": "knockout", "results": results, "ranking": ranking, "through": [champion],
		"eliminated": ranking.slice(1)}

## Team -> pool index from a pools stage's output, empty for any other stage.
static func _pool_of(output: Dictionary) -> Dictionary:
	var pool_of := {}
	if str(output.get("type", "")) != "pools":
		return pool_of
	var pools: Array = output.get("pools", [])
	for index in range(pools.size()):
		for team in pools[index]:
			pool_of[team] = index
	return pool_of

static func _best_of(stage: Dictionary, round_number: int) -> int:
	var value: Variant = stage.get("best_of", 1)
	if value is Array:
		var by_round: Array = value
		return int(by_round[mini(round_number - 1, by_round.size() - 1)]) if not by_round.is_empty() else 1
	return int(value)

static func _in_seed_order(group: Array, seeded: Array) -> Array:
	var ordered := group.duplicate()
	ordered.sort_custom(func(a: String, b: String) -> bool: return seeded.find(a) < seeded.find(b))
	return ordered
