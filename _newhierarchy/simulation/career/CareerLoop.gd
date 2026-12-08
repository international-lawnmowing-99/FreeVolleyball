class_name CareerLoop
extends RefCounted

## The career's day-to-day loop (G2, headless core): a calendar from 1 July, each domestic
## season played on it day by day (LiveSeason), an inbox of news, and
## `continue_to_next_stop()` for the hub's "continue" button, which advances until a stop:
## a human club's match day or the season's end. At the season's end promotion and
## relegation are settled, the athletes' year is played (A4) and the next season begins.
## The hub's screens read `inbox`, `calendar` and `season`.
##
## The international year (C5) runs on the same calendar from May to September, each
## competition played on its first day, and the continental club competitions and the Club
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
## E6: club id -> the board's target for the season (Board.expectations_for), and club id
## -> the board's confidence in its manager (0..1).
var expectations: Dictionary = {}
var board_confidence: Dictionary = {}
## E6: clubs offering the human manager a job (club ids). After a sacking the manager must
## take one before the career goes on (`job_offers_required`); otherwise they are optional.
var job_offers: Array = []
var job_offers_required: bool = false
## G3: what the human manager knows of other clubs' players (counted in watched matches),
## and whether every rating is visible anyway.
var scouting := Scouting.new()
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
	_start_season(year)

## Plain data for a save (P1): the calendar with every event still to come, the inbox,
## what has been revealed, and the loop's own random state.
func to_dict() -> Dictionary:
	_join_presimulation(true)
	return {"calendar": calendar.to_dict(), "inbox": inbox.duplicate(true), "human_clubs": human_clubs.duplicate(),
		"season_year": season_year, "career_seed": career_seed, "detailed_human_leagues": detailed_human_leagues, "hold_match_days": hold_match_days,
		"rng_state": _rng.state, "rng_seed": _rng.seed, "start_day": _start_day, "season": season.to_dict(),
		"previous_outcomes": _previous_outcomes.duplicate(true), "command_journal": command_journal.duplicate(true),
		"first_servers": first_servers.duplicate(), "match_systems": match_systems.duplicate(), "honours": honours.duplicate(true),
		"human_manager_id": human_manager_id, "expectations": expectations.duplicate(true),
		"board_confidence": board_confidence.duplicate(), "job_offers": job_offers.duplicate(),
		"job_offers_required": job_offers_required, "scouting": scouting.to_dict(), "replays": replays.duplicate(true),
		"pending_bids": pending_bids.duplicate(true), "next_bid": _next_bid,
		"live_match": match_snapshot(live_match) if live_match != null else saved_match.duplicate(true)}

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
	loop._sync_scouted_clubs()
	loop.saved_match = (data.get("live_match", {}) as Dictionary).duplicate(true)
	if loop.human_manager_id == "" and not loop.human_clubs.is_empty():
		var manager := loop._manager_for(str(loop.human_clubs[0]))
		loop.human_manager_id = manager.id if manager != null else ""
	for club in career_world.clubs:
		loop._club_names[club.id] = club.name
	loop.calendar = Calendar.from_dict(data["calendar"])
	loop._listen()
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
	# One forwarder for every season's matches: each year's LiveSeason is new.
	calendar.on(LiveSeason.EVENT_KIND, func(event: Dictionary, _calendar_arg: Calendar) -> void: season.play_event(event))
	calendar.on("season_end", _on_season_end)
	calendar.on("international_competition", _on_international)
	calendar.on("club_competition", _on_club_competition)
	calendar.on("contract_reminder", _on_contract_reminder)
	calendar.on("transfer_window", _on_transfer_window)
	calendar.on("ai_winter_window", _on_ai_winter_window)

## Tactics a human manager may set from the hub (G4), with their ranges: plain values
## sent as a command (seam 1), checked here and applied to the manager, then the team.
const TACTIC_RANGES := {
	"set_distribution": [0.0, 1.0], "front_court_sets": [0.2, 2.5], "back_court_sets": [0.2, 2.5],
	"middle_sets": [0.2, 2.5], "outside_sets": [0.2, 2.5], "block_commit": [0.3, 1.7],
	"dog_shot": [0.0, 1.0],
	"setter_chase": [0.0, 1.0],
}
## `preferred_system` is checked against the manager's systems (ManagerData.has_system).
const TACTIC_CHOICES := {
	"libero_style": LiberoPlan.STYLES,
	"setter_opposite_double_sub": [true, false],
}
## Every command the career accepted, with the day it was given (seam 4: its logical
## position), so a career can be audited or replayed.
var command_journal: Array[Dictionary] = []
## G5: club id -> the athlete id who serves first in the club's matches ("" for the AI's
## choice of rotation).
var first_servers: Dictionary = {}
## G4: club id -> the system id the club plays in its next match only (the match plan);
## the manager's usual system comes back once that match's result is in.
var match_systems: Dictionary = {}
## G4: how many systems a manager's playbook holds.
const PLAYBOOK_SIZE := 20
## P2: whether each round of the domestic season is played on worker threads (LiveSeason).
## The results are the same either way.
var parallel_rounds: bool = true
## G6: every season's domestic honours, oldest first: {"year", "nation", "league" (the top
## tier's champion), "cup"} per nation, for the champions screen.
var honours: Array[Dictionary] = []

