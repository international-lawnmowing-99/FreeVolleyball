class_name InternationalCircuit
extends RefCounted

## The national teams' year (C5): which international competitions happen in a year,
## when, who qualifies (the GDD's rules), playing them, and the world ranking and
## history they leave behind. Plain data in, plain data out, so a save can keep it (P1).
##
## The cycle:
## - **Nations League (VNL)** every year from late May: VNL_SIZE members. The last is
##   relegated and the highest-ranked nation not in it comes in.
## - **Olympic Games** every four years (OLYMPIC_YEAR_ANCHOR, +4, …) from late July: the
##   host, the continental champions from two years before, the top three of the
##   previous year's World Championship and the top three in the ranking not already in,
##   then the next best ranked up to twelve.
## - **Continental championships** every two years, in even years (so an Olympic year's
##   "two years before" has them), from late August: up to CONTINENTAL_MAX of each
##   confederation's nations by ranking, the host always in.
## - **World Championship** in odd years (so an Olympics has "the previous year's"), from
##   mid-September: the host, the holder, the top three of each continental championship of
##   the year before, the rest by ranking, 32 in all.
##
## The years, dates, sizes and the way hosts are picked are placeholders for the user to
## confirm (ROADMAP section 6). Multi-sport games and qualification tournaments come later.
## Every random roll (hosts) uses the RNG passed in.

const OLYMPIC_YEAR_ANCHOR := 2028
const VNL_SIZE := 16
const CONTINENTAL_MAX := 24
const WORLD_CHAMPIONSHIP_SIZE := 32
const OLYMPICS_SIZE := 12
## Start dates (month, day). Club seasons (C3) run from autumn to spring around these.
const VNL_START := Vector2i(5, 27)
const OLYMPICS_START := Vector2i(7, 27)
const CONTINENTAL_START := Vector2i(8, 26)
const WORLD_CHAMPIONSHIP_START := Vector2i(9, 12)
## Ranking points a national team starts with: BASE + PER_RATING × (its starting six's
## mean overall − the world's mean), at least 0. Only used when the ranking is empty.
const STARTING_POINTS_BASE := 200.0
const STARTING_POINTS_PER_RATING := 10.0
## Hosts are drawn from the best-ranked share of the eligible nations.
const HOST_POOL_SHARE := 0.4

var ranking := WorldRanking.new()
var vnl_members: Array[String] = []
## "year|competition id" -> {"entrants" (seeding order), "host", "ranking" (final order),
## "champion", "start_day"}.
var history: Dictionary = {}

static func is_olympic_year(year: int) -> bool:
	return posmod(year - OLYMPIC_YEAR_ANCHOR, 4) == 0

static func has_continental_championships(year: int) -> bool:
	return posmod(year, 2) == 0

static func has_world_championship(year: int) -> bool:
	return posmod(year, 2) == 1

