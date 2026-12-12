class_name LiveSeason
extends RefCounted

## A domestic season played day by day (C3): every league tier and national cup is a
## CompetitionProgress, and only the next round slot of each is on the calendar. A match
## is played on its day, with the teams as they are that day (so a manager's tactics
## count from the next match), then the next slot is scheduled once the current one is
## complete: league rounds on Saturdays from the first Saturday of October, cup rounds on
## Wednesdays every three weeks from mid-October (SeasonSchedule's dates). `finish()` at the
## season's end gives SeasonRunner's outcome (tables, champions, promotion and relegation)
## and moves the clubs. With the same teams and play Callable the league results are the
## same as SeasonRunner's, since every match has its own seed from its game key. The cup is
## drawn before the season, seeded by tier and last season's finish, where SeasonRunner
## (which knows the league already) seeds it by this season's.

const EVENT_KIND := "season_match"

var world: SimulationWorldState
var year: int = 0
var play: Callable
var human_clubs: Array = []
## competition id -> CompetitionProgress
var progress: Dictionary = {}
## competition id -> {"nation", "kind" ("league"/"cup"), "tier", "pending", "last_day", "last_stage",
## and "regular_left" (a league's regular rounds still to schedule) or "total_rounds" (a cup's)}
var info: Dictionary = {}
## Nation id -> [Vector2i first and last day] when its league plays no round (C3.2 and C3.3,
## decisions 53 and 57: while one of its clubs plays a club competition). Set before start().
var paused: Dictionary = {}
## Nation id -> [Vector2i] when its cup plays no round (decision 57: the Club World
## Championship).
var cup_paused: Dictionary = {}

## Pauses from the season's drawn club competitions (ClubCircuit.draw()): each nation with a
## club in one pauses its league during it, and its cup too for the Club World Championship.
func pause_for(competitions: Array) -> void:
	for competition in competitions:
		for nation in competition["nations"]:
			if not paused.has(nation):
				paused[nation] = []
			paused[nation].append(competition["span"])
			if str(competition["id"]) == "club_world_championship":
				if not cup_paused.has(nation):
					cup_paused[nation] = []
				cup_paused[nation].append(competition["span"])
## Called with each match's event data (now with "sets") once it has been played, for the
## career's news.
var on_result: Callable
var _calendar: Calendar

## Puts every nation's season on `calendar`.
func start(calendar: Calendar, season_world: SimulationWorldState, season_year: int, play_callable: Callable,
		humans: Array = []) -> void:
	world = season_world
	year = season_year
	play = play_callable
	human_clubs = humans.duplicate()
	listen(calendar)
	var nation_ids: Array = world.leagues_by_nation.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		var leagues: Array = world.leagues_by_nation[nation_id]
		var seeded: Array = []
		for league in leagues:
			var ids: Array = league.clubs.map(func(club: ClubData) -> String: return club.id)
			seeded.append_array(ids)
			var double := bool(league.format.stages[0].get("double", true)) if not league.format.stages.is_empty() else true
			_add(league.id, league.format, ids, {"nation": nation_id, "kind": "league", "tier": league.tier,
				"regular_left": Fixtures.round_robin(ids, double).size()})
		var cup_format := CompetitionFormat.cup(leagues[0].format.rules_profile.gender)
		cup_format.rules_profile = leagues[0].format.rules_profile
		var cup_rounds := 0
		while (1 << cup_rounds) < seeded.size():
			cup_rounds += 1
		_add("%s-CUP" % nation_id, cup_format, seeded, {"nation": nation_id, "kind": "cup", "tier": -1,
			"total_rounds": cup_rounds})

## E6: the human managers' clubs changed mid-season (a new job): the matches already on the
## calendar stop the advance, and wait for their match day, by the new list.
func set_human_clubs(humans: Array) -> void:
	human_clubs = humans.duplicate()
	if _calendar == null:
		return
	for event in _calendar.pending_of(EVENT_KIND):
		var data: Dictionary = event["data"]
		event["stop"] = human_clubs.has(data["home"]) or human_clubs.has(data["away"])

func listen(calendar: Calendar) -> void:
	if _calendar != calendar:
		calendar.on(EVENT_KIND, _on_match)
		_calendar = calendar

## Uses `calendar` without listening on it: for an owner that forwards the match events
## itself (the career loop, which starts a new season each year on the same calendar).
func attach(calendar: Calendar) -> void:
	_calendar = calendar

## Plays a match event (what listening does); public for an owner that forwards events.
func play_event(event: Dictionary) -> void:
	_on_match(event, _calendar)