## A command from the hub's screens: {"type": "tactics", "club": id, "values": {…}}.
## Returns "" when applied, else why not. UI code never changes the world itself.
func submit(command: Dictionary) -> String:
	# P2: anything the manager does may change a squad, so what was played ahead goes.
	_join_presimulation(false)
	match str(command.get("type", "")):
		"tactics":
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var values: Dictionary = command.get("values", {})
			for key in values:
				if TACTIC_RANGES.has(key):
					var bounds: Array = TACTIC_RANGES[key]
					if not (values[key] is float or values[key] is int) or float(values[key]) < float(bounds[0]) or float(values[key]) > float(bounds[1]):
						return "%s must be between %s and %s" % [key, bounds[0], bounds[1]]
				elif TACTIC_CHOICES.has(key):
					if not (TACTIC_CHOICES[key] as Array).has(values[key]):
						return "%s can't be %s" % [key, str(values[key])]
				elif key == "preferred_system":
					var owner := _manager_for(club_id)
					if not values[key] is String or owner == null or not owner.has_system(values[key]):
						return "no system called %s" % str(values[key])
				else:
					return "no tactic called %s" % key
			var manager := _manager_for(club_id)
			var team := _club_team(club_id)
			if manager == null or team == null:
				return "no manager for that club"
			for key in values:
				manager.set(key, float(values[key]) if TACTIC_RANGES.has(key) else values[key])
			_apply_manager(club_id)
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
		"lineup":
			# G5's pre-match: the starting six in system slot order (each plays their slot's role).
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var team := _club_team(club_id)
			var keys: Array = command.get("six", [])
			if keys.size() != 6:
				return "a lineup has six players"
			var six: Array[AthleteData] = []
			for key in keys:
				var athlete: AthleteData = null
				for candidate in team.match_players:
					if candidate.athlete_id == str(key):
						athlete = candidate
				if athlete == null:
					return "%s is not in the squad" % str(key)
				if six.has(athlete):
					return "%s is in the lineup twice" % athlete.last_name
				if team.unavailable.has(athlete):
					return "%s can't play yet (registered late)" % athlete.last_name
				six.append(athlete)
			team.court_players = six
			team.bench_players.clear()
			for athlete in team.match_players:
				if not six.has(athlete) and not team.unavailable.has(athlete):
					team.bench_players.append(athlete)
			team._sync_rotation_positions()
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
		"sign", "buy", "renew", "release":
			# E1/E2: the manager's squad business (Economy has the rules).
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var club := _club(club_id)
			var athlete := find_athlete(str(command.get("athlete", "")))
			if athlete == null:
				return "no such player"
			var wage := float(command.get("wage", 0.0))
			var seasons := int(command.get("seasons", 2))
			var problem := ""
			if str(command["type"]) in ["sign", "buy"]:
				problem = Economy.window_problem(world, club, current_day())
				if problem == "":
					problem = Registrations.limit_problem(world, club, current_day())
				if problem != "":
					return problem
			if str(command["type"]) == "renew" and Loans.on_loan(world, athlete):
				return "%s is here on loan: his parent club holds his contract" % athlete.last_name
			var previous := Economy.club_of(world, athlete)
			var previous_nation := previous.nation_id if previous != null else ""
			match str(command["type"]):
				"sign":
					problem = Economy.sign_free_agent(world, club, athlete, wage, seasons, season_year)
				"buy":
					problem = Economy.buy(world, club, athlete, float(command.get("fee", 0.0)), wage, seasons, season_year)
				"renew":
					problem = Economy.renew(club, athlete, wage, seasons, season_year)
				"release":
					problem = Economy.release(world, club, athlete, season_year)
			if problem == "":
				command_journal.append({"day": current_day(), "command": command.duplicate(true)})
				var what: String = {"sign": "signed", "buy": "bought", "renew": "renewed", "release": "released"}[str(command["type"])]
				_news("squad", "%s %s %s." % [club.name, what, "%s %s" % [athlete.first_name, athlete.last_name]],
					{"club": club_id, "athlete": athlete.athlete_id})
				if str(command["type"]) in ["sign", "buy"]:
					_late_registration_news(club, athlete, Registrations.register(world, club, athlete, previous_nation, current_day()))
			return problem
		"match_plan":
			# G5's pre-match: who serves first (the starting rotation) and the libero.
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var team := _club_team(club_id)
			var server := str(command.get("server", ""))
			if server != "" and not team.court_players.any(func(a: AthleteData) -> bool: return a.athlete_id == server):
				return "the first server must be in the starting six"
			var libero := str(command.get("libero", ""))
			if libero != "" and not team.bench_players.any(func(a: AthleteData) -> bool: return a.athlete_id == libero):
				return "the libero must come from the bench"
			var system_id := str(command.get("system", ""))
			var manager := _manager_for(club_id)
			if system_id != "" and (manager == null or not manager.has_system(system_id)):
				return "no system called %s" % system_id
			first_servers[club_id] = server
			team.team_strategy.libero_choice = libero
			if command.has("system"):
				if system_id == "":
					match_systems.erase(club_id)
				else:
					match_systems[club_id] = system_id
				_apply_manager(club_id)
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
		"save_system", "delete_system":
			# G4: the manager's playbook (systems as plain data, TeamSystem.to_dict()).
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var manager := _manager_for(club_id)
			if manager == null:
				return "no manager for that club"
			var problem := _save_system(manager, command) if str(command["type"]) == "save_system" \
				else _delete_system(manager, club_id, str(command.get("system_id", "")))
			if problem == "":
				_apply_manager(club_id)
				command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return problem
		"scout":
			# G3: send the scouts to follow a club's matches, or call them back.
			var club_id := str(command.get("club", ""))
			if not human_clubs.has(club_id):
				return "you don't manage that club"
			var target := str(command.get("target", ""))
			if _club(target) == null:
				return "no such club"
			if human_clubs.has(target):
				return "you see your own club's matches already"
			if bool(command.get("on", true)):
				if scouting.assignments.has(target):
					return "your scouts already follow %s" % _name(target)
				if scouting.assignments.size() >= Scouting.SCOUTS:
					return "your %d scouts are all busy" % Scouting.SCOUTS
				scouting.assignments.append(target)
			else:
				if not scouting.assignments.has(target):
					return "your scouts don't follow %s" % _name(target)
				scouting.assignments.erase(target)
			_sync_scouted_clubs()
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
		"ratings_visible":
			# G3's option: every player's ratings visible, without scouting.
			if not command.get("on") is bool:
				return "on is true or false"
			scouting.ratings_visible = command["on"]
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
		"accept_bid", "reject_bid":
			# E2 (decision 60): the answer to an AI club's bid for one of the manager's players.
			var bid: Dictionary = {}
			for pending in pending_bids:
				if pending["id"] == str(command.get("bid", "")):
					bid = pending
			if bid.is_empty() or int(bid["closes"]) < current_day():
				return "no such bid (it may have lapsed)"
			if not human_clubs.has(str(bid["club"])):
				return "you don't manage that club"
			var athlete := find_athlete(str(bid["athlete"]))
			var club := _club(str(bid["club"]))
			if str(command["type"]) == "reject_bid":
				pending_bids.erase(bid)
				command_journal.append({"day": current_day(), "command": command.duplicate(true)})
				return ""
			if str(bid.get("kind", "")) == "loan_offer":
				return _accept_loan_offer(bid, club, athlete, command)
			if athlete == null or not club.team.match_players.has(athlete):
				pending_bids.erase(bid)
				return "that player isn't in your squad any more"
			var problem := Economy.window_problem(world, club, current_day())
			if problem != "":
				return problem
			if str(bid.get("kind", "transfer")) == "loan":
				return _accept_loan_request(bid, club, athlete, command)
			var buyer := _club(str(bid["buyer"]))
			# A full squad releases its weakest player first, as it planned when it bid.
			if Economy._bid_problem(world, buyer, athlete, float(bid["wage"]), season_year) != "":
				pending_bids.erase(bid)
				return "the bid fell through: %s can't sign them now" % buyer.name
			Economy.make_room(world, buyer, season_year)
			problem = Economy.buy(world, buyer, athlete, float(bid["fee"]), float(bid["wage"]), 2, season_year)
			if problem != "":
				pending_bids.erase(bid)
				return "the bid fell through: %s" % problem
			pending_bids = pending_bids.filter(func(b: Dictionary) -> bool: return b["athlete"] != bid["athlete"])
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			_news("squad", "%s sold %s %s to %s for %s." % [club.name, athlete.first_name, athlete.last_name, buyer.name,
				Economy.money(float(bid["fee"]))], {"club": club.id, "athlete": athlete.athlete_id})
			return ""
		"loan_out", "loan_in", "exercise_option":
			return _loan_command(command)
		"take_job":
			var club_id := str(command.get("club", ""))
			if not job_offers.has(club_id):
				return "that club hasn't offered you a job"
			_move_human_to(club_id)
			command_journal.append({"day": current_day(), "command": command.duplicate(true)})
			return ""
	return "unknown command"

