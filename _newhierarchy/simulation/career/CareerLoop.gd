class_name CareerLoop
extends RefCounted

## The career's day-to-day loop (G2, headless core): a calendar from 1 July, each domestic
## season played on it day by day (LiveSeason), an inbox of news, and
## `continue_to_next_stop()` for the hub's "continue" button, which advances until a stop:
## a human club's match day or the season's end. At the season's end promotion and
## relegation are settled, the athletes' year is played (A4) and the next season begins.
## The hub's screens read `inbox`, `calendar` and `season`.
##
## The international year (C5) runs on the same calendar from May to September (and, in an
## Olympic year, the continental Olympic qualifiers in January, C5.2), each competition
## played on its first day (the VNL a week at a time, then its Final Eight, C5.3.1), and the
## continental club competitions and the Club
## World Championship (C4) in November and December, qualified from the season before.
##
## Every match is played on its day with the teams as they are then, so tactics set in the
## hub count from the next match (G5's match-day screen will add watching it). Seasons run
## 1 July to 30 June (a placeholder). News items are plain data with an English line for
## the debug views.

const SEASON_START := Vector2i(7, 1)
const SEASON_END := Vector2i(6, 30)

var world: SimulationWorldState
var calendar: Calendar
var season: LiveSeason
var inbox: Array[Dictionary] = []
var human_clubs: Array = []
var season_year: int = 0
var career_seed: int = 0
## Plays the human clubs' leagues in full detail (decision 39); off makes every match quick,
## for tests and previews.
var detailed_human_leagues: bool = true
## G5: the human club's matches wait for the match day screen (play_match_day) instead of
## being played when their day comes.
var hold_match_days: bool = true
var _rng := RandomNumberGenerator.new()
var _club_names: Dictionary = {}
var _start_day: int = 0
var _previous_outcomes: Dictionary = {}
## E6: the human manager (kept when they are between jobs, with no club).
var human_manager_id: String = ""
## E5/E6: club id -> the season's goal (SeasonGoals.goals_for; saves from before E5's goals
## have only "target", "size" and "text"), and club id -> the board's confidence in its
## manager (0..1).
var expectations: Dictionary = {}
var board_confidence: Dictionary = {}
## E6: clubs offering the human manager a job (club ids). After a sacking the manager must
## take one before the career goes on (`job_offers_required`); otherwise they are optional.
var job_offers: Array = []
var job_offers_required: bool = false
## G3: what the human manager knows of other clubs' players (counted in watched matches),
## and whether every rating is visible anyway.
var scouting := Scouting.new()
## G1 (e): the career's difficulty (Difficulty.Level), set before `start`: the human club's
## starting money and the board's patience with the human manager. Never read by a match.
var difficulty: int = Difficulty.Level.NORMAL
## P1.1, decision 56: the timelines of the human clubs' own matches played in detail, game key
## -> MatchTimeline.to_dict(), kept in the save for replays. Other matches aren't kept: a
## replay of one is played again from its seed and inputs while the sim version is current.
var replays: Dictionary = {}
## E2 (decision 60): AI clubs' bids for the human clubs' players, waiting for an answer:
## {"id", "club" (the human's), "buyer", "athlete", "fee", "wage", "closes" (the window's
## last day; the bid lapses after it)}. Raised when a window opens and a week before it shuts.
var pending_bids: Array[Dictionary] = []
var _next_bid: int = 1
## The clubs the scouts follow, as the play policy reads them (club id -> true): the same
## Dictionary for the whole career, refilled when the assignments change.
var _scouted_clubs: Dictionary = {}
## The clubs whose matches the manager's staff watch: the human clubs and the scouted ones
## (M11b: quick-model matches of these count a box score). Refilled with _scouted_clubs.
var _watched_clubs: Dictionary = {}
## game key -> a watched match's counts, made on worker threads (P2) and recorded with the
## result, in calendar order.
var _watched_lines: Dictionary = {}
var _watched_lock := Mutex.new()
## P6.1: game key -> the athletes a detailed match disqualified (Suspensions.disqualified),
## noted when it is played (maybe on a worker thread, under _watched_lock) and applied with
## its result. A match played ahead and thrown away notes again when it is played for real.
var _disqualified: Dictionary = {}
## E5/A3.2: club id -> how many starters its AI manager has rested before matches (a count
## for tools and tests; not saved). Hidden (seam 5).
var rests: Dictionary = {}
## A3b: game key -> a detailed match's injuries (Injuries.from_match), until its result.
var _match_injuries: Dictionary = {}
## P1: the match day being played rally by rally (begin_match_day's), kept for a save until
## finish_match_day; and a loaded save's half-played match (match_snapshot's), until
## resume_match_day rebuilds it.
var live_match: MatchSimulation
var saved_match: Dictionary = {}
var _live_key := ""

func start(career_world: SimulationWorldState, human_club_ids: Array, year: int, seed_value: int) -> void:
	world = career_world
	human_clubs = human_club_ids.duplicate()
	career_seed = seed_value
	_rng.seed = hash([seed_value, "career"])
	_sync_scouted_clubs()
	for club in world.clubs:
		_club_names[club.id] = club.name
		club.team.is_human = human_clubs.has(club.id)
		var manager := _manager_for(club.id)
		if manager != null and human_clubs.has(club.id):
			manager.is_human = true
			human_manager_id = manager.id
	_start_day = GameDate.from_ymd(year, SEASON_START.x, SEASON_START.y)
	calendar = Calendar.new(_start_day)
	_listen()
	if world.international_circuit == null:
		world.international_circuit = InternationalCircuit.new()
	if world.club_circuit == null:
		world.club_circuit = ClubCircuit.new()
	# E1/E3: every squad player on a contract, every club with its starting balance.
	Economy.ensure_contracts(world, year, _rng, true)
	_apply_start_money(year)
	# E3: every club's stadium and sponsor, made from the world's data.
	Stadium.ensure(world)
	Sponsors.ensure(world)
	# A3: a world made before brittleness gets it now.
	Injuries.ensure(world, _start_day)
	_start_season(year)

## G1 (e): the human clubs' starting balance scaled by the difficulty (Normal leaves it).
func _apply_start_money(year: int) -> void:
	var share := Difficulty.start_money(difficulty)
	if share == 1.0:
		return
	for club_id in human_clubs:
		var club := _club(str(club_id))
		if club != null:
			Ledger.open(club, snappedf(club.balance * share, 1000.0), year)

## The board's sacking threshold for `club_id`'s manager: the difficulty's for a human club.
func sack_below(club_id: String) -> float:
	return Difficulty.sack_below(difficulty) if human_clubs.has(club_id) else Board.SACK_BELOW

## Plain data for a save (P1): the calendar with every event still to come, the inbox,
## what has been revealed, and the loop's own random state.
func to_dict() -> Dictionary:
	_join_presimulation(true)
	var data := {"calendar": calendar.to_dict(), "inbox": inbox.duplicate(true), "human_clubs": human_clubs.duplicate(),
		"season_year": season_year, "career_seed": career_seed, "detailed_human_leagues": detailed_human_leagues, "hold_match_days": hold_match_days,
		"rng_state": _rng.state, "rng_seed": _rng.seed, "start_day": _start_day, "season": season.to_dict(),
		"previous_outcomes": _previous_outcomes.duplicate(true), "command_journal": command_journal.duplicate(true),
		"first_servers": first_servers.duplicate(), "match_systems": match_systems.duplicate(), "honours": honours.duplicate(true),
		"human_manager_id": human_manager_id, "expectations": expectations.duplicate(true),
		"board_confidence": board_confidence.duplicate(), "job_offers": job_offers.duplicate(),
		"job_offers_required": job_offers_required, "scouting": scouting.to_dict(), "replays": replays.duplicate(true),
		"pending_bids": pending_bids.duplicate(true), "next_bid": _next_bid,
		"live_match": match_snapshot(live_match) if live_match != null else saved_match.duplicate(true)}
	# G1 (e): only a career that isn't Normal says so; a save without it is Normal.
	if difficulty != Difficulty.Level.NORMAL:
		data["difficulty"] = difficulty
	return data