## A competition's table so far (its first stage), for the screens.
func table(competition_id: String) -> Array:
	var running: CompetitionProgress = progress.get(competition_id)
	if running == null:
		return []
	var regular := running.played().filter(func(r: Dictionary) -> bool: return int(r.get("stage", 0)) == 0)
	return Standings.compute(running.teams, regular, running.format.points_rule, running.format.tiebreakers)

## E5/A3.2: how much the match in `data` (a season_match event's) matters to `club_id`, 0–1
## (MatchImportance): a cup round by its distance from the final, a league's play-offs
## likewise, a regular-season match from the table. `tables` caches a competition's table
## for callers asking for many matches of one day.
func importance_for(data: Dictionary, club_id: String, tables: Dictionary = {}) -> float:
	var id := str(data.get("competition", ""))
	var running: CompetitionProgress = progress.get(id)
	if running == null:
		return MatchImportance.LEAGUE_EARLY
	var details: Dictionary = info[id]
	var stage := int(data.get("stage", 0))
	var round := SeasonSchedule.round_number(data)
	if str(details["kind"]) == "cup":
		return MatchImportance.cup(int(details.get("total_rounds", 1)) - round)
	var stages: Array[Dictionary] = running.format.stages
	if stage > 0:
		var best_of = stages[mini(stage, stages.size() - 1)].get("best_of", [])
		var rounds: int = (best_of as Array).size() if best_of is Array else 1
		return MatchImportance.playoff(rounds - round)
	if not tables.has(id):
		tables[id] = table(id)
	var rows: Array = tables[id]
	var teams := rows.size()
	var first: Dictionary = stages[0] if not stages.is_empty() else {}
	var games := (teams - 1) * (2 if bool(first.get("double", true)) else 1)
	var playoff_teams := int(first.get("advance", 0)) if stages.size() > 1 else 0
	var leagues: Array = world.leagues_by_nation.get(str(details.get("nation", "")), [])
	var tier := int(details.get("tier", 0))
	var places: int = (leagues[0] as LeagueData).promotion_places if leagues.size() > 1 else 0
	var lines := MatchImportance.league_lines(teams, playoff_teams, places if tier > 0 else 0,
		places if tier < leagues.size() - 1 else 0)
	return MatchImportance.league(rows, club_id, games, lines)

func is_finished() -> bool:
	for id in progress:
		if not (progress[id] as CompetitionProgress).is_finished():
			return false
	return true

## The season's end: anything left is played now, then SeasonRunner's outcome per nation is
## built and the clubs move between tiers. Returns the outcomes.
func finish() -> Dictionary:
	for id in progress:
		var running: CompetitionProgress = progress[id]
		while not running.is_finished():
			for fixture in running.next_fixtures():
				running.record(fixture["key"], play.call(fixture["home"], fixture["away"], fixture["key"]))
	var outcomes := {}
	var runner := SeasonRunner.new()
	var nation_ids: Array = world.leagues_by_nation.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		var leagues: Array = world.leagues_by_nation[nation_id]
		var outcome := {"leagues": [], "promoted": [], "relegated": []}
		var tables: Array = []
		for league in leagues:
			var run: Dictionary = (progress[league.id] as CompetitionProgress).outcome()
			var league_table: Array = run["stages"][0]["tables"][0]
			tables.append(league_table)
			outcome["leagues"].append({"league": league.id, "champion": run["champion"], "table": league_table,
				"ranking": run["ranking"], "results": run["results"]})
		var cup: Dictionary = (progress["%s-CUP" % nation_id] as CompetitionProgress).outcome()
		outcome["cup"] = {"champion": cup["champion"], "results": cup["results"]}
		runner._promote_and_relegate(world, leagues, tables, outcome)
		outcomes[nation_id] = outcome
	return outcomes

func _add(id: String, format: CompetitionFormat, teams: Array, details: Dictionary) -> void:
	progress[id] = CompetitionProgress.new(format, teams)
	details["pending"] = 0
	details["last_day"] = -1
	details["last_stage"] = -1
	info[id] = details
	_schedule_next(id)