## Adds a system to the playbook, or replaces the one with its id. A new system gets the
## next free "custom-<n>" id here, so ids never depend on the client or the clock.
func _save_system(manager: ManagerData, command: Dictionary) -> String:
	var data: Variant = command.get("system")
	var problem := TeamSystem.problem_with(data)
	if problem != "":
		return problem
	var entry := TeamSystem.from_dict(data).to_dict()
	var existing: Variant = manager.playbook_entry(entry["id"])
	if existing != null:
		manager.systems[manager.systems.find(existing)] = entry
		return ""
	if manager.systems.size() >= PLAYBOOK_SIZE:
		return "the playbook holds %d systems" % PLAYBOOK_SIZE
	var number := 1
	while manager.playbook_entry("custom-%d" % number) != null:
		number += 1
	entry["id"] = "custom-%d" % number
	manager.systems.append(entry)
	return ""

## Removes a system from the playbook; a club that was going to play it plays the 5-1.
func _delete_system(manager: ManagerData, club_id: String, system_id: String) -> String:
	var entry: Variant = manager.playbook_entry(system_id)
	if entry == null:
		return "no system called %s in your playbook" % system_id
	manager.systems.erase(entry)
	if manager.preferred_system == system_id:
		manager.preferred_system = "five_one"
	if str(match_systems.get(club_id, "")) == system_id:
		match_systems.erase(club_id)
	return ""

## Sets a human club up the way its manager wants, with the match plan's system for the
## next match on top (G4).
func _apply_manager(club_id: String) -> void:
	var manager := _manager_for(club_id)
	var team := _club_team(club_id)
	if manager == null or team == null:
		return
	manager.apply_to(team)
	if match_systems.has(club_id):
		manager.play_system(team, str(match_systems[club_id]))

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
	return inbox.slice(before)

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
	var home := _club_team(data["home"])
	var away := _club_team(data["away"])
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
	if live_match == sim:
		live_match = null
	saved_match = {}
	var sets: Array = []
	for set_score in sim.score.previous_set_scores:
		sets.append(Vector2i(int(set_score[sim.team_a]), int(set_score[sim.team_b])))
	season.complete_awaiting(sets)

func _start_season(year: int) -> void:
	season_year = year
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
	calendar.schedule(GameDate.from_ymd(year + 1, CONTRACT_REMINDER.x, CONTRACT_REMINDER.y), "contract_reminder",
		{"year": year}, [], false)
	calendar.schedule(GameDate.from_ymd(year + 1, SEASON_END.x, SEASON_END.y), "season_end",
		{"year": year}, [Calendar.FLAG_YOUTH], true)
	_news("season_start", "The %d/%02d season starts in October." % [year, (year + 1) % 100], {"year": year})
	_schedule_transfer_windows(year)
	_schedule_ai_winter_windows(year)
	_set_expectations(year)

## The season's play Callable: the play policy (human leagues in detail) or the quick model.
func _play_for(year: int) -> Callable:
	var season_seed := hash([career_seed, "season", year])
	return SeasonRunner.policy_play(world, season_seed, _scouted_clubs, _on_played, _on_quick_result) if detailed_human_leagues \
		else SeasonRunner.quick_play(world, season_seed, _watched_clubs, _on_quick_result)

## G3: a detailed match has ended (maybe on a worker thread): if the manager's staff
## watched it (their club's or a scouted club's), its counts wait for its result.
func _on_played(home: String, away: String, game_key: String, sim: MatchSimulation) -> void:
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

## The kept timeline of a human club's match (decision 56), or null.
func replay(game_key: String) -> MatchTimeline:
	_watched_lock.lock()
	var data: Dictionary = replays.get(game_key, {})
	_watched_lock.unlock()
	return MatchTimeline.from_dict(data) if not data.is_empty() else null