## The loop from `data` (to_dict's) over a loaded `career_world`.
static func from_dict(career_world: SimulationWorldState, data: Dictionary) -> CareerLoop:
	var loop := CareerLoop.new()
	loop.world = career_world
	loop.human_clubs = (data["human_clubs"] as Array).duplicate()
	loop.season_year = int(data["season_year"])
	loop.career_seed = int(data["career_seed"])
	loop.detailed_human_leagues = bool(data["detailed_human_leagues"])
	loop.hold_match_days = bool(data.get("hold_match_days", true))
	loop._rng.seed = int(data["rng_seed"])
	loop._rng.state = int(data["rng_state"])
	loop._start_day = int(data.get("start_day", 0))
	loop.inbox.assign((data["inbox"] as Array).duplicate(true))
	loop._previous_outcomes = (data["previous_outcomes"] as Dictionary).duplicate(true)
	loop.command_journal.assign(data.get("command_journal", []))
	loop.first_servers = (data.get("first_servers", {}) as Dictionary).duplicate()
	loop.match_systems = (data.get("match_systems", {}) as Dictionary).duplicate()
	loop.honours.assign(data.get("honours", []))
	loop.replays = (data.get("replays", {}) as Dictionary).duplicate(true)
	loop.pending_bids.assign(data.get("pending_bids", []))
	loop._next_bid = int(data.get("next_bid", 1))
	loop.human_manager_id = str(data.get("human_manager_id", ""))
	loop.expectations = (data.get("expectations", {}) as Dictionary).duplicate(true)
	loop.board_confidence = (data.get("board_confidence", {}) as Dictionary).duplicate()
	loop.job_offers = (data.get("job_offers", []) as Array).duplicate()
	loop.job_offers_required = bool(data.get("job_offers_required", false))
	loop.scouting = Scouting.from_dict(data.get("scouting", {}))
	loop.difficulty = Difficulty.from_value(data.get("difficulty", Difficulty.Level.NORMAL))
	loop._sync_scouted_clubs()
	loop.saved_match = (data.get("live_match", {}) as Dictionary).duplicate(true)
	if loop.human_manager_id == "" and not loop.human_clubs.is_empty():
		var manager := loop._manager_for(str(loop.human_clubs[0]))
		loop.human_manager_id = manager.id if manager != null else ""
	for club in career_world.clubs:
		loop._club_names[club.id] = club.name
	loop.calendar = Calendar.from_dict(data["calendar"])
	loop._listen()
	# E3: a save from before stadiums and sponsors gets them now.
	Stadium.ensure(career_world)
	Sponsors.ensure(career_world)
	# A3: a save from before brittleness draws it from each athlete's id.
	Injuries.ensure(career_world, loop.current_day())
	loop.season = LiveSeason.from_dict(data["season"], career_world, loop.calendar, loop._play_for(loop.season_year), false)
	loop.season.on_result = loop._on_result
	loop.season.parallel = loop.parallel_rounds
	return loop

## Saves the world and this loop together (WorldSave) to a binary .res.
func save_to(path: String) -> Error:
	var save := WorldSave.create(world)
	save.world["career"] = to_dict()
	return WorldSave.write(save, path)

static func load_from(path: String) -> CareerLoop:
	var save: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if not save is WorldSaveData or not (save as WorldSaveData).world.has("career"):
		push_error("CareerLoop: %s is not a career save" % path)
		return null
	return from_dict(WorldSave.restore(save), save.world["career"])

func _listen() -> void:
	# Methods, not lambdas: a lambda that uses self holds a reference to the loop, which holds the
	# calendar, so neither would ever be freed.
	calendar.on(LiveSeason.EVENT_KIND, _on_season_match)
	calendar.on("season_end", _on_season_end)
	calendar.on("international_competition", _on_international)
	calendar.on(NATIONAL_DUTY_END, _on_national_duty_end)
	calendar.on("club_competition", _on_club_competition)
	calendar.on("contract_reminder", _on_contract_reminder)
	calendar.on("transfer_window", _on_transfer_window)
	calendar.on("ai_winter_window", _on_ai_winter_window)
	calendar.on_day_start(_on_day_start)

## A3: the start of each day, before its matches: injuries that end today end and the clubs
## that train today roll their sessions (Injuries). A club whose available players changed
## loses whatever of its matches was played ahead (P2); the human clubs hear of it.
func _on_day_start(day: int, day_calendar: Calendar) -> void:
	var playing := {}
	for event in day_calendar.events_on(day):
		if event["kind"] == LiveSeason.EVENT_KIND:
			playing[event["data"]["home"]] = true
			playing[event["data"]["away"]] = true
	# A2: on Mondays every squad trains the week just gone; ratings change, so nothing
	# played ahead holds (P2).
	if Training.week_start(world, day, career_seed):
		_drop_all_played_ahead()
	var report := Injuries.day_start(world, day, career_seed, playing)
	if not (report["clubs"] as Dictionary).is_empty():
		_drop_played_ahead(report["clubs"])
	_injury_news(report)
	_plan_rests(day, day_calendar)
	# C5.1.1 (decision 82): the manager hears when volleyball joins the Commonwealth Games.
	if day == GameDate.from_ymd(InternationalCircuit.COMMONWEALTH_VOLLEYBALL_FROM, 1, 1):
		_news("international", "Indoor volleyball has been added to the Commonwealth Games, from this year's Games on.",
			{"year": InternationalCircuit.COMMONWEALTH_VOLLEYBALL_FROM})

## E5/A3.2: before its match, an AI club's manager rests tired and niggled starters as
## RestRotation's rule says, by their rest_policy and how much the match matters
## (LiveSeason.importance_for). Only clubs with a candidate (or players rested before) pick
## again; a club whose six changes loses its matches played ahead (P2). The human clubs'
## sixes are their managers'. Club competitions played in one go (C3) don't rest.
func _plan_rests(day: int, day_calendar: Calendar) -> void:
	if season == null:
		return
	var changed := {}
	var tables := {}
	var teams := {}
	for event in day_calendar.events_on(day):
		if event["kind"] != LiveSeason.EVENT_KIND:
			continue
		if teams.is_empty():
			for club in world.clubs:
				teams[club.id] = club.team
		var data: Dictionary = event["data"]
		for club_id in [str(data["home"]), str(data["away"])]:
			var team: TeamData = teams.get(club_id)
			if team == null or team.is_human or human_clubs.has(club_id):
				continue
			if team.rested.is_empty() and not RestRotation.has_candidates(team.court_players, day):
				continue
			var manager := _manager_for(club_id)
			team.rest_context = {"day": day, "importance": season.importance_for(data, club_id, tables),
				"policy": manager.rest_policy if manager != null else RestRotation.DEFAULT_POLICY}
			var before := team.court_players.duplicate()
			team.select_starting_lineup()
			rests[club_id] = int(rests.get(club_id, 0)) + team.rested.size()
			if team.court_players != before:
				changed[club_id] = true
	if not changed.is_empty():
		_drop_played_ahead(changed)

## E5/A3.2: after its match an AI club that rested anyone picks its best six again.
func _end_rests(club_ids: Array) -> void:
	var changed := {}
	for club_id in club_ids:
		var team := _club_team(str(club_id))
		if team == null or team.is_human or team.rest_context.is_empty():
			continue
		team.rest_context = {}
		if team.rested.is_empty():
			continue
		var before := team.court_players.duplicate()
		team.select_starting_lineup()
		if team.court_players != before:
			changed[club_id] = true
	if not changed.is_empty():
		_drop_played_ahead(changed)