## The competitions of `year` in the order they start: [{"id", "kind" (WorldRanking
## match weight), "start_day", "confederation" ("" for worldwide)}].
static func competitions_in(year: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = [_competition("vnl", "nations_league", year, VNL_START)]
	if is_olympic_year(year):
		list.append(_competition("olympics", "olympics", year, OLYMPICS_START))
	if has_continental_championships(year):
		for confederation in NationCatalogue.CONFEDERATIONS:
			var entry := _competition("continental_%s" % confederation, "continental_championship", year, CONTINENTAL_START)
			entry["confederation"] = confederation
			list.append(entry)
	if has_world_championship(year):
		list.append(_competition("world_championship", "world_championship", year, WORLD_CHAMPIONSHIP_START))
	return list

## Puts `year`'s competitions on the calendar as "international_competition" events.
static func schedule(calendar: Calendar, year: int) -> void:
	for competition in competitions_in(year):
		calendar.schedule(int(competition["start_day"]), "international_competition", competition.duplicate(), [Calendar.FLAG_MATCHES])

## Plays every competition of `year` in order with `play` (a CompetitionRunner play
## Callable over nation ids), updating the ranking after each, then moves teams in and out
## of the VNL. Returns the history entries of the year, in order.
func run_year(world: SimulationWorldState, year: int, play: Callable, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var played: Array[Dictionary] = []
	for competition in competitions_in(year):
		var entry := play_competition(world, year, competition, play, rng)
		if not entry.is_empty():
			played.append(entry)
	finish_year(world, year)
	return played

## Plays one of `year`'s competitions (from competitions_in) on its day: the career loop
## (G2) calls this from the calendar, run_year for a whole year at once. Returns its history
## entry, or {} if fewer than two teams entered.
func play_competition(world: SimulationWorldState, year: int, competition: Dictionary, play: Callable,
		rng: RandomNumberGenerator) -> Dictionary:
	seed_ranking(world)
	if vnl_members.is_empty():
		vnl_members.assign(_ranked_nations(world).slice(0, VNL_SIZE))
	var id := str(competition["id"])
	# The VNL tours several countries, so it has no single host.
	var host := "" if id == "vnl" else _pick_host(world, str(competition["confederation"]), rng)
	var teams := entrants(world, competition, year, host)
	if teams.size() < 2:
		return {}
	var format := _format_for(competition, teams.size(), _gender(world))
	var prefix := "%d|%s|" % [year, id]
	var keyed := func(home: String, away: String, game_key: String) -> Array:
		return play.call(home, away, prefix + game_key)
	var outcome := CompetitionRunner.run(format, teams, keyed)
	ranking.apply_all(outcome["results"], str(competition["kind"]))
	var entry := {"year": year, "id": id, "entrants": teams, "host": host, "ranking": outcome["ranking"],
		"champion": outcome["champion"], "start_day": competition["start_day"]}
	history["%d|%s" % [year, id]] = entry
	return entry

## After the year's last competition: the VNL's last place makes way.
func finish_year(world: SimulationWorldState, year: int) -> void:
	_relegate_and_promote(world, year)

## Who plays `competition` in `year`, in seeding order (best ranked first).
func entrants(world: SimulationWorldState, competition: Dictionary, year: int, host: String = "") -> Array[String]:
	var ranked := _ranked_nations(world)
	var chosen: Array[String] = []
	match str(competition["id"]):
		"vnl":
			chosen.assign(vnl_members.filter(func(id: String) -> bool: return ranked.has(id)))
		"olympics":
			_add(chosen, host, ranked)
			for confederation in NationCatalogue.CONFEDERATIONS:
				_add(chosen, champion_of(year - 2, "continental_%s" % confederation), ranked)
			for team in top_of(year - 1, "world_championship", 3):
				_add(chosen, team, ranked)
			var from_ranking := 0
			for team in ranked:
				if from_ranking >= 3:
					break
				if not chosen.has(team):
					chosen.append(team)
					from_ranking += 1
			_fill(chosen, ranked, OLYMPICS_SIZE)
		"world_championship":
			_add(chosen, host, ranked)
			_add(chosen, champion_of(year - 2, "world_championship"), ranked)
			for confederation in NationCatalogue.CONFEDERATIONS:
				for team in top_of(year - 1, "continental_%s" % confederation, 3):
					_add(chosen, team, ranked)
			_fill(chosen, ranked, WORLD_CHAMPIONSHIP_SIZE)
		_:
			var members := ranked.filter(func(id: String) -> bool:
				return _confederation_of(world, id) == str(competition["confederation"]))
			_add(chosen, host, members)
			_fill(chosen, members, _continental_size(members.size()))
	chosen = chosen.slice(0, _size_cap(str(competition["id"]), chosen.size()))
	# Seeding follows the ranking.
	chosen.sort_custom(func(a: String, b: String) -> bool: return ranked.find(a) < ranked.find(b))
	return chosen

func champion_of(year: int, id: String) -> String:
	return str(history.get("%d|%s" % [year, id], {}).get("champion", ""))

func top_of(year: int, id: String, count: int) -> Array:
	var final: Array = history.get("%d|%s" % [year, id], {}).get("ranking", [])
	return final.slice(0, count)

## Gives every national team starting points from its strength, if the ranking is empty.
func seed_ranking(world: SimulationWorldState) -> void:
	if not ranking.points.is_empty():
		return
	var strengths := {}
	var total := 0.0
	for nation_id in world.national_team_by_nation:
		var strength := _strength(world.national_team_by_nation[nation_id])
		strengths[nation_id] = strength
		total += strength
	if strengths.is_empty():
		return
	var mean := total / strengths.size()
	for nation_id in strengths:
		ranking.points[nation_id] = maxf(STARTING_POINTS_BASE + STARTING_POINTS_PER_RATING * (float(strengths[nation_id]) - mean), 0.0)

## A play Callable for national teams by nation id with the quick model (M11), seeded per
## game. Used for every international match until the play policy covers national teams.
static func quick_play(world: SimulationWorldState, circuit_seed: int) -> Callable:
	var teams: Dictionary = world.national_team_by_nation
	var rules := RulesProfile.fivb_senior_event(_gender(world))
	return func(home: String, away: String, game_key: String) -> Array:
		return QuickMatchModel.play(teams[home], teams[away], rules, absi(hash("%d|%s" % [circuit_seed, game_key])))

func to_dict() -> Dictionary:
	return {"ranking": ranking.to_dict(), "vnl_members": vnl_members.duplicate(), "history": history.duplicate(true)}

static func from_dict(data: Dictionary) -> InternationalCircuit:
	var circuit := InternationalCircuit.new()
	circuit.ranking = WorldRanking.from_dict(data.get("ranking", {}))
	circuit.vnl_members.assign(data.get("vnl_members", []))
	circuit.history = (data.get("history", {}) as Dictionary).duplicate(true)
	return circuit

# --- internals ---------------------------------------------------------------

static func _competition(id: String, kind: String, year: int, start: Vector2i) -> Dictionary:
	return {"id": id, "kind": kind, "start_day": GameDate.from_ymd(year, start.x, start.y), "confederation": ""}

## Nations with a national team that can field six, best ranked first.
func _ranked_nations(world: SimulationWorldState) -> Array[String]:
	var nations: Array[String] = []
	for nation_id in world.national_team_by_nation:
		var team: TeamData = world.national_team_by_nation[nation_id]
		if team.court_players.size() >= 6:
			nations.append(nation_id)
	nations.sort_custom(func(a: String, b: String) -> bool:
		var x := ranking.points_of(a)
		var y := ranking.points_of(b)
		if not is_equal_approx(x, y):
			return x > y
		return a < b)
	return nations

func _pick_host(world: SimulationWorldState, confederation: String, rng: RandomNumberGenerator) -> String:
	var eligible := _ranked_nations(world).filter(func(id: String) -> bool:
		return confederation == "" or _confederation_of(world, id) == confederation)
	if eligible.is_empty():
		return ""
	var pool := eligible.slice(0, maxi(ceili(eligible.size() * HOST_POOL_SHARE), 1))
	return pool[rng.randi_range(0, pool.size() - 1)]

func _relegate_and_promote(world: SimulationWorldState, year: int) -> void:
	var final: Array = history.get("%d|vnl" % year, {}).get("ranking", [])
	if final.is_empty():
		return
	var last := str(final[final.size() - 1])
	for team in _ranked_nations(world):
		if not vnl_members.has(team):
			vnl_members.erase(last)
			vnl_members.append(team)
			return

static func _format_for(competition: Dictionary, teams: int, gender: RulesProfile.Gender) -> CompetitionFormat:
	match str(competition["kind"]):
		"nations_league":
			return CompetitionFormat.nations_league(gender)
		"olympics":
			return CompetitionFormat.olympics(gender)
		"world_championship":
			return CompetitionFormat.world_championship(gender)
		_:
			return CompetitionFormat.continental_championship(teams, gender)

## The largest multiple of four up to CONTINENTAL_MAX the confederation can fill (pools of
## four), or everyone when it has fewer than four.
static func _continental_size(available: int) -> int:
	if available < 4:
		return available
	return mini(available, CONTINENTAL_MAX) / 4 * 4

func _size_cap(id: String, current: int) -> int:
	match id:
		"vnl":
			return VNL_SIZE
		"olympics":
			return OLYMPICS_SIZE
		"world_championship":
			return WORLD_CHAMPIONSHIP_SIZE
		_:
			return current

static func _add(chosen: Array[String], team: String, eligible: Array) -> void:
	if team != "" and eligible.has(team) and not chosen.has(team):
		chosen.append(team)

static func _fill(chosen: Array[String], ranked: Array, size: int) -> void:
	for team in ranked:
		if chosen.size() >= size:
			return
		if not chosen.has(team):
			chosen.append(team)

static func _confederation_of(world: SimulationWorldState, nation_id: String) -> String:
	var nation: NationData = world.nations.get_nation(nation_id) if world.nations != null else null
	return nation.confederation if nation != null else ""

static func _gender(world: SimulationWorldState) -> RulesProfile.Gender:
	return world.generation_settings.gender if world.generation_settings != null else world.gender

## The mean overall of a team's starting six.
static func _strength(team: TeamData) -> float:
	if team.court_players.is_empty():
		return 0.0
	var total := 0.0
	for athlete in team.court_players:
		total += athlete.overall()
	return total / team.court_players.size()