## Matches can finish on worker threads (P2), so this takes the lock.
func _keep_replay(game_key: String, sim: MatchSimulation) -> void:
	var data := sim.timeline.to_dict()
	_watched_lock.lock()
	replays[game_key] = data
	_watched_lock.unlock()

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
## news. After the year's last one, the VNL's movements.
func _on_international(event: Dictionary, _calendar: Calendar) -> void:
	var competition: Dictionary = event["data"]
	var year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
	var circuit := world.international_circuit
	var entry := circuit.play_competition(world, year, competition,
		InternationalCircuit.quick_play(world, hash([career_seed, "international", year])), _rng)
	if not entry.is_empty():
		_call_up_news(entry, circuit)
		_news("international", "%s %d: %s win, ahead of %s." % [str(entry["id"]).capitalize(), year, entry["champion"],
			", ".join((entry["ranking"] as Array).slice(1, 3))], {"competition": entry["id"], "year": year})
	var list := InternationalCircuit.competitions_in(year)
	if str(list.back()["id"]) == str(competition["id"]):
		circuit.finish_year(world, year)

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
## have (E5's system choice); human managers keep the tactics they set.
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
	for pair in pairs:
		(pair[0] as ManagerData).apply_to(pair[1] as TeamData, (pair[0] as ManagerData).choose_system(pair[1] as TeamData, candidates))

func _on_result(data: Dictionary) -> void:
	_watched_lock.lock()
	var lines: Dictionary = _watched_lines.get(data["key"], {})
	_watched_lines.erase(data["key"])
	_watched_lock.unlock()
	if not lines.is_empty():
		scouting.record(lines, current_day())
	if not (human_clubs.has(data["home"]) or human_clubs.has(data["away"])):
		return
	for club_id in [data["home"], data["away"]]:
		if match_systems.has(club_id):
			# G4: the match plan's system was for this match only.
			match_systems.erase(club_id)
			_apply_manager(club_id)
	var sets: Array = data["sets"]
	var home_sets := 0
	for set_score in sets:
		home_sets += 1 if set_score.x > set_score.y else 0
	var away_sets := sets.size() - home_sets
	_news("result", "%s %d-%d %s (%s, %s)" % [_name(data["home"]), home_sets, away_sets, _name(data["away"]),
		data["competition"], data["round"]], {"competition": data["competition"], "home": data["home"], "away": data["away"]})

func _on_season_end(event: Dictionary, _calendar: Calendar) -> void:
	var outcomes := season.finish()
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
	_loan_end_news(Loans.end_season(world, year, human_clubs))
	var money_news := Economy.season_end(world, year, _finishes(outcomes), human_clubs, _rng)
	_board_review(outcomes, year)
	var transfers := Economy.ai_transfers(world, year + 1, human_clubs, _rng)
	_transfer_news(transfers)
	var report := AthleteLifecycle.run_year(world, year + 1, _rng, human_clubs)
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

## How many of the summer's AI transfers make the news: the biggest fees, and every one
## in or out of a club in the human manager's league.
const TRANSFER_HEADLINES := 5

func _transfer_news(transfers: Array) -> void:
	var watched := {}
	for club_id in human_clubs:
		var club := _club(club_id)
		var league := Economy.league_of(world, club)
		if league != null:
			for other in league.clubs:
				watched[other.id] = true
	var lines: PackedStringArray = []
	for index in range(transfers.size()):
		var move: Dictionary = transfers[index]
		var from: ClubData = move["from"]
		var to: ClubData = move["to"]
		if index < TRANSFER_HEADLINES or watched.has(from.id) or watched.has(to.id):
			var athlete: AthleteData = move["athlete"]
			lines.append("%s %s to %s from %s (%s)" % [athlete.first_name, athlete.last_name, to.name, from.name,
				Economy.money(float(move["fee"]))])
	if not lines.is_empty():
		_news("transfers", "The summer's transfers (%d in all): %s." % [transfers.size(), "; ".join(lines)], {})

## club id -> [tier, rank, league size] from a finished season's league tables (E3's prize
## money).
## The day (month, day) of the season's contract reminder.
const CONTRACT_REMINDER := Vector2i(2, 1)

## E2: news (and a stop) when each human club's transfer window opens and a week before it
## closes, for the season starting on 1 July `year`.
func _schedule_transfer_windows(year: int) -> void:
	var nations := {}
	for club_id in human_clubs:
		var league := Economy.league_of(world, _club(club_id))
		if league != null:
			nations[league.nation_id] = league.transfer_windows
	for nation_id in nations:
		for window in TransferWindows.in_season(nations[nation_id], year):
			var data := {"nation": nation_id, "name": window["name"], "closes": window["closes"]}
			data["phase"] = "open"
			if int(window["opens"]) > calendar.today:
				calendar.schedule(window["opens"], "transfer_window", data, [], true)
			elif int(window["closes"]) >= calendar.today:
				_on_transfer_window({"data": data}, calendar)
			var reminder := int(window["closes"]) - TransferWindows.CLOSING_REMINDER_DAYS
			if reminder > int(window["opens"]) and reminder >= calendar.today:
				data["phase"] = "closing"
				calendar.schedule(reminder, "transfer_window", data, [], true)

func _on_transfer_window(event: Dictionary, _calendar: Calendar) -> void:
	var data: Dictionary = event["data"]
	if not human_clubs.any(func(club_id: String) -> bool: return _club(club_id).nation_id == str(data["nation"])):
		return
	var closes := GameDate.describe(int(data["closes"]))
	var text: String = "The %s is open until %s: sign players in the Transfers tab." % [data["name"], closes] if data["phase"] == "open" \
		else "The %s closes in %d days, on %s." % [data["name"], TransferWindows.CLOSING_REMINDER_DAYS, closes]
	_news("transfer_window", text, data.duplicate())
	_raise_bids(str(data["nation"]), int(data["closes"]))