## A3: the human clubs' injuries that started and ended (Injuries.day_start's report) as news.
func _injury_news(report: Dictionary) -> void:
	for entry in report["started"]:
		if human_clubs.has(entry["club"]):
			var athlete := find_athlete(str(entry["athlete"]))
			if entry.get("niggle", false):
				# A3.1: a niggle he can play on with, or rest him until it clears.
				_news("injury", "%s %s has a niggle%s (%s): he can play on until %s, at %d %% less jump and %d %% less speed and likelier to be hurt, and each match he plays adds %d days. Rest him and it clears." % [
					athlete.first_name, athlete.last_name, " from the match" if entry.get("in_match", false) else "", entry["injury"],
					GameDate.describe(int(entry["until"])), roundi(InjuryModel.NIGGLE_JUMP_LOSS * 100.0),
					roundi(InjuryModel.NIGGLE_SPEED_LOSS * 100.0), InjuryModel.NIGGLE_DAYS_PER_MATCH],
					{"club": entry["club"], "athlete": entry["athlete"], "until": entry["until"]})
				continue
			var days := int(entry["days"])
			_news("injury", "%s %s is injured%s (%s): out for %d day%s, back on %s." % [athlete.first_name, athlete.last_name,
				" in the match" if entry.get("in_match", false) else "", entry["injury"], days, "" if days == 1 else "s", GameDate.describe(int(entry["until"]))],
				{"club": entry["club"], "athlete": entry["athlete"], "until": entry["until"]})
	for entry in report["ended"]:
		if human_clubs.has(entry["club"]):
			var athlete := find_athlete(str(entry["athlete"]))
			if entry.get("niggle", false):
				_news("injury", "%s %s's niggle (%s) has cleared." % [athlete.first_name, athlete.last_name, entry["injury"]],
					{"club": entry["club"], "athlete": entry["athlete"]})
				continue
			var losses := Injuries.losses_text(entry, athlete)
			_news("injury", "%s %s is back from his %s.%s" % [athlete.first_name, athlete.last_name, entry["injury"],
				" It has cost him for good: %s." % losses if losses != "" else ""], {"club": entry["club"], "athlete": entry["athlete"]})

## P2: forgets the matches played ahead of the clubs in `clubs` (club id -> true): their
## squads changed since.
func _drop_played_ahead(clubs: Dictionary) -> void:
	if season != null:
		for key in season.presimulated.keys():
			var pair: Array = _presim_clubs.get(key, [])
			if pair.is_empty() or clubs.has(pair[0]) or clubs.has(pair[1]):
				season.presimulated.erase(key)
	for club_id in human_clubs:
		if clubs.has(club_id):
			_presim_own = {}

## A2: forgets every match played ahead (a training week changed everyone's ratings).
func _drop_all_played_ahead() -> void:
	if season != null:
		season.presimulated.clear()
	_presim_own = {}

## One forwarder for every season's matches: each year's LiveSeason is new.
func _on_season_match(event: Dictionary, _calendar_arg: Calendar) -> void:
	season.play_event(event)

func _on_contract_reminder(event: Dictionary, _calendar_arg: Calendar) -> void:
	CareerTransfers.on_contract_reminder(self, event)

func _on_transfer_window(event: Dictionary, _calendar_arg: Calendar) -> void:
	CareerTransfers.on_transfer_window(self, event)

func _on_ai_winter_window(event: Dictionary, _calendar_arg: Calendar) -> void:
	CareerTransfers.on_ai_winter_window(self, event)

## Every command the career accepted, with the day it was given (seam 4: its logical
## position), so a career can be audited or replayed.
var command_journal: Array[Dictionary] = []
## G5: club id -> the athlete id who serves first in the club's matches ("" for the AI's
## choice of rotation).
var first_servers: Dictionary = {}
## G4: club id -> the system id the club plays in its next match only (the match plan);
## the manager's usual system comes back once that match's result is in.
var match_systems: Dictionary = {}
## P2: whether each round of the domestic season is played on worker threads (LiveSeason).
## The results are the same either way.
var parallel_rounds: bool = true
## G6: every season's domestic honours, oldest first: {"year", "nation", "league" (the top
## tier's champion), "cup"} per nation, for the champions screen.
var honours: Array[Dictionary] = []

## A command from the hub's screens: {"type": "tactics", "club": id, "values": {…}}.
## Returns "" when applied, else why not (CareerCommands has the checks). UI code never
## changes the world itself.
func submit(command: Dictionary) -> String:
	# P2: anything the manager does may change a squad, so what was played ahead goes.
	_join_presimulation(false)
	return CareerCommands.submit(self, command)

## Sets a human club up the way its manager wants, with the match plan's system for the
## next match on top (G4), or else, when its match day is waiting, the system its manager
## keeps for that opponent (G4.3's standing order).
func _apply_manager(club_id: String) -> void:
	var manager := _manager_for(club_id)
	var team := _club_team(club_id)
	if manager == null or team == null:
		return
	manager.apply_to(team)
	var system_id := match_system_for(club_id)
	if system_id != "":
		manager.play_system(team, system_id)

## The system `club_id` plays in its waiting match day other than its usual one, or "": the
## match plan's (G4) first, as the more particular choice, then the manager's standing
## order for that opponent (G4.3). Only a match day's opponent is certain before it is
## played, so a standing order applies to the matches held for their day (G5).
func match_system_for(club_id: String) -> String:
	if match_systems.has(club_id):
		return str(match_systems[club_id])
	var data := match_day()
	if data.is_empty() or not (data["home"] == club_id or data["away"] == club_id):
		return ""
	var manager := _manager_for(club_id)
	if manager == null:
		return ""
	var system_id := manager.system_against(str(data["away"] if data["home"] == club_id else data["home"]))
	return system_id if manager.has_system(system_id) else ""

## G4.3: sets the human clubs of a match day that has just come up for its opponent.
func _prepare_match_day() -> void:
	var data := match_day()
	for club_id in human_clubs:
		if not data.is_empty() and (data["home"] == club_id or data["away"] == club_id) and match_system_for(club_id) != "":
			_apply_manager(club_id)

func _manager_for(club_id: String) -> ManagerData:
	var id := str(world.manager_of.get(club_id, ""))
	for manager in world.managers:
		if manager.id == id:
			return manager
	return null

func _club_team(club_id: String) -> TeamData:
	for club in world.clubs:
		if club.id == club_id:
			return club.team
	return null

## The day the career is on: the last day played (the calendar's `today` is the next day
## to play), or the start day before anything has been played.
func current_day() -> int:
	return maxi(calendar.today - 1, _start_day)

## Advances to the next stop and returns the news that came in on the way. A match day
## waiting to be played (G5) is played first, without watching.
func continue_to_next_stop(max_days: int = 400) -> Array[Dictionary]:
	_join_presimulation(true)
	var before := inbox.size()
	if job_offers_required:
		# E6: a sacked manager takes a new job before the world goes on.
		return []
	while has_match_day():
		play_match_day(false)
	calendar.advance_until_stop(max_days)
	_prepare_match_day()
	return inbox.slice(before)

## A3: the human clubs' players' physicals before the athletes' year end, for its summary.
func _before_year_end() -> Dictionary:
	var before := {}
	for club_id in human_clubs:
		var team := _club_team(club_id)
		if team == null:
			continue
		for athlete in team.match_players:
			before[athlete] = {"club": club_id, "vertical_jump": athlete.vertical_jump, "speed": athlete.speed}
	return before

## A3 (decision 74): one message per human club listing each player's changes at the year
## end, with the reasons for his brittleness's; then the year's changes are cleared.
func _year_end_summary(before: Dictionary) -> void:
	var lines_by_club := {}
	for athlete in before:
		var club_id := str(before[athlete]["club"])
		var line := Injuries.summary_line(athlete, athlete.age_on(current_day()), before[athlete])
		if line != "":
			if not lines_by_club.has(club_id):
				lines_by_club[club_id] = []
			lines_by_club[club_id].append(line)
	for club_id in human_clubs:
		var lines: Array = lines_by_club.get(club_id, [])
		if not lines.is_empty():
			lines.sort()
			_news("year_end_stats", "The players' year end: " + "; ".join(lines) + ".", {"club": club_id, "lines": lines})
	for list in [world.players, world.free_agent_players, world.retired_players]:
		for athlete in list:
			athlete.brittleness_changes.clear()

## Advances through any other stops (E2's transfer windows, news) to the next match day.
## Returns the news that came in on the way.
func advance_to_match_day(max_stops: int = 20) -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	for _i in range(max_stops):
		if has_match_day():
			break
		news.append_array(continue_to_next_stop())
	return news

