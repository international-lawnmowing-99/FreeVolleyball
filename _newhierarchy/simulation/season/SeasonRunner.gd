class_name SeasonRunner
extends RefCounted

## One domestic season for every nation in a generated world (C3): each league tier plays
## its format (C2), each nation plays a cup, tables and champions are recorded, and clubs
## move up and down between tiers.
##
## Matches are played by a `play` Callable(home id, away id, game key) -> set scores, as in
## CompetitionRunner: detailed_play() uses MatchSimulation, quick_play() the fast
## QuickMatchModel (M11), and policy_play() mixes them as decided on 2026-12-02: full
## detail only for the leagues (and cup matches) of human managers' clubs.
##
## Not on the calendar yet: matches have no dates (C1 can schedule the rounds once the
## world loop exists).

## Per nation: {"leagues": [{"league", "champion", "table", "ranking", "results"}],
## "cup": {"champion", "results"}, "promoted": [...], "relegated": [...]}.
var outcomes: Dictionary = {}

## Plays the season for the world's nations (all, or `nation_ids`). With `parallel`, each
## league's round robin plays on the WorkerThreadPool (P2); results are the same either way.
func run(world: SimulationWorldState, play: Callable, nation_ids: Array = [], parallel: bool = false) -> Dictionary:
	outcomes.clear()
	var was_parallel := CompetitionRunner.parallel_round_robins
	CompetitionRunner.parallel_round_robins = parallel
	var ids: Array = world.leagues_by_nation.keys()
	ids.sort()
	for nation_id in ids:
		if not nation_ids.is_empty() and not nation_ids.has(nation_id):
			continue
		outcomes[nation_id] = _run_nation(world, nation_id, play)
	CompetitionRunner.parallel_round_robins = was_parallel
	return outcomes

func _run_nation(world: SimulationWorldState, nation_id: String, play: Callable) -> Dictionary:
	var leagues: Array = world.leagues_by_nation[nation_id]
	var outcome := {"leagues": [], "promoted": [], "relegated": []}
	var tables: Array = []
	for league in leagues:
		var ids: Array = []
		for club in league.clubs:
			ids.append(club.id)
		var run := CompetitionRunner.run(league.format, ids, play)
		var table: Array = run["stages"][0]["tables"][0]
		tables.append(table)
		outcome["leagues"].append({"league": league.id, "champion": run["champion"], "table": table,
			"ranking": run["ranking"], "results": run["results"]})
	# The cup: every club of the nation, seeded by tier then by league finish.
	var seeded: Array = []
	for league_outcome in outcome["leagues"]:
		seeded.append_array(league_outcome["ranking"])
	var cup_format := CompetitionFormat.cup(leagues[0].format.rules_profile.gender)
	cup_format.rules_profile = leagues[0].format.rules_profile
	var cup := CompetitionRunner.run(cup_format, seeded, play)
	outcome["cup"] = {"champion": cup["champion"], "results": cup["results"]}
	_promote_and_relegate(world, leagues, tables, outcome)
	return outcome

## Moves clubs between tiers by their final tables (league finish, not play-offs).
func _promote_and_relegate(world: SimulationWorldState, leagues: Array, tables: Array, outcome: Dictionary) -> void:
	if leagues.size() < 2:
		return
	var places: int = leagues[0].promotion_places
	var new_tiers := Qualification.promote_and_relegate(tables, places, places)
	var by_id := {}
	for league in leagues:
		for club in league.clubs:
			by_id[club.id] = club
	for tier in range(leagues.size()):
		var league: LeagueData = leagues[tier]
		var old_ids := {}
		for club in league.clubs:
			old_ids[club.id] = true
		league.clubs.clear()
		for club_id in new_tiers[tier]:
			var club: ClubData = by_id[club_id]
			if club.tier > tier:
				outcome["promoted"].append(club_id)
			elif club.tier < tier:
				outcome["relegated"].append(club_id)
			club.tier = tier
			league.clubs.append(club)

## Every match in full detail, with match-local seeds (docs/technical-notes.md §1). Each AI
## club plays the system its manager keeps for the opponent, if any (G4.4).
static func detailed_play(world: SimulationWorldState, season_seed: int, on_played: Callable = Callable()) -> Callable:
	var teams := {}
	for club in world.clubs:
		teams[club.id] = club.team
	var rules: RulesProfile = RulesProfile.for_gender(world.generation_settings.gender if world.generation_settings != null else RulesProfile.Gender.MEN)
	# G4.4: an AI manager's system kept for the opponent, read when each match is played.
	var team_for := func(club_id: String, opponent_id: String, team: TeamData) -> TeamData:
		return ManagerData.team_for_match(world, club_id, opponent_id, team)
	return CompetitionRunner.simulated_play(teams, rules, season_seed, on_played, team_for)

## The quick model (M11) for every match: seeded per game, deterministic.
## M11b: a match of a club in `watched` (club id -> true, read when each match is played)
## also counts a box score (QuickMatchModel.play_result, the same score) and hands it to
## `on_result` (home id, away id, game key, MatchResult), maybe on a worker thread.
static func quick_play(world: SimulationWorldState, season_seed: int, watched: Dictionary = {}, on_result: Callable = Callable()) -> Callable:
	var teams := {}
	for club in world.clubs:
		teams[club.id] = club.team
	var rules: RulesProfile = RulesProfile.for_gender(world.generation_settings.gender if world.generation_settings != null else RulesProfile.Gender.MEN)
	return func(home: String, away: String, game_key: String) -> Array:
		var match_seed := absi(hash("%d|%s" % [season_seed, game_key]))
		if on_result.is_valid() and (watched.has(home) or watched.has(away)):
			var result := QuickMatchModel.play_result(teams[home], teams[away], rules, match_seed)
			on_result.call(home, away, game_key, result)
			return Array(result.set_scores)
		return QuickMatchModel.play(teams[home], teams[away], rules, match_seed)

## The world's play policy (decision 2026-12-02): every match in a league that has a human
## manager's club, and any match a human manager's club plays (cups), in full detail; every
## other match with the quick model.
## G3: `on_played` goes to every detailed match (simulated_play). M11b: a quick match of a
## club in `scouted` (club id -> true, read when each match is played, so it can change
## during the season: the clubs a human manager's scouts follow) counts a box score for
## `on_quick_result` (quick_play's `on_result`), so scouted clubs no longer need detail.
static func policy_play(world: SimulationWorldState, season_seed: int, scouted: Dictionary = {}, on_played: Callable = Callable(),
		on_quick_result: Callable = Callable()) -> Callable:
	var detailed := detailed_play(world, season_seed, on_played)
	var quick := quick_play(world, season_seed, scouted, on_quick_result)
	var in_detail := {}
	for nation_id in world.leagues_by_nation:
		for league in world.leagues_by_nation[nation_id]:
			var watched := false
			for club in league.clubs:
				watched = watched or club.team.is_human
			if watched:
				for club in league.clubs:
					in_detail[club.id] = true
	var human := {}
	for club in world.clubs:
		if club.team.is_human:
			human[club.id] = true
	return func(home: String, away: String, game_key: String) -> Array:
		if (in_detail.has(home) and in_detail.has(away)) or human.has(home) or human.has(away):
			return detailed.call(home, away, game_key)
		return quick.call(home, away, game_key)