## E2 (decision 60): AI clubs bid for the players of the human clubs in `nation_id` whose
## window is open until `closes`; each bid is news and waits for accept_bid or reject_bid.
func _raise_bids(nation_id: String, closes: int) -> void:
	for club_id in human_clubs:
		var club := _club(club_id)
		if club == null or club.nation_id != nation_id:
			continue
		for bid in Economy.ai_bids(world, club, season_year, human_clubs, _rng):
			var athlete := find_athlete(str(bid["athlete"]))
			if pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == bid["athlete"] and b["buyer"] == bid["buyer"]):
				continue
			var entry := bid.duplicate()
			entry["id"] = "bid-%d" % _next_bid
			_next_bid += 1
			entry["club"] = club_id
			entry["closes"] = closes
			pending_bids.append(entry)
			_news("bid", "%s bid %s for %s %s (wage %s). Accept or reject it in the Transfers tab before %s." % [
				_name(str(bid["buyer"])), Economy.money(float(bid["fee"])), athlete.first_name, athlete.last_name,
				Economy.money(float(bid["wage"])), GameDate.describe(closes)], entry.duplicate())
		# E2: and AI clubs offer the club their spare youngsters on loan.
		for offer in Loans.ai_offers(world, club, season_year, human_clubs, _rng):
			if pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == offer["athlete"] and b["club"] == club_id):
				continue
			var athlete := find_athlete(str(offer["athlete"]))
			var entry := {"id": "bid-%d" % _next_bid, "kind": "loan_offer", "buyer": offer["lender"], "athlete": offer["athlete"],
				"fee": offer["fee"], "option": offer["option"], "wage": athlete.wage, "club": club_id, "closes": closes}
			_next_bid += 1
			pending_bids.append(entry)
			_news("bid", "%s offer you %s %s (aged %d, overall %.0f) on loan for the season, for a fee of %s%s (you pay the wage, %s). Accept or reject it in the Transfers tab before %s." % [
				_name(str(offer["lender"])), athlete.first_name, athlete.last_name, athlete.age_on(current_day()),
				athlete.overall(), Economy.money(float(offer["fee"])), Loans.option_text(float(offer["option"])),
				Economy.money(athlete.wage), GameDate.describe(closes)], entry.duplicate())
		# E2 (decision 61): and lower clubs ask to borrow its youngsters.
		for request in Loans.ai_requests(world, club, season_year, human_clubs, _rng):
			if pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == request["athlete"] and b["buyer"] == request["borrower"]):
				continue
			var athlete := find_athlete(str(request["athlete"]))
			var entry := {"id": "bid-%d" % _next_bid, "kind": "loan", "buyer": request["borrower"], "athlete": request["athlete"],
				"fee": request["fee"], "option": request["option"], "wage": athlete.wage, "club": club_id, "closes": closes}
			_next_bid += 1
			pending_bids.append(entry)
			_news("bid", "%s ask to borrow %s %s for the season, for a fee of %s%s. Accept or reject it in the Transfers tab before %s." % [
				_name(str(request["borrower"])), athlete.first_name, athlete.last_name, Economy.money(float(request["fee"])),
				Loans.option_text(float(request["option"])), GameDate.describe(closes)], entry.duplicate())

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

func _on_contract_reminder(event: Dictionary, _calendar: Calendar) -> void:
	var year := int(event["data"]["year"])
	for club_id in human_clubs:
		var ending: Array = _club(club_id).team.match_players.filter(func(a: AthleteData) -> bool: return a.contract_until <= year)
		if ending.is_empty():
			continue
		_news("contracts", "Contracts ending this season: %s. Renew them in the Squad tab before 30 June, or they leave." % ", ".join(
			ending.map(func(a: AthleteData) -> String: return "%s %s" % [a.first_name, a.last_name])), {"club": club_id})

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

# --- E6: the board and the job market ---------------------------------------------------

## How far above their own reputation a club may be and still offer a manager a job.
const OFFER_REACH := 0.1
## Offers a manager gets: after a sacking (at least this many), and unasked after a season.
const OFFERS_AFTER_SACKING := 3
const OFFERS_UNASKED := 2

## The human manager, or null.
func human_manager() -> ManagerData:
	for manager in world.managers:
		if manager.id == human_manager_id:
			return manager
	return null

## Every club's target for the season, from its squad's strength in its league.
func _set_expectations(year: int) -> void:
	expectations.clear()
	for nation_id in world.leagues_by_nation:
		var leagues: Array = world.leagues_by_nation[nation_id]
		for league in leagues:
			var below := 0
			for other in leagues:
				if other.tier == league.tier + 1:
					below = other.promotion_places
			expectations.merge(Board.expectations_for(league, below))
	for club in world.clubs:
		if not board_confidence.has(club.id):
			board_confidence[club.id] = Board.START_CONFIDENCE
	for club_id in human_clubs:
		var expectation: Dictionary = expectations.get(club_id, {})
		if not expectation.is_empty():
			_news("board", "The board's target for %d/%02d: %s (they rank your squad %s of %d). Their confidence in you is %d %%." % [
				year, (year + 1) % 100, expectation["text"], Board.ordinal(_strength_rank(club_id)), int(expectation["size"]),
				roundi(float(board_confidence.get(club_id, Board.START_CONFIDENCE)) * 100.0)], {"club": club_id})

## Where the board ranks the club's squad in its league (1 = strongest).
func _strength_rank(club_id: String) -> int:
	var club := _club(club_id)
	var expectation: Dictionary = expectations.get(club_id, {})
	var rank := 1
	for league in world.leagues:
		if league.id == str(expectation.get("league", "")):
			for other in league.clubs:
				if Board.strength(other.team) > Board.strength(club.team):
					rank += 1
	return rank