## G5: the human club's match waiting for its match day, or {}.
func match_day() -> Dictionary:
	return season.awaiting[0] if season != null and not season.awaiting.is_empty() else {}

func has_match_day() -> bool:
	return not match_day().is_empty()

## Plays the waiting match in full detail and returns its MatchSimulation (with the
## timeline, for watching); the result goes into the season (and the news). Without
## detailed human leagues it is played with the quick model and returns null. The match's seed comes from
## its game key, as every other match's does.
## `record` false skips the replay's per-touch detail (nobody is watching), which is
## about twice as fast; the result and the box score are the same.
func play_match_day(record: bool = true) -> MatchSimulation:
	if match_day().is_empty():
		return null
	if not detailed_human_leagues:
		# Previews and tests: the quick model, nothing to watch.
		var data := match_day()
		season.complete_awaiting(_play_for(season_year).call(data["home"], data["away"], data["key"]))
		return null
	_join_presimulation(true)
	var data := match_day()
	if not record and str(_presim_own.get("key", "")) == str(data["key"]):
		# P2: played ahead, exactly as below (the same seed, set-up and assistant).
		var ahead: MatchSimulation = _presim_own["sim"]
		_presim_own = {}
		live_match = ahead
		_live_key = str(data["key"])
		finish_match_day(ahead)
		return ahead
	var sim := begin_match_day(false)
	sim.record_detail = record
	sim.play_match()
	finish_match_day(sim)
	return sim

## G5/R6: the human club's match, set up and not yet played (the match plan applied), for a
## screen that plays it a rally at a time (`sim.play_point()`), gives the manager's
## between-rally calls with `submit_match_command`, and hands it back to
## `finish_match_day`. `watching` false leaves the calls to the manager's AI assistant.
## Null without a match day or in quick-model careers.
func begin_match_day(watching: bool = true) -> MatchSimulation:
	var data := match_day()
	if data.is_empty() or not detailed_human_leagues:
		return null
	_join_presimulation(true)
	_presim_own = {}
	var sim := _match_day_sim(data, watching)
	_apply_first_servers(sim, data)
	live_match = sim
	_live_key = str(data["key"])
	return sim

## The manager's chosen first server for each side, as a lineup command (G5).
func _apply_first_servers(sim: MatchSimulation, data: Dictionary) -> void:
	for slot in ["a", "b"]:
		var club_id := str(data["home"] if slot == "a" else data["away"])
		var server := str(first_servers.get(club_id, ""))
		var six: Array[AthleteData] = sim.match_data_for_slot(slot).court_players
		var offset := -1
		for i in range(six.size()):
			if six[i].athlete_id == server:
				offset = i
		if offset >= 0:
			var keys: Array[String] = []
			for athlete in TeamMatchData.rotated(six, offset):
				keys.append(MatchStatsRecorder.athlete_key(athlete))
			sim.submit_command(MatchCommand.set_lineup(slot, keys, "manager's rotation"))

## The match day's MatchSimulation before any command: its seed comes from the career and
## the match's key, so it is the same match every time it is made.
func _match_day_sim(data: Dictionary, watching: bool) -> MatchSimulation:
	# G4.4: the AI side plays the system its manager keeps for this opponent, if any.
	var home := ManagerData.team_for_match(world, str(data["home"]), str(data["away"]), _club_team(data["home"]))
	var away := ManagerData.team_for_match(world, str(data["away"]), str(data["home"]), _club_team(data["away"]))
	var season_seed := hash([career_seed, "season", season_year])
	var match_seed := absi(hash("%d|%s" % [season_seed, data["key"]])) % 2147483647
	var sim := MatchSimulation.new(home, away, match_seed, null, RulesProfile.for_gender(world.gender))
	for slot in ["a", "b"]:
		var club_id := str(data["home"] if slot == "a" else data["away"])
		if not watching and human_clubs.has(club_id):
			sim.assisted_slots.append(slot)
	return sim

## P1: a match day being played as plain data, for a save: which match, how far it has
## gone and the manager's commands (seed and journal rebuild it, N0). {} when there is
## nothing to keep: no match, a finished one, or one waiting on an in-rally decision.
func match_snapshot(sim: MatchSimulation) -> Dictionary:
	var data := match_day()
	if sim == null or sim.match_over or data.is_empty() or not sim.awaiting_decision.is_empty() \
			or not sim.decision_journal.is_empty() or (sim == live_match and str(data["key"]) != _live_key):
		return {}
	var assisted: Array = []
	for slot in sim.assisted_slots:
		assisted.append(slot)
	return {"key": data["key"], "rally_number": sim.rally_number, "assisted": assisted,
		"journal": sim.command_journal.duplicate(true)}

## Whether a loaded career has a match day saved half-played (resume_match_day plays on).
func has_saved_match() -> bool:
	return not saved_match.is_empty() and has_match_day() and str(match_day()["key"]) == str(saved_match["key"])

## P1: rebuilds the match day a save held half-played, at the rally it had reached, or
## returns null if there is none. The world is as it was when the match began (a match
## writes nothing to the world until its result), so the replay is the same match.
func resume_match_day() -> MatchSimulation:
	if not has_saved_match() or not detailed_human_leagues:
		saved_match = {}
		return null
	var sim := _match_day_sim(match_day(), true)
	for slot in saved_match.get("assisted", []):
		if not sim.assisted_slots.has(str(slot)):
			sim.assisted_slots.append(str(slot))
	var journal: Array = saved_match.get("journal", [])
	var target := int(saved_match.get("rally_number", 0))
	var submitted := -1
	var guard := 0
	while sim.rally_number < target and not sim.match_over and guard < 1000:
		if submitted != sim.rally_number:
			sim.submit_journal_for_next_rally(journal)
			submitted = sim.rally_number
		sim.play_point()
		guard += 1
	# Commands queued for the rally the save was waiting on.
	if submitted != sim.rally_number:
		sim.submit_journal_for_next_rally(journal)
	_live_key = str(saved_match["key"])
	saved_match = {}
	live_match = sim
	return sim

## An athlete anywhere in the world (clubs and free agents) by id, or null.
func find_athlete(athlete_id: String) -> AthleteData:
	for athlete in world.players:
		if athlete.athlete_id == athlete_id:
			return athlete
	for athlete in world.free_agent_players:
		if athlete.athlete_id == athlete_id:
			return athlete
	return null

func _club(club_id: String) -> ClubData:
	for club in world.clubs:
		if club.id == club_id:
			return club
	return null

## The slot ("a" or "b") of the human club in a match day's `sim`, or "".
func human_slot(sim: MatchSimulation) -> String:
	for slot in ["a", "b"]:
		for club in world.clubs:
			if club.team == sim.match_data_for_slot(slot).team and human_clubs.has(club.id):
				return slot
	return ""

## A between-rally call from the match screen (seam 1): a MatchCommand as plain data
## (`MatchCommand.to_dict()`'s shape), for the human club's own team only. Returns "" when
## queued for the next rally, else why not.
func submit_match_command(sim: MatchSimulation, command: Dictionary) -> String:
	if sim == null or sim.match_over:
		return "the match is over"
	var slot := human_slot(sim)
	if slot == "" or str(command.get("team", "")) != slot:
		return "you can only coach your own team"
	var parsed := MatchCommand.from_dict(command)
	if parsed == null:
		return "not a match command"
	return sim.submit_command(parsed)

## Ends a match day: any rallies left are played (the assistant takes over), and the
## result goes into the season.
func finish_match_day(sim: MatchSimulation) -> void:
	if sim == null:
		return
	if not sim.match_over:
		var slot := human_slot(sim)
		if slot != "" and not sim.assisted_slots.has(slot):
			sim.assisted_slots.append(slot)
		sim.play_match()
	scouting.record(Scouting.lines_from(sim.build_match_result()), current_day())
	var data := match_day()
	if not data.is_empty():
		_keep_replay(str(data["key"]), sim)
		_note_disqualified(str(data["key"]), Suspensions.disqualified(sim, str(data["home"]), str(data["away"])))
		_note_injuries(str(data["key"]), Injuries.from_match(sim, str(data["home"]), str(data["away"])))
	if live_match == sim:
		live_match = null
	saved_match = {}
	var sets: Array = []
	for set_score in sim.score.previous_set_scores:
		sets.append(Vector2i(int(set_score[sim.team_a]), int(set_score[sim.team_b])))
	season.complete_awaiting(sets)

