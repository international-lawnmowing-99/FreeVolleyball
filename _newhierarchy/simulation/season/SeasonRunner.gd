class_name SeasonRunner
extends RefCounted

## One domestic season for every nation in a generated world (C3): each league tier plays
## its format (C2), each nation plays a cup, tables and champions are recorded, and clubs
## move up and down between tiers.
##
## Matches are played by a `play` Callable(home id, away id, game key) -> set scores, as in
## CompetitionRunner: detailed_play() uses MatchSimulation for every match (decision 4),
## which is far too slow for a whole world today (see tools/season/run_season.gd);
## rating_play() is a quick stand-in from squad strength for tests and previews until P2
## or M11 make the full season affordable.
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

## Every match in full detail, with match-local seeds (ROADMAP 8.1).
static func detailed_play(world: SimulationWorldState, season_seed: int) -> Callable:
	var teams := {}
	for club in world.clubs:
		teams[club.id] = club.team
	var rules: RulesProfile = RulesProfile.for_gender(world.generation_settings.gender if world.generation_settings != null else RulesProfile.Gender.MEN)
	return CompetitionRunner.simulated_play(teams, rules, season_seed)

## A quick stand-in for tests and previews: each set is won by the stronger squad with a
## chance from the gap in squad strength (WorldGenerator.overall of the best seven), with
## plausible set scores. Seeded per game, so it is deterministic. Not a match model.
static func rating_play(world: SimulationWorldState, season_seed: int) -> Callable:
	var strength := {}
	for club in world.clubs:
		var players: Array = club.team.matchPlayers.duplicate()
		players.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool: return WorldGenerator.overall(x) > WorldGenerator.overall(y))
		var total := 0.0
		for athlete in players.slice(0, 7):
			total += WorldGenerator.overall(athlete)
		strength[club.id] = total / maxf(1.0, minf(7.0, players.size()))
	return func(home: String, away: String, game_key: String) -> Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(hash("%d|%s" % [season_seed, game_key]))
		var chance := 1.0 / (1.0 + exp(-(float(strength[home]) - float(strength[away])) / 4.0))
		var sets: Array = []
		var won := Vector2i.ZERO
		while won.x < 3 and won.y < 3:
			var deciding := won.x == 2 and won.y == 2
			var target := 15 if deciding else 25
			var loser_points := rng.randi_range(target - 12, target - 2)
			if rng.randf() < chance:
				sets.append(Vector2i(target, loser_points))
				won.x += 1
			else:
				sets.append(Vector2i(loser_points, target))
				won.y += 1
		return sets