## The season's verdicts: every board judges its manager, AI managers who run out of
## confidence are replaced, the human may be sacked, and clubs with a new vacancy may make
## the human an offer.
func _board_review(outcomes: Dictionary, year: int) -> void:
	var finishes := _finishes(outcomes)
	var moved := {}
	var champions := {}
	for nation_id in outcomes:
		for club_id in outcomes[nation_id]["promoted"]:
			moved[club_id] = "promoted"
		for club_id in outcomes[nation_id]["relegated"]:
			moved[club_id] = "relegated"
		for league_outcome in outcomes[nation_id]["leagues"]:
			champions[str(league_outcome.get("champion", ""))] = true
	var vacancies: Array = []
	var day := current_day()
	var sacked_human := ""
	for club in world.clubs:
		var expectation: Dictionary = expectations.get(club.id, {})
		if expectation.is_empty() or not finishes.has(club.id):
			continue
		var verdict := Board.judge(float(board_confidence.get(club.id, Board.START_CONFIDENCE)), expectation,
			finishes[club.id], str(moved.get(club.id, "")), club.balance)
		board_confidence[club.id] = verdict["confidence"]
		var manager := _manager_for(club.id)
		if manager != null:
			manager.reputation = Board.reputation_after(manager.reputation, expectation, finishes[club.id],
				str(moved.get(club.id, "")), champions.has(club.id))
		if human_clubs.has(club.id):
			_news("board", "%s %s" % [club.name, verdict["text"]], {"club": club.id})
			if verdict["sacked"]:
				sacked_human = club.id
		elif verdict["sacked"]:
			_hire_ai_manager(club, year, day)
			vacancies.append(club.id)
	var manager := human_manager()
	if manager == null:
		return
	if sacked_human != "":
		var club := _club(sacked_human)
		manager.leave_job("club", day)
		_hire_ai_manager(club, year, day)
		club.team.is_human = false
		human_clubs.erase(sacked_human)
		_sync_scouted_clubs()
		first_servers.erase(sacked_human)
		job_offers = Board.offers_for(world, vacancies, manager.reputation, 0.0, OFFERS_AFTER_SACKING, sacked_human)
		if job_offers.size() < OFFERS_AFTER_SACKING:
			# Clubs further down will always take a manager on: the strongest of those
			# below the manager's reputation, from their own nation first.
			for extra in _clubs_that_would_hire(manager, sacked_human):
				if job_offers.size() >= OFFERS_AFTER_SACKING:
					break
				if not job_offers.has(extra):
					job_offers.append(extra)
		job_offers_required = not job_offers.is_empty()
		_news("sacked", "%s have sacked you. Choose your next club from the offers on the Home tab: %s." % [club.name,
			", ".join(job_offers.map(func(id: String) -> String: return _name(id)))], {"club": sacked_human})
	else:
		var current := _club(str(human_clubs[0])) if not human_clubs.is_empty() else null
		job_offers = Board.offers_for(world, vacancies, manager.reputation, OFFER_REACH, OFFERS_UNASKED,
			current.id if current != null else "").filter(func(id: String) -> bool:
				return current == null or _club(id).reputation > current.reputation)
		job_offers_required = false
		if not job_offers.is_empty():
			_news("offers", "Job offers: %s want you as their manager (Home tab). Ignore them to stay." % ", ".join(
				job_offers.map(func(id: String) -> String: return _name(id))), {})

## Clubs below the manager's reputation (not `excluding`), the manager's own nation first,
## then the strongest: they would sack their manager to hire this one.
func _clubs_that_would_hire(manager: ManagerData, excluding: String) -> Array:
	var candidates: Array = world.clubs.filter(func(club: ClubData) -> bool:
		return club.id != excluding and club.reputation <= manager.reputation)
	if candidates.is_empty():
		candidates = world.clubs.filter(func(club: ClubData) -> bool: return club.id != excluding)
	var home := _nation_of(excluding)
	candidates.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		if (a.nation_id == home) != (b.nation_id == home):
			return a.nation_id == home
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	return candidates.map(func(club: ClubData) -> String: return club.id)

## A new AI manager for `club` (the old one, if any, leaves), set up for the squad.
func _hire_ai_manager(club: ClubData, year: int, day: int) -> ManagerData:
	var old := _manager_for(club.id)
	if old != null and not old.is_human:
		old.leave_job("club", day)
	var wanted := clampf(club.reputation * 0.8 + 0.1, 0.0, 1.0)
	var manager := _unemployed_manager_for(club, wanted, day)
	if manager == null:
		manager = ManagerData.generate("M-%s-%d" % [club.id, year], club.nation_id, hash([career_seed, "manager", club.id, year]))
		manager.reputation = wanted
		world.managers.append(manager)
	manager.take_job(club.id, "club", day)
	world.manager_of[club.id] = manager.id
	manager.apply_to(club.team)
	board_confidence[club.id] = Board.START_CONFIDENCE
	return manager

## E6: an AI manager out of work whom the club would hire: no job at all, never at this
## club before, and with a reputation within REHIRE_BAND of what the club looks for (not
## more than that above it), the best reputation first, ties by id. Null if nobody fits.
## Managers sacked this day stay out for now (they are only just available).
func _unemployed_manager_for(club: ClubData, wanted: float, day: int) -> ManagerData:
	var best: ManagerData = null
	for manager in world.managers:
		if manager.is_human or manager.current_team("club") != "" or manager.current_team("national") != "":
			continue
		if absf(manager.reputation - wanted) > REHIRE_BAND or manager.history.is_empty():
			continue
		var fits := true
		for job in manager.history:
			if str(job["team"]) == club.id or int(job["to_day"]) >= day:
				fits = false
		if not fits:
			continue
		if best == null or manager.reputation > best.reputation or (manager.reputation == best.reputation and manager.id < best.id):
			best = manager
	return best

## How far an out-of-work manager's reputation may be from what a club looks for (E6).
const REHIRE_BAND := 0.1