func _start_season(year: int) -> void:
	season_year = year
	_presim_clubs.clear()
	# E3: the season just ended is kept as a summary and a new ledger opens.
	for club in world.clubs:
		Ledger.begin_season(club, year)
	_managers_review_squads()
	season = LiveSeason.new()
	season.on_result = _on_result
	season.attach(calendar)
	season.hold_human_matches = hold_match_days
	season.parallel = parallel_rounds
	# C3.2 and C3.3, decisions 53 and 57: the season's club competitions are drawn now, and
	# the nations with a club in one pause their league (and, for the Club World
	# Championship, their cup) while it is played.
	if world.club_circuit != null:
		var domestic := _previous_outcomes if not _previous_outcomes.is_empty() else LiveSeason.preseason_outcomes(world)
		season.pause_for(world.club_circuit.draw(world, year, domestic, _rng))
	season.start(calendar, world, year, _play_for(year), human_clubs)
	# The club competitions of the coming winter qualify from the season just finished
	# (C4), and the national teams play from May to September of the season's second year.
	ClubCircuit.schedule(calendar, year)
	InternationalCircuit.schedule(calendar, year + 1)
	# E1: a reminder of the contracts that end with this season, in time to renew them.
	calendar.schedule(GameDate.from_ymd(year + 1, CareerTransfers.CONTRACT_REMINDER.x, CareerTransfers.CONTRACT_REMINDER.y), "contract_reminder",
		{"year": year}, [], false)
	calendar.schedule(GameDate.from_ymd(year + 1, SEASON_END.x, SEASON_END.y), "season_end",
		{"year": year}, [Calendar.FLAG_YOUTH], true)
	_news("season_start", "The %d/%02d season starts in October." % [year, (year + 1) % 100], {"year": year})
	CareerTransfers.schedule_transfer_windows(self, year)
	CareerTransfers.schedule_ai_winter_windows(self, year)
	CareerBoard.set_expectations(self, year)

## The season's play Callable: the play policy (human leagues in detail) or the quick model.
func _play_for(year: int) -> Callable:
	var season_seed := hash([career_seed, "season", year])
	return SeasonRunner.policy_play(world, season_seed, _scouted_clubs, _on_played, _on_quick_result) if detailed_human_leagues \
		else SeasonRunner.quick_play(world, season_seed, _watched_clubs, _on_quick_result)

## G3: a detailed match has ended (maybe on a worker thread): if the manager's staff
## watched it (their club's or a scouted club's), its counts wait for its result.
func _on_played(home: String, away: String, game_key: String, sim: MatchSimulation) -> void:
	_note_disqualified(game_key, Suspensions.disqualified(sim, home, away))
	_note_injuries(game_key, Injuries.from_match(sim, home, away))
	if human_clubs.has(home) or human_clubs.has(away):
		_keep_replay(game_key, sim)
	if not (_watches(home) or _watches(away)):
		return
	_keep_watched(game_key, Scouting.lines_from(sim.build_match_result()))

## M11b: the same for a quick-model match of a watched club (its box score from
## QuickMatchModel.play_result).
func _on_quick_result(home: String, away: String, game_key: String, result: MatchResult) -> void:
	if not (_watches(home) or _watches(away)):
		return
	_keep_watched(game_key, Scouting.lines_from(result))

## A3b: a detailed match's injuries (Injuries.from_match), kept like its disqualifications
## until its result applies them. Matches can finish on worker threads (P2), so this takes
## the lock. A quick-model match notes none and rolls its own with the result.
func _note_injuries(game_key: String, found: Array[Dictionary]) -> void:
	_watched_lock.lock()
	_match_injuries[game_key] = found
	_watched_lock.unlock()

## A3b: a match's injuries begin with its result: the detailed match's, or one roll for each
## of the quick model's six. Before the match's load is added, which reads the sixes.
func _apply_match_injuries(data: Dictionary, day: int) -> void:
	_watched_lock.lock()
	var detailed := _match_injuries.has(data["key"])
	var noted: Array = _match_injuries.get(data["key"], [])
	_match_injuries.erase(data["key"])
	_watched_lock.unlock()
	var clubs := {}
	var started: Array = []
	for club_id in [str(data["home"]), str(data["away"])]:
		var club := _club(club_id)
		if club == null or club.team == null:
			continue
		var entries: Array = noted
		if not detailed:
			var points := 0
			for set_score in data["sets"]:
				points += int(set_score.x) + int(set_score.y)
			entries = Injuries.quick_match(club, day, points, career_seed)
		var found := Injuries.apply_match(club, entries, day, career_seed)
		if not found.is_empty():
			clubs[club_id] = true
			started.append_array(found)
	if not clubs.is_empty():
		_drop_played_ahead(clubs)
		_injury_news({"started": started, "ended": []})

## The kept timeline of a human club's match (decision 56), or null.
func replay(game_key: String) -> MatchTimeline:
	_watched_lock.lock()
	var data: Dictionary = replays.get(game_key, {})
	_watched_lock.unlock()
	return MatchTimeline.from_dict(data) if not data.is_empty() else null

## Matches can finish on worker threads (P2), so this takes the lock. The recipe (R2c.1) is
## read before the result reaches the world, so it holds the squads as they started.
func _keep_replay(game_key: String, sim: MatchSimulation) -> void:
	sim.timeline.recipe = MatchRecipe.of(sim)
	var data := sim.timeline.to_dict()
	_watched_lock.lock()
	replays[game_key] = data
	_watched_lock.unlock()

## Matches can finish on worker threads (P2), so this takes the lock. A match without a
## disqualification clears its key, in case a version of it played ahead had one.
func _note_disqualified(game_key: String, found: Array[Dictionary]) -> void:
	_watched_lock.lock()
	if found.is_empty():
		_disqualified.erase(game_key)
	else:
		_disqualified[game_key] = found
	_watched_lock.unlock()

## P6.1: a result is in: the two clubs' suspended players have served this match, and the
## match's disqualifications suspend theirs. Squads changed, so what was played ahead goes.
func _apply_suspensions(data: Dictionary) -> void:
	_watched_lock.lock()
	var found: Array = _disqualified.get(data["key"], [])
	_disqualified.erase(data["key"])
	_watched_lock.unlock()
	if found.is_empty() and world.suspensions.is_empty():
		return
	var changed := {}
	var added := Suspensions.after_match(world, str(data["competition"]), [data["home"], data["away"]], found, changed)
	if changed.has("changed"):
		season.presimulated.clear()
		_presim_own = {}
	for entry in added:
		if not human_clubs.has(entry["club"]):
			continue
		var athlete := find_athlete(str(entry["athlete"]))
		var matches := int(entry["matches"])
		var kind := str((season.info.get(data["competition"], {}) as Dictionary).get("kind", "competition"))
		_news("squad", "%s %s was disqualified and is suspended for the %s's next %s." % [athlete.first_name, athlete.last_name,
			kind, "match" if matches == 1 else "%d matches" % matches],
			{"club": entry["club"], "athlete": entry["athlete"], "competition": data["competition"]})

func _keep_watched(game_key: String, lines: Dictionary) -> void:
	_watched_lock.lock()
	_watched_lines[game_key] = lines
	_watched_lock.unlock()

func _watches(club_id: String) -> bool:
	return human_clubs.has(club_id) or _scouted_clubs.has(club_id)

func _sync_scouted_clubs() -> void:
	_scouted_clubs.clear()
	_watched_clubs.clear()
	for club_id in scouting.assignments:
		_scouted_clubs[club_id] = true
		_watched_clubs[club_id] = true
	for club_id in human_clubs:
		_watched_clubs[club_id] = true

## G3: whether the manager of `club_id` sees `athlete`'s ratings: their own players, or
## everyone with the all-visible option.
func can_see_ratings(athlete: AthleteData, club_id: String) -> bool:
	if scouting.ratings_visible:
		return true
	var club := _club(club_id)
	return club != null and club.team.match_players.has(athlete)