## Puts the competition's next round slot on the calendar, on its date (SeasonSchedule's
## SuperLega-shaped season), never before today.
func _schedule_next(id: String) -> void:
	var fixtures: Array = (progress[id] as CompetitionProgress).next_fixtures()
	if fixtures.is_empty():
		return
	var details: Dictionary = info[id]
	var stage := int(fixtures[0].get("stage", 0))
	var day: int
	if str(details["kind"]) == "cup":
		day = SeasonSchedule.cup_slot_day(year, SeasonSchedule.round_number(fixtures[0]), int(details.get("total_rounds", 1)))
		day = SeasonSchedule.skip_cup_pauses(day, cup_paused.get(str(details.get("nation", "")), []))
	else:
		day = SeasonSchedule.league_slot_day(year, stage, int(details.get("last_day", -1)), int(details.get("last_stage", -1)),
			int(details.get("regular_left", 0)))
		day = SeasonSchedule.skip_pauses(day, paused.get(str(details.get("nation", "")), []), year, stage,
			int(details.get("regular_left", 0)))
		if stage == 0:
			details["regular_left"] = int(details.get("regular_left", 0)) - 1
	day = maxi(day, _calendar.today)
	details["last_day"] = day
	details["last_stage"] = stage
	details["pending"] = fixtures.size()
	for fixture in fixtures:
		var data: Dictionary = fixture.duplicate()
		data["competition"] = id
		data["day"] = day
		var stop: bool = human_clubs.has(fixture["home"]) or human_clubs.has(fixture["away"])
		_calendar.schedule(day, EVENT_KIND, data, [Calendar.FLAG_MATCHES], stop)

## A match on its day: played now, recorded, and once its slot is complete the next one is
## scheduled. The event's data gains the result for whoever listens after (the news).
func _on_match(event: Dictionary, _calendar_arg: Calendar) -> void:
	var data: Dictionary = event["data"]
	# E2: a league's late registrations play from their round; the squads change, so
	# whatever was played ahead goes (P2).
	if not world.late_registrations.is_empty() and Registrations.release(world, str(data["competition"]),
			int(data.get("stage", 0)), SeasonSchedule.round_number(data)):
		presimulated.clear()
	if hold_human_matches and (human_clubs.has(data["home"]) or human_clubs.has(data["away"])):
		# The manager's match waits for the match day (G5): played with play_awaiting().
		awaiting.append(data)
		return
	var key := str(data["key"])
	if presimulated.has(key):
		_prefetched[key] = presimulated[key]
		presimulated.erase(key)
	if parallel and not _prefetched.has(key):
		_prefetch_slot(str(data["competition"]))
	var sets: Array = _prefetched[key] if _prefetched.has(key) else play.call(data["home"], data["away"], key)
	_prefetched.erase(key)
	_play_and_record(data, sets)

## Whether a round's matches are played together on the WorkerThreadPool (P2) when its
## first one comes up. A round's clubs each play once, so the matches share no athletes;
## each has its own seed, so the results are the same either way. The detailed matches of
## the human club's league (decision 39) are what this speeds up.
var parallel: bool = false
## game key -> sets, for a round played ahead by `_prefetch_slot`.
var _prefetched: Dictionary = {}

## Plays every match of `competition_id`'s current round slot that isn't waiting for its
## manager, together, keeping the results for their events.
func _prefetch_slot(competition_id: String) -> void:
	var running: CompetitionProgress = progress.get(competition_id)
	if running == null:
		return
	var games: Array = []
	for fixture in running.next_fixtures():
		if hold_human_matches and (human_clubs.has(fixture["home"]) or human_clubs.has(fixture["away"])):
			continue
		if presimulated.has(fixture["key"]):
			_prefetched[fixture["key"]] = presimulated[fixture["key"]]
			presimulated.erase(fixture["key"])
			continue
		games.append([fixture["home"], fixture["away"], fixture["key"]])
	if games.size() < 2:
		return
	var ahead := CompetitionRunner.prefetched(play, games)
	for game in games:
		_prefetched[game[2]] = ahead.call(game[0], game[1], game[2])

## P2 (decision 63): results played ahead of their day on a background thread (CareerLoop's
## pre-simulation), game key -> sets. A match's result depends only on its key (its seed)
## and the two squads, so a result played early is the one the day would give, as long as
## nothing changed the squads since: the career clears this whenever a command could have.
## Not saved: a loaded career plays them again.
var presimulated: Dictionary = {}

## The matches worth playing ahead: those of the next `slots` round slots of every
## competition whose teams are certain (CompetitionProgress.upcoming), without the human
## clubs' and those already played ahead. [[home, away, key], …], soonest slots first.
func upcoming_games(slots: int) -> Array:
	var by_slot: Array = []
	for id in progress:
		var running: CompetitionProgress = progress[id]
		var seen: Array = []
		for fixture in running.upcoming(slots):
			if human_clubs.has(fixture["home"]) or human_clubs.has(fixture["away"]) or presimulated.has(fixture["key"]) \
					or _prefetched.has(fixture["key"]):
				continue
			var slot := SeasonSchedule.slot_key(fixture)
			if not seen.has(slot):
				seen.append(slot)
			while by_slot.size() <= seen.find(slot):
				by_slot.append([])
			by_slot[seen.find(slot)].append([fixture["home"], fixture["away"], fixture["key"]])
	var games: Array = []
	for slot_games in by_slot:
		games.append_array(slot_games)
	return games