## The human manager takes the job at `club_id` (E6): their old club, if any, hires an AI
## manager; the new club's manager leaves; the season's matches follow the manager.
func _move_human_to(club_id: String) -> void:
	var manager := human_manager()
	var day := current_day()
	for old_id in human_clubs.duplicate():
		var old := _club(old_id)
		manager.leave_job("club", day)
		_hire_ai_manager(old, season_year, day)
		old.team.is_human = false
		first_servers.erase(old_id)
		match_systems.erase(old_id)
	var club := _club(club_id)
	var previous := _manager_for(club_id)
	if previous != null:
		previous.leave_job("club", day)
	manager.take_job(club_id, "club", day)
	world.manager_of[club_id] = manager.id
	manager.apply_to(club.team)
	club.team.is_human = true
	human_clubs = [club_id]
	scouting.assignments.erase(club_id)
	_sync_scouted_clubs()
	board_confidence[club_id] = Board.START_CONFIDENCE
	job_offers.clear()
	job_offers_required = false
	if season != null:
		season.set_human_clubs(human_clubs)
		season.play = _play_for(season_year)
	var expectation: Dictionary = expectations.get(club_id, {})
	_news("new_job", "You are the new manager of %s.%s" % [club.name, "" if expectation.is_empty() else
		" The board's target: %s." % expectation["text"]], {"club": club_id})

## E2 (decision 61): accepting an AI club's request to borrow one of the manager's players.
func _accept_loan_request(request: Dictionary, club: ClubData, athlete: AthleteData, command: Dictionary) -> String:
	var problem := Economy.window_problem(world, club, current_day())
	if problem != "":
		return problem
	var borrower := _club(str(request["buyer"]))
	problem = Loans.borrow_problem(world, borrower, athlete, float(request["fee"]), season_year, true)
	if problem == "" and club.team.match_players.size() <= Economy.MIN_SQUAD:
		problem = "you'd have fewer than %d players" % (Economy.MIN_SQUAD)
	if problem != "":
		pending_bids.erase(request)
		return "the loan fell through: %s" % problem
	Loans.start(world, club, borrower, athlete, float(request["fee"]), float(request["option"]), season_year, true)
	pending_bids = pending_bids.filter(func(b: Dictionary) -> bool: return b["athlete"] != request["athlete"])
	command_journal.append({"day": current_day(), "command": command.duplicate(true)})
	_news("squad", "%s loaned %s %s to %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
		borrower.name, Economy.money(float(request["fee"])), Loans.option_text(float(request["option"]))],
		{"club": club.id, "athlete": athlete.athlete_id})
	return ""

## E2 (decision 61): the manager's own loans. "loan_out" {club, athlete, fee, option, borrower
## (optional: the most reputable interested club otherwise)}; "loan_in" {club, athlete, fee,
## option}; "exercise_option" {club, athlete}. Fees and options are money; option 0 is none.
func _loan_command(command: Dictionary) -> String:
	var club_id := str(command.get("club", ""))
	if not human_clubs.has(club_id):
		return "you don't manage that club"
	var club := _club(club_id)
	var athlete := find_athlete(str(command.get("athlete", "")))
	if athlete == null:
		return "no such player"
	var kind := str(command["type"])
	var fee := float(command.get("fee", 0.0))
	var option := maxf(float(command.get("option", 0.0)), 0.0)
	var text := ""
	if kind == "exercise_option":
		var loan := Loans.loan_of(world, athlete.athlete_id)
		if loan.is_empty() or loan["borrower"] != club_id:
			return "%s isn't here on loan" % athlete.last_name
		var problem := Loans.exercise(world, athlete.athlete_id, season_year)
		if problem != "":
			return problem
		text = "%s took up the option and bought %s %s from %s for %s." % [club.name, athlete.first_name, athlete.last_name,
			_name(str(loan["parent"])), Economy.money(float(loan["option"]))]
	else:
		if Loans.on_loan(world, athlete):
			return "%s is already on loan" % athlete.last_name
		var problem := Economy.window_problem(world, club, current_day())
		if problem != "":
			return problem
		if kind == "loan_out":
			if not club.team.match_players.has(athlete):
				return "not in your squad"
			if club.team.match_players.size() <= Economy.MIN_SQUAD:
				return "you'd have fewer than %d players" % Economy.MIN_SQUAD
			var keen := Loans.interested(world, club, athlete, fee, option, season_year, human_clubs)
			var borrower: ClubData = null
			for candidate in keen:
				if candidate.id == str(command.get("borrower", candidate.id)):
					borrower = candidate
					break
			if borrower == null:
				return "no club will take %s on loan for a fee of %s%s" % [athlete.last_name, Economy.money(fee),
					"" if option > 0.0 else " (an option to buy might tempt one)"]
			Loans.start(world, club, borrower, athlete, fee, option, season_year, true)
			text = "%s loaned %s %s to %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
				borrower.name, Economy.money(fee), Loans.option_text(option)]
		else:
			var parent := Economy.club_of(world, athlete)
			if parent == null:
				return "%s has no club: sign them as a free agent" % athlete.last_name
			if parent == club:
				return "already in the squad"
			if human_clubs.has(parent.id):
				return "that club is managed by a person"
			problem = Registrations.limit_problem(world, club, current_day())
			if problem != "":
				return problem
			problem = Loans.lend_problem(world, parent, athlete, fee, option, season_year)
			if problem == "":
				problem = Loans.borrow_problem(world, club, athlete, fee, season_year)
			if problem != "":
				return problem
			Loans.start(world, parent, club, athlete, fee, option, season_year)
			text = "%s borrowed %s %s from %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
				parent.name, Economy.money(fee), Loans.option_text(option)]
			_late_registration_news(club, athlete, Registrations.register(world, club, athlete, parent.nation_id, current_day()))
	command_journal.append({"day": current_day(), "command": command.duplicate(true)})
	_news("squad", text, {"club": club_id, "athlete": athlete.athlete_id})
	return ""