## G3 (seam 5): what the manager of `club_id` may know about `athlete`, as plain data:
## public facts always, ratings only when can_see_ratings, and the scouts' counts.
func athlete_view(athlete: AthleteData, club_id: String) -> Dictionary:
	var current := Economy.club_of(world, athlete)
	var view := {"id": athlete.athlete_id, "name": "%s %s" % [athlete.first_name, athlete.last_name],
		"age": athlete.age_on(current_day()), "nation": athlete.nationality_id,
		"club": current.name if current != null else "", "club_id": current.id if current != null else "",
		"height": athlete.height, "spike_reach": athlete.spike_height, "block_reach": athlete.block_height,
		"wage_demand": Economy.wage_demand(athlete, season_year), "value": Economy.value(athlete, season_year),
		"contract_until": athlete.contract_until, "scouted": scouting.report_for(athlete.athlete_id)}
	if can_see_ratings(athlete, club_id):
		view["ratings"] = {"overall": athlete.overall(), "serve": athlete.serve, "reception": athlete.reception,
			"set": athlete.set, "spike": athlete.spike, "block": athlete.block}
	return view

## A national-team competition on its first day: played whole (with the quick model, as
## national teams are until the play policy covers them, decision 39), with its podium as
## news; the VNL a week at a time and its Final Eight on their own days (C5.3.1), each week's
## table as news. After the year's last one, the VNL's movements.
func _on_international(event: Dictionary, _calendar: Calendar) -> void:
	var competition: Dictionary = event["data"]
	var year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
	var circuit := world.international_circuit
	# M11b.1 (decision 71): the staff count the national-team matches their clubs' players
	# play in; matches nobody watched get no box score.
	var watched: Array = []
	var watched_lock := Mutex.new()
	var keep := func(_home: String, _away: String, key: String, result: MatchResult) -> void:
		var lines := Scouting.lines_from(result)
		watched_lock.lock()
		watched.append([key, lines])
		watched_lock.unlock()
	# C5.3.1: the VNL is played a week at a time, then its Final Eight, each on its own day.
	var entry := circuit.play_on_day(world, year, competition,
		InternationalCircuit.quick_play(world, hash([career_seed, "international", year]), _watched_clubs, keep), _rng)
	# Matches may finish on worker threads in any order; recorded in game-key order, the
	# reports come out the same every time.
	watched.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	for pair in watched:
		scouting.record(pair[1], current_day())
	if str(entry.get("part", "")) == "week":
		if int(entry["week"]) == 0:
			_call_up_news(entry, circuit)
		var table: Array = entry["table"]
		_news("international", "%s %d, week %d: %s top the table, ahead of %s." % [InternationalCircuit.title_of("vnl"), year,
			int(entry["week"]) + 1, table[0], ", ".join(table.slice(1, 3))], {"competition": "vnl", "year": year, "week": int(entry["week"])})
	elif not entry.is_empty():
		# A VNL played in weeks told of its call-ups in its first week.
		if str(competition.get("part", "")) != "finals":
			_call_up_news(entry, circuit)
		if entry.has("qualified"):
			_news("international", "%s %d: through to the championship: %s." % [InternationalCircuit.title_of(str(entry["id"])),
				year, ", ".join(entry["qualified"])], {"competition": entry["id"], "year": year})
		else:
			_news("international", "%s %d: %s win, ahead of %s." % [InternationalCircuit.title_of(str(entry["id"])), year, entry["champion"],
				", ".join((entry["ranking"] as Array).slice(1, 3))], {"competition": entry["id"], "year": year})
	# C5.4.1 (decision 66): in the club season, the squads' players miss their clubs' matches.
	if not entry.is_empty():
		_send_on_national_duty(entry, competition)
	var list := InternationalCircuit.competitions_in(year)
	if str(list.back()["id"]) == str(competition["id"]) and str(competition.get("part", "")) != "week":
		circuit.finish_year(world, year)

## C5.4.1 (decision 66): the day after a national-team competition in the club season, the
## event whose players come back to their clubs.
const NATIONAL_DUTY_END := "national_duty_end"

## C5.4.1 (decision 66): a national-team competition (or VNL week) during the club season,
## just played on its first day: its squads' players miss their clubs' matches until it
## ends (NationalDuty), back the day after. The human clubs hear who is away until when.
## Squads changed, so whatever was played ahead goes.
func _send_on_national_duty(entry: Dictionary, competition: Dictionary) -> void:
	var year := int(entry.get("year", GameDate.to_ymd(int(competition["start_day"]))["year"]))
	var span := CalendarClashes.span_of(competition)
	if str(competition.get("part", "")) == "week":
		span = InternationalCircuit.vnl_schedule(year)["weeks"][int(competition["week"])]
	elif str(competition.get("part", "")) == "finals":
		span = InternationalCircuit.vnl_schedule(year)["finals"]
	if not _in_club_season(span):
		return
	var started := NationalDuty.start(world, world.international_circuit, entry, span.y)
	if started.is_empty():
		return
	season.presimulated.clear()
	_presim_own = {}
	calendar.schedule(span.y + 1, NATIONAL_DUTY_END, {"until": span.y}, [], false, -1)
	var title := InternationalCircuit.title_of(str(entry["id"]))
	for club_id in human_clubs:
		var away: Array[String] = []
		for duty in started:
			if duty["club"] == club_id:
				var athlete := find_athlete(str(duty["athlete"]))
				var team := str(duty["team"])
				var nation := team.trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
				away.append("%s (%s%s)" % [athlete.last_name if athlete != null else duty["athlete"], _nation_name(nation),
					"" if nation == team else " B"])
		if not away.is_empty():
			_news("squad", "Away at the %s until %s, missing our matches: %s." % [title, GameDate.describe(span.y), ", ".join(away)],
				{"club": club_id, "competition": entry["id"], "until": span.y})

## Whether a span of days falls in the club season being played: from its first league
## round until its last domestic match.
func _in_club_season(span: Vector2i) -> bool:
	if season == null or season.is_finished():
		return false
	var league_start := GameDate.from_ymd(season_year, SeasonSchedule.LEAGUE_START.x, SeasonSchedule.LEAGUE_START.y)
	return span.y >= league_start and span.x <= GameDate.from_ymd(season_year + 1, SEASON_END.x, SEASON_END.y)

## C5.4.1: the players away on national duty whose event has ended are back with their clubs.
func _on_national_duty_end(event: Dictionary, _calendar: Calendar) -> void:
	var ended := NationalDuty.end_before(world, int(event["day"]))
	if ended.is_empty():
		return
	season.presimulated.clear()
	_presim_own = {}
	for club_id in human_clubs:
		var back: Array[String] = []
		for duty in ended:
			if duty["club"] == club_id:
				var athlete := find_athlete(str(duty["athlete"]))
				back.append(athlete.last_name if athlete != null else str(duty["athlete"]))
		if not back.is_empty():
			_news("squad", "Back from national duty: %s." % ", ".join(back), {"club": club_id})

## A club competition on its first day, qualified from the domestic season before the one
## now being played.
func _on_club_competition(event: Dictionary, _calendar: Calendar) -> void:
	var competition: Dictionary = event["data"]
	var year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
	var domestic := _previous_outcomes if not _previous_outcomes.is_empty() else LiveSeason.preseason_outcomes(world)
	# M11b: the staff watch their clubs' matches here too, played with the quick model.
	var watched: Array = []
	var watched_lock := Mutex.new()
	var keep := func(_home: String, _away: String, _key: String, result: MatchResult) -> void:
		var lines := Scouting.lines_from(result)
		watched_lock.lock()
		watched.append(lines)
		watched_lock.unlock()
	var entry := world.club_circuit.play_competition(world, year, competition, domestic,
		SeasonRunner.quick_play(world, hash([career_seed, "clubs", year]), _watched_clubs, keep), _rng)
	for lines in watched:
		scouting.record(lines, current_day())
	if entry.is_empty():
		return
	var involved := (entry["entrants"] as Array).filter(func(club_id: String) -> bool: return human_clubs.has(club_id))
	_news("club_competition", "%s: %s win%s." % [entry["name"], _name(entry["champion"]),
		"" if involved.is_empty() else " (%s finished %d)" % [_name(involved[0]), (entry["ranking"] as Array).find(involved[0]) + 1]],
		{"competition": entry["id"], "year": year})