## G5: when true, a human club's match isn't played when its day comes but waits in
## `awaiting` for the match day screen, which plays it (watched or not) and hands the result
## to `complete_awaiting()`.
var hold_human_matches: bool = false
var awaiting: Array = []

## Finishes the first waiting match with its result.
func complete_awaiting(sets: Array) -> Dictionary:
	if awaiting.is_empty():
		return {}
	var data: Dictionary = awaiting.pop_front()
	_play_and_record(data, sets)
	return data

func _play_and_record(data: Dictionary, sets: Array) -> void:
	var id := str(data["competition"])
	var running: CompetitionProgress = progress.get(id)
	if running == null:
		return
	running.record(data["key"], sets)
	data["sets"] = sets
	var details: Dictionary = info[id]
	details["pending"] = int(details["pending"]) - 1
	if int(details["pending"]) <= 0:
		_schedule_next(id)
	if on_result.is_valid():
		on_result.call(data)

## Plain data for a save: each competition's teams and results and its scheduling state.
func to_dict() -> Dictionary:
	var competitions := {}
	for id in progress:
		var running: CompetitionProgress = progress[id]
		competitions[id] = {"teams": running.teams.duplicate(), "results": running.results.duplicate(true),
			"info": (info[id] as Dictionary).duplicate()}
	return {"year": year, "human_clubs": human_clubs.duplicate(), "competitions": competitions,
		"hold_human_matches": hold_human_matches, "awaiting": awaiting.duplicate(true), "paused": _spans_to_data(paused),
		"cup_paused": _spans_to_data(cup_paused)}

static func _spans_to_data(spans: Dictionary) -> Dictionary:
	var out := {}
	for nation in spans:
		out[nation] = (spans[nation] as Array).map(func(span: Vector2i) -> Array: return [span.x, span.y])
	return out

static func _spans_from_data(data: Dictionary) -> Dictionary:
	var out := {}
	for nation in data:
		out[nation] = (data[nation] as Array).map(func(pair: Array) -> Vector2i: return Vector2i(int(pair[0]), int(pair[1])))
	return out

## Rebuilds a season saved with to_dict() over `season_world` (formats come from its leagues
## and the cup preset), listening on `calendar` (whose events were saved with it).
static func from_dict(data: Dictionary, season_world: SimulationWorldState, calendar: Calendar, play_callable: Callable,
		register: bool = true) -> LiveSeason:
	var season := LiveSeason.new()
	season.world = season_world
	season.year = int(data["year"])
	season.play = play_callable
	season.human_clubs = (data["human_clubs"] as Array).duplicate()
	season.hold_human_matches = bool(data.get("hold_human_matches", false))
	season.awaiting = (data.get("awaiting", []) as Array).duplicate(true)
	season.paused = _spans_from_data(data.get("paused", {}))
	season.cup_paused = _spans_from_data(data.get("cup_paused", {}))
	if register:
		season.listen(calendar)
	else:
		season.attach(calendar)
	var formats := {}
	for league in season_world.leagues:
		formats[league.id] = league.format
	for id in data["competitions"]:
		var entry: Dictionary = data["competitions"][id]
		var format: CompetitionFormat = formats.get(id)
		if format == null:
			var nation_leagues: Array = season_world.leagues_by_nation.get(str(entry["info"]["nation"]), [])
			var profile: RulesProfile = nation_leagues[0].format.rules_profile if not nation_leagues.is_empty() else RulesProfile.new()
			format = CompetitionFormat.cup(profile.gender)
			format.rules_profile = profile
		var running := CompetitionProgress.new(format, entry["teams"])
		running.results = (entry["results"] as Dictionary).duplicate(true)
		season.progress[id] = running
		season.info[id] = (entry["info"] as Dictionary).duplicate()
	return season

## Before any season has been played (a new career's first winter), the club competitions
## qualify from the order the world generated the clubs in: an outcome of the same shape as
## finish()'s, with each league's clubs in their current order.
static func preseason_outcomes(season_world: SimulationWorldState) -> Dictionary:
	var outcomes := {}
	for nation_id in season_world.leagues_by_nation:
		var leagues: Array = []
		for league in season_world.leagues_by_nation[nation_id]:
			var ids: Array = league.clubs.map(func(club: ClubData) -> String: return club.id)
			leagues.append({"league": league.id, "champion": ids[0] if not ids.is_empty() else "", "ranking": ids,
				"table": [], "results": []})
		outcomes[nation_id] = {"leagues": leagues, "cup": {"champion": leagues[0]["champion"] if not leagues.is_empty() else "",
			"results": []}, "promoted": [], "relegated": []}
	return outcomes