## News of the loans that ended at the season's end, for the human clubs.
func _loan_end_news(ended: Dictionary) -> void:
	for what in ["bought", "returned"]:
		for loan in ended[what]:
			for side in ["parent", "borrower"]:
				var club_id := str(loan[side])
				if not human_clubs.has(club_id):
					continue
				var athlete := find_athlete(str(loan["athlete"]))
				var athlete_name := "%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else str(loan["athlete"])
				var line := "%s took up the option to buy %s from %s for %s." % [_name(str(loan["borrower"])), athlete_name,
					_name(str(loan["parent"])), Economy.money(float(loan["option"]))] if what == "bought" \
					else "%s's loan at %s is over: back to %s." % [athlete_name, _name(str(loan["borrower"])), _name(str(loan["parent"]))]
				_news("squad", line, {"club": club_id, "athlete": str(loan["athlete"])})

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
	var title := str(entry["id"]).capitalize()
	var declined: Dictionary = entry.get("declined", {})
	for club_id in human_clubs:
		var club := _club(club_id)
		if club == null:
			continue
		var called: Array[String] = []
		var refused: Array[String] = []
		for athlete in club.team.match_players:
			var nation := athlete.nationality_id
			if (declined.get(nation, []) as Array).has(athlete.athlete_id):
				refused.append(athlete.last_name)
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

## E2: accepting an AI club's offer of one of its players on loan. A full squad stays full
## (the manager makes room first; the offer waits until it lapses).
func _accept_loan_offer(offer: Dictionary, club: ClubData, athlete: AthleteData, command: Dictionary) -> String:
	var lender := _club(str(offer["buyer"]))
	if athlete == null or lender == null or not lender.team.match_players.has(athlete) or Loans.on_loan(world, athlete):
		pending_bids.erase(offer)
		return "the offer fell through: the player is no longer available"
	var problem := Economy.window_problem(world, club, current_day())
	if problem == "":
		problem = Registrations.limit_problem(world, club, current_day())
	if problem == "":
		problem = Loans.borrow_problem(world, club, athlete, float(offer["fee"]), season_year)
	if problem != "":
		return problem
	Loans.start(world, lender, club, athlete, float(offer["fee"]), float(offer["option"]), season_year)
	_late_registration_news(club, athlete, Registrations.register(world, club, athlete, lender.nation_id, current_day()))
	pending_bids.erase(offer)
	command_journal.append({"day": current_day(), "command": command.duplicate(true)})
	_news("squad", "%s borrowed %s %s from %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
		lender.name, Economy.money(float(offer["fee"])), Loans.option_text(float(offer["option"]))],
		{"club": club.id, "athlete": athlete.athlete_id})
	return ""

# --- E2: AI clubs in the winter windows ---------------------------------------------------

## The first day of the year from which a window counts as a winter one (not the summer's).
const WINTER_FROM := Vector2i(11, 1)
## How much less often an AI club buys in a winter window than in the summer (a first guess).
const WINTER_ACTIVITY := 0.35

## E2: AI clubs buy in their league's winter windows too: an event on each day a winter window
## opens somewhere, for the season starting on 1 July `year`.
func _schedule_ai_winter_windows(year: int) -> void:
	var by_day := {}
	var winter_from := GameDate.from_ymd(year, WINTER_FROM.x, WINTER_FROM.y)
	for nation_id in world.leagues_by_nation:
		var leagues: Array = world.leagues_by_nation[nation_id]
		if leagues.is_empty():
			continue
		for window in TransferWindows.in_season((leagues[0] as LeagueData).transfer_windows, year):
			var opens := int(window["opens"])
			if opens < winter_from or opens < calendar.today or _limited_window((leagues[0] as LeagueData).transfer_windows, opens):
				continue
			if not by_day.has(opens):
				by_day[opens] = []
			if not (by_day[opens] as Array).has(nation_id):
				(by_day[opens] as Array).append(nation_id)
	var days: Array = by_day.keys()
	days.sort()
	for day in days:
		var nations: Array = by_day[day]
		nations.sort()
		calendar.schedule(day, "ai_winter_window", {"nations": nations, "year": year}, [], false)

## A winter window opens for some leagues: their AI clubs may buy from clubs whose own window
## is open that day, less often than in the summer. The squads change, so anything played
## ahead is thrown away (P2).
func _on_ai_winter_window(event: Dictionary, _calendar: Calendar) -> void:
	var data: Dictionary = event["data"]
	var buyers := {}
	for nation_id in data["nations"]:
		buyers[nation_id] = true
	var open := {}
	for nation_id in world.leagues_by_nation:
		var leagues: Array = world.leagues_by_nation[nation_id]
		if not leagues.is_empty() and not TransferWindows.open_on((leagues[0] as LeagueData).transfer_windows, calendar.today).is_empty():
			open[nation_id] = true
	var moves := Economy.ai_transfers(world, int(data["year"]), human_clubs, _rng, buyers, open, WINTER_ACTIVITY)
	if moves.is_empty():
		return
	if season != null:
		season.presimulated.clear()
	var home_nations := {}
	for club_id in human_clubs:
		home_nations[_club(club_id).nation_id] = true
	var local: Array = moves.filter(func(move: Dictionary) -> bool:
		return home_nations.has((move["to"] as ClubData).nation_id) or home_nations.has((move["from"] as ClubData).nation_id))
	for move in local.slice(0, 5):
		var athlete: AthleteData = move["athlete"]
		_news("transfers", "%s sign %s %s from %s (%s)." % [(move["to"] as ClubData).name, athlete.first_name, athlete.last_name,
			(move["from"] as ClubData).name, Economy.money(float(move["fee"]))], {})
	if local.size() > 5:
		_news("transfers", "%d more winter transfers in your league." % (local.size() - 5), {})

## E2: a player registered late plays only from a later round (Registrations.gd).
func _late_registration_news(club: ClubData, athlete: AthleteData, from_round: int) -> void:
	if from_round > 0:
		_news("squad", "%s %s was registered after the window's first period: he plays from round %d of the league." % [
			athlete.first_name, athlete.last_name, from_round], {"club": club.id, "athlete": athlete.athlete_id})

## Whether the window opening on `day` limits signings (Italy's extra registration): the AI
## market doesn't run in those.
static func _limited_window(windows: Array, day: int) -> bool:
	return TransferWindows.open_on(windows, day).has("max_signings")