## Before each season the AI managers set their teams up again for the squads they now
## have (E5's system choice), and a club's manager plans the system they keep against each
## club of its league (G4.4, ManagerData.plan_opponent_systems); human managers keep the
## tactics they set.
func _managers_review_squads() -> void:
	var by_id := {}
	for manager in world.managers:
		by_id[manager.id] = manager
	var pairs: Array = []
	for club in world.clubs:
		var manager: ManagerData = by_id.get(world.manager_of.get(club.id, ""))
		if manager != null and not manager.is_human and not human_clubs.has(club.id):
			pairs.append([manager, club.team])
	for nation_id in world.national_team_by_nation:
		var manager: ManagerData = by_id.get(world.manager_of.get("national:%s" % nation_id, ""))
		if manager != null and not manager.is_human:
			pairs.append([manager, world.national_team_by_nation[nation_id]])
	# One set of system demands serves every choice (P2: building the systems and lineups
	# afresh for each of a standard world's 1,600 teams took 7 s at the year's end; on the
	# WorkerThreadPool the choices didn't run any faster).
	var candidates := ManagerData.candidate_systems()
	# G4.4: each club's league opponents and their block, for the orders per opponent.
	var league_of := {}
	var blocks := {}
	for nation_id in world.leagues_by_nation:
		for league in world.leagues_by_nation[nation_id]:
			for club in league.clubs:
				league_of[club.team] = league
				blocks[club.id] = ManagerData.top_three(club.team, "block")
	for pair in pairs:
		var manager: ManagerData = pair[0]
		var team: TeamData = pair[1]
		var system_id := manager.choose_system(team, candidates)
		manager.apply_to(team, system_id)
		if not league_of.has(team):
			continue
		var opponents := {}
		for club in (league_of[team] as LeagueData).clubs:
			if club.team != team:
				opponents[club.id] = blocks[club.id]
		manager.plan_opponent_systems(team, system_id, opponents, candidates)

func _on_result(data: Dictionary) -> void:
	_apply_suspensions(data)
	# A3: the match's load (before anyone's six changes for the next one), after A3b's
	# match injuries have been rolled (they read the load before it).
	var day := int(data.get("day", current_day()))
	var sixes := [_club_team(str(data["home"])), _club_team(str(data["away"]))]
	var played: Array = []
	for team in sixes:
		played.append(team.court_players.duplicate() if team != null else [])
	_apply_match_injuries(data, day)
	for i in range(2):
		Injuries.after_match(sixes[i], day, played[i])
	_end_rests([data["home"], data["away"]])
	_take_gate(data)
	_watched_lock.lock()
	var lines: Dictionary = _watched_lines.get(data["key"], {})
	_watched_lines.erase(data["key"])
	_watched_lock.unlock()
	if not lines.is_empty():
		scouting.record(lines, current_day())
	if not (human_clubs.has(data["home"]) or human_clubs.has(data["away"])):
		return
	for club_id in [data["home"], data["away"]]:
		if not human_clubs.has(club_id):
			continue
		var opponent := str(data["away"] if data["home"] == club_id else data["home"])
		var manager := _manager_for(club_id)
		var played_other := match_systems.has(club_id) or (manager != null and manager.system_against(opponent) != "")
		# G4: the match plan's system was for this match only; G4.3: so was the system kept
		# for this opponent. A next match day already waiting gets its own.
		match_systems.erase(club_id)
		if played_other or match_system_for(club_id) != "":
			_apply_manager(club_id)
	var sets: Array = data["sets"]
	var home_sets := 0
	for set_score in sets:
		home_sets += 1 if set_score.x > set_score.y else 0
	var away_sets := sets.size() - home_sets
	_news("result", "%s %d-%d %s (%s, %s)" % [_name(data["home"]), home_sets, away_sets, _name(data["away"]),
		data["competition"], data["round"]], {"competition": data["competition"], "home": data["home"], "away": data["away"]})

## E3: the home club's gate takings for a domestic match just played (money moves between
## matches, never inside one), then both clubs' form. A cup's Final Four and a league's
## play-offs count as finals.
func _take_gate(data: Dictionary) -> void:
	var home := _club(str(data["home"]))
	var away := _club(str(data["away"]))
	if home == null or away == null:
		return
	var details: Dictionary = season.info.get(str(data["competition"]), {})
	var day := int(data.get("day", current_day()))
	var is_final := SeasonSchedule.is_cup_finals_weekend(season_year, day) if str(details.get("kind", "")) == "cup" \
		else int(data.get("stage", 0)) > 0
	var gate := Stadium.gate(world, home, away, day, is_final)
	Ledger.post(home, Ledger.GATE, float(gate["takings"]), "%d against %s" % [int(gate["attendance"]), away.name])
	var home_sets := 0
	for set_score in data["sets"]:
		home_sets += 1 if set_score.x > set_score.y else 0
	var home_won: bool = home_sets * 2 > (data["sets"] as Array).size()
	Stadium.record_result(home, home_won)
	Stadium.record_result(away, not home_won)

func _on_season_end(event: Dictionary, _calendar: Calendar) -> void:
	var outcomes := season.finish()
	# P6.1: suspensions not served by now lapse.
	Suspensions.end_season(world)
	# C5.4.1: nobody is still away (duty ends with its event), but a season's end clears it.
	NationalDuty.end_season(world)
	var summary := _summary(outcomes)
	for club_id in human_clubs:
		var nation := _nation_of(club_id)
		var entry: Dictionary = summary.get(nation, {})
		if entry.is_empty():
			continue
		_news("champions", "%s are the %s champions; %s won the cup." % [_name(entry["champion"]), nation, _name(entry["cup"])],
			{"nation": nation, "champion": entry["champion"], "cup": entry["cup"]})
		if (entry["promoted"] as Array).has(club_id):
			_news("promotion", "%s are promoted!" % _name(club_id), {"club": club_id})
		elif (entry["relegated"] as Array).has(club_id):
			_news("relegation", "%s are relegated." % _name(club_id), {"club": club_id})
	var year := int(event["data"]["year"])
	var nation_ids: Array = summary.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		honours.append({"year": year, "nation": nation_id, "league": summary[nation_id]["champion"],
			"cup": summary[nation_id]["cup"]})
	_previous_outcomes = outcomes
	# E1/E3: the season's accounts, and contracts that end now (before the athletes' year,
	# so free agents are there for the squads to refill from).
	# E2 (decision 61): loans end first, so the players are home for their contracts.
	CareerTransfers.loan_end_news(self, Loans.end_season(world, year, human_clubs))
	var money_news := Economy.season_end(world, year, _finishes(outcomes), human_clubs, _rng)
	CareerBoard.board_review(self, outcomes, year)
	var transfers := Economy.ai_transfers(world, year + 1, human_clubs, _rng)
	CareerTransfers.transfer_news(self, transfers)
	var before := _before_year_end()
	var report := AthleteLifecycle.run_year(world, year + 1, _rng, human_clubs, true)
	_year_end_summary(before)
	Economy.ensure_contracts(world, year + 1, _rng)
	var emergency := Economy.emergency_signings(world, human_clubs, year + 1, _rng)
	var ai_loans := Loans.ai_loans(world, year + 1, human_clubs, _rng)
	if not ai_loans.is_empty():
		_news("transfers", "%d young players go out on loan for the season." % ai_loans.size(), {})
	_news("year_end", "The athletes' year is done: %d retired, %d new." % [int(report.get("retired", 0)), int(report.get("entered", 0))], {})
	for club_id in human_clubs:
		for line in money_news.get(club_id, []) + emergency.get(club_id, []):
			_news("finance", line, {"club": club_id})
	_start_season(year + 1)

## The bids waiting for an answer for `club_id`'s players, lapsed ones left out.
func bids_for(club_id: String) -> Array[Dictionary]:
	var today := current_day()
	var out: Array[Dictionary] = []
	for bid in pending_bids:
		if bid["club"] == club_id and int(bid["closes"]) >= today:
			out.append(bid)
	return out

## E2: the transfer window line for the hub.
func transfer_window_text(club_id: String) -> String:
	var league := Economy.league_of(world, _club(club_id))
	return TransferWindows.describe(league.transfer_windows, current_day()) if league != null else ""

## club id -> [tier, rank, league size] from a finished season's league tables (E3's prize
## money).
func _finishes(outcomes: Dictionary) -> Dictionary:
	var finishes := {}
	var tiers := {}
	for league in world.leagues:
		tiers[league.id] = league.tier
	for nation_id in outcomes:
		for league_outcome in outcomes[nation_id]["leagues"]:
			var ranking: Array = league_outcome.get("ranking", [])
			for index in range(ranking.size()):
				finishes[str(ranking[index])] = [int(tiers.get(league_outcome["league"], 1)), index + 1, ranking.size()]
	return finishes

func _summary(outcomes: Dictionary) -> Dictionary:
	var summary := {}
	for nation_id in outcomes:
		var outcome: Dictionary = outcomes[nation_id]
		summary[nation_id] = {"champion": outcome["leagues"][0]["champion"], "cup": outcome["cup"]["champion"],
			"promoted": outcome["promoted"], "relegated": outcome["relegated"]}
	return summary

func _news(kind: String, text: String, data: Dictionary) -> void:
	inbox.append({"day": calendar.today, "kind": kind, "text": text, "data": data})

func _name(club_id: String) -> String:
	return str(_club_names.get(club_id, club_id))

func _nation_of(club_id: String) -> String:
	for club in world.clubs:
		if club.id == club_id:
			return club.nation_id
	return ""

## The human manager, or null.
func human_manager() -> ManagerData:
	for manager in world.managers:
		if manager.id == human_manager_id:
			return manager
	return null

# --- P2 (decision 63): playing ahead while the manager reads ------------------------------

## How many round slots of each competition are played ahead.
const PRESIM_SLOTS := 2
## Games are played ahead a processor's worth at a time, checking between them whether to
## stop, so a command waits for at most one match.

var _presim_thread: Thread
var _presim_stop := false
## game key -> sets, filled by the thread; handed to the season when it is joined.
var _presim_results: Dictionary = {}
## The human club's match day played ahead (as play_match_day(false) would): {"key", "sim"}.
var _presim_own: Dictionary = {}
## A3: game key -> [home, away] of each game played ahead, so a club whose squad changes
## loses only its own (_drop_played_ahead).
var _presim_clubs: Dictionary = {}

## Starts playing ahead on a background thread, while the manager reads the hub: the human
## club's waiting match (as the assistant would coach it) and the next PRESIM_SLOTS round
## slots of every competition whose teams are certain. Each match keeps its own seed and
## plays on its own copies of the athletes, so the results are the ones the days would give
## (docs/technical-notes.md §1). The next continue, match day or save waits for the thread
## (it stops after the games in hand) and uses what it played; any command throws it all
## away, since a command can change a squad. Does nothing while a match is being played.
func presimulate() -> void:
	if _presim_thread != null or season == null or live_match != null or job_offers_required:
		return
	var own: Dictionary = {}
	var data := match_day()
	if not data.is_empty() and detailed_human_leagues and not _presim_own.has("sim"):
		own = data.duplicate()
	var games: Array = season.upcoming_games(PRESIM_SLOTS)
	if own.is_empty() and games.is_empty():
		return
	var play := season.play
	_presim_stop = false
	_presim_thread = Thread.new()
	_presim_thread.start(_presimulate.bind(own, games, play))

func is_presimulating() -> bool:
	return _presim_thread != null and _presim_thread.is_alive()

func _presimulate(own: Dictionary, games: Array, play: Callable) -> void:
	# The human's match (the longest single job) goes with the first games, so every core
	# is busy from the start; then the games a processor's worth at a time.
	var jobs: Array = ([own] if not own.is_empty() else []) + games
	var index := 0
	var chunk_size := maxi(OS.get_processor_count(), 2)
	while index < jobs.size() and not _presim_stop:
		var chunk: Array = jobs.slice(index, index + chunk_size)
		var results: Array = []
		results.resize(chunk.size())
		var task := func(i: int) -> void:
			var job = chunk[i]
			if job is Dictionary:
				var sim := _match_day_sim(job, false)
				_apply_first_servers(sim, job)
				sim.record_detail = false
				sim.play_match()
				results[i] = sim
			else:
				results[i] = play.call(job[0], job[1], job[2])
		var group := WorkerThreadPool.add_group_task(task, chunk.size(), -1, true, "pre-simulation")
		WorkerThreadPool.wait_for_group_task_completion(group)
		for i in range(chunk.size()):
			if chunk[i] is Dictionary:
				_presim_own = {"key": str(chunk[i]["key"]), "sim": results[i]}
			else:
				_presim_results[chunk[i][2]] = results[i]
				_presim_clubs[chunk[i][2]] = [chunk[i][0], chunk[i][1]]
		index += chunk_size

## Stops playing ahead and keeps what was played (the hub, when it closes).
func stop_presimulation() -> void:
	_join_presimulation(true)

## Waits for the thread (asking it to stop after the games in hand). `keep` hands what it
## played to the season; otherwise everything played ahead is thrown away.
func _join_presimulation(keep: bool) -> void:
	if _presim_thread != null:
		_presim_stop = true
		_presim_thread.wait_to_finish()
		_presim_thread = null
	if keep:
		if season != null:
			season.presimulated.merge(_presim_results, true)
	else:
		_presim_own = {}
		if season != null:
			season.presimulated.clear()
	_presim_results = {}

## C5.4 (decision 66): which of the manager's players were called up for a national-team
## competition (first or second team), and who declined.
func _call_up_news(entry: Dictionary, circuit: InternationalCircuit) -> void:
	var title := InternationalCircuit.title_of(str(entry["id"]))
	var declined: Dictionary = entry.get("declined", {})
	var great_britain: TeamData = null
	for club_id in human_clubs:
		var club := _club(club_id)
		if club == null:
			continue
		var called: Array[String] = []
		var refused: Array[String] = []
		for athlete in club.team.match_players:
			var nation := athlete.nationality_id
			# W1.3: the home nations' players are called up by Great Britain at the Olympics.
			var british := InternationalCircuit.HOME_NATIONS.has(nation) or nation == InternationalCircuit.GREAT_BRITAIN
			if (declined.get(nation, []) as Array).has(athlete.athlete_id) \
					or (british and (declined.get(InternationalCircuit.GREAT_BRITAIN, []) as Array).has(athlete.athlete_id)):
				refused.append(athlete.last_name)
				continue
			if british and (entry["entrants"] as Array).has(InternationalCircuit.GREAT_BRITAIN):
				if great_britain == null:
					great_britain = InternationalCircuit.great_britain_team(world)
				if great_britain != null and great_britain.match_players.has(athlete):
					called.append("%s (%s)" % [athlete.last_name, _nation_name(InternationalCircuit.GREAT_BRITAIN)])
				continue
			for team_id in [nation, nation + InternationalCircuit.SECOND_TEAM_SUFFIX]:
				if not (entry["entrants"] as Array).has(team_id):
					continue
				var team: TeamData = world.national_team_by_nation.get(nation) if team_id == nation else circuit.second_teams.get(team_id)
				if team != null and team.match_players.has(athlete):
					called.append("%s (%s%s)" % [athlete.last_name, _nation_name(nation), "" if team_id == nation else " B"])
		if not called.is_empty():
			_news("squad", "Called up for the %s: %s." % [title, ", ".join(called)], {"club": club_id})
		if not refused.is_empty():
			_news("squad", "Declined a call-up for the %s: %s." % [title, ", ".join(refused)], {"club": club_id})

func _nation_name(nation_id: String) -> String:
	var nation := world.nations.get_nation(nation_id) if world.nations != null else null
	return nation.name if nation != null else nation_id
