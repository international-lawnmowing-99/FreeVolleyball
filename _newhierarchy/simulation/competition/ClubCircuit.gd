class_name ClubCircuit
extends RefCounted

## Club competitions beyond a nation's own (C4): the continental club competitions and the
## Club World Championship, qualified from the domestic seasons (C3's `SeasonRunner.outcomes`)
## of the season before. Plain data in, plain data out, so a save can keep it (P1), like
## InternationalCircuit.
##
## They follow the 2025/26 editions (real-world data, user 2026-12-03). `competitions_in(y)`
## lists those of the club season starting in year y, in date order; each is played whole on
## the day it ends (the career reveals its result then), and its history is kept under the
## calendar year of that day:
## - **Club World Championship**, mid-December of y (2025: 16–21 December): the host
##   nation's champion; the champion and runner-up of the CEV Champions League, the South
##   American and the Asian competitions, and the African champion, all from the season
##   before; eight in two pools of four, crossed semi-finals and medal matches. A place
##   without a result yet (the first season) goes to that confederation's strongest
##   league's champion, then runner-up.
## - **South American Club Championship**, February of y+1: eight clubs, two pools of four.
## - **African Club Championship**, late April of y+1: sixteen, four pools of four.
## - **AVC Champions League**, mid-May of y+1: twelve, one per nation (its league
##   champion, in the order of the national teams' world ranking), four pools of three.
## - **CEV Champions League**, its Final Four in mid-May of y+1: the holder, then each
##   nation's top-league clubs in finishing order, more places for stronger leagues
##   (ENTRY_PLACES by association rank), up to CEV_MAX. Past CEV_DIRECT + 2, the rest play
##   a qualifying round for two places (two knockouts); then five pools of four, the pool
##   winners straight to the quarter-finals and the runners-up and best third in play-offs
##   (the knockout's first round, with byes for the pool winners); play-offs and
##   quarter-finals are best of three, standing in for two legs and a golden set.
## NORCECA has no men's club championship at present, so it has none here.
##
## Club coefficients (C6): every continental match a club plays earns it points
## (WIN_POINTS a win, KNOCKOUT_POINTS for each knockout match played, CHAMPION_POINTS for
## the title), kept per year. A club's coefficient is its points over the last
## COEFFICIENT_YEARS years; an association's is, per year, its clubs' points divided by
## how many it entered, summed over the same years. Places and seeding follow them; before
## anyone has points (the first year) and to break ties, squad strength stands in (the
## mean strength of the nation's top-tier clubs). Every random roll (the Club World
## Championship's host) uses the RNG passed in.

const CLUB_WORLD_SIZE := 8
## Club World Championship places by confederation (plus the host's champion).
const CLUB_WORLD_PLACES := {"CEV": 2, "CSV": 2, "AVC": 2, "CAVB": 1}
const CLUB_WORLD_START := Vector2i(12, 16)
const CEV_MAX := 32
const CEV_DIRECT := 18
## Places in the CEV Champions League by association rank: the best three leagues send
## three clubs, the next three two, the rest one (2025/26: Italy 3, Poland 3, Turkey 2,
## Germany 2, Belgium 2, France 1, plus wild cards).
const ENTRY_PLACES: Array[int] = [3, 3, 3, 2, 2, 2]
## The continental competitions: name, the day it ends (month, day of the next year),
## places by association rank (one per nation after the list; "champions" for one per
## nation), size, pools, how many go through per pool, and the knockout's series lengths.
const CONTINENTAL := {
	"CSV": {"name": "CSV South American Club Championship", "end": Vector2i(2, 22), "places": [2, 2],
		"size": 8, "pools": 2, "advance": 2, "best_of": 1},
	"CAVB": {"name": "CAVB African Club Championship", "end": Vector2i(5, 3), "places": [3, 3, 2, 2],
		"size": 16, "pools": 4, "advance": 2, "best_of": 1},
	"AVC": {"name": "AVC Champions League", "end": Vector2i(5, 17), "places": "champions",
		"size": 12, "pools": 4, "advance": 2, "best_of": 1},
	"CEV": {"name": "CEV Champions League", "end": Vector2i(5, 17), "places": ENTRY_PLACES,
		"size": 20, "pools": 5, "advance": 2, "best_third": 1, "best_of": [3, 3, 1, 1]},
}
const NAMES := {
	"CEV": "CEV Champions League", "AVC": "AVC Champions League", "CAVB": "CAVB African Club Championship",
	"CSV": "CSV South American Club Championship",
}

const WIN_POINTS := 2.0
const KNOCKOUT_POINTS := 1.0
const CHAMPION_POINTS := 2.0
const COEFFICIENT_YEARS := 5

## "year|id" -> {"year", "id", "name", "entrants", "host", "ranking", "champion", "start_day",
## "stages" (its tables and bracket, CompetitionSummary; G6.1)}.
var history: Dictionary = {}
## "year|id" -> {"host", "entrants"}: the season's club competitions drawn at its start
## (draw()), so the nations taking part can pause their leagues and cups for them (C3.2 and
## C3.3, decisions 53 and 57). Each is used and dropped when it is played.
var drawn: Dictionary = {}
## Year (as a string, for saving) -> {club id: coefficient points earned that year in its
## continental competition}. The Club World Championship earns none.
var coefficient_points: Dictionary = {}

## The competitions of the club season starting in `year`, in date order. "start_day" is
## the day each is played (its last day).
static func competitions_in(year: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	list.append({"id": "club_world_championship", "kind": "club_world", "confederation": "",
		"name": "Club World Championship", "start_day": GameDate.from_ymd(year, CLUB_WORLD_START.x, CLUB_WORLD_START.y)})
	for confederation in ["CSV", "CAVB", "AVC", "CEV"]:
		var shape: Dictionary = CONTINENTAL[confederation]
		var end: Vector2i = shape["end"]
		list.append({"id": "club_%s" % confederation, "kind": "continental_club", "confederation": confederation,
			"name": shape["name"], "start_day": GameDate.from_ymd(year + 1, end.x, end.y)})
	return list

static func schedule(calendar: Calendar, year: int) -> void:
	for competition in competitions_in(year):
		calendar.schedule(int(competition["start_day"]), "club_competition", competition.duplicate(), [Calendar.FLAG_MATCHES])

## Plays the club competitions of the season starting in `year` with `play` (a CompetitionRunner play Callable over club
## ids, such as SeasonRunner.quick_play), qualified from `domestic`, the SeasonRunner
## outcomes of the season just finished. Returns the year's history entries in order.
func run_year(world: SimulationWorldState, year: int, domestic: Dictionary, play: Callable,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var played: Array[Dictionary] = []
	for competition in competitions_in(year):
		var on_year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
		var entry := play_competition(world, on_year, competition, domestic, play, rng)
		if not entry.is_empty():
			played.append(entry)
	return played

## Plays one of `year`'s competitions on its day (the career loop's calendar calls this).
## Returns its history entry, or {} if fewer than two clubs entered.
func play_competition(world: SimulationWorldState, year: int, competition: Dictionary, domestic: Dictionary,
		play: Callable, rng: RandomNumberGenerator) -> Dictionary:
	var id := str(competition["id"])
	var host := ""
	var teams: Array[String] = []
	var key := "%d|%s" % [year, id]
	if drawn.has(key):
		host = str(drawn[key]["host"])
		teams.assign(drawn[key]["entrants"])
		drawn.erase(key)
	else:
		if id == "club_world_championship":
			host = _pick_host(world, domestic, year, rng)
		teams = entrants(world, competition, year, domestic, host)
	if teams.size() < 2:
		return {}
	var prefix := "%d|%s|" % [year, id]
	var keyed := func(home: String, away: String, game_key: String) -> Array:
		return play.call(home, away, prefix + game_key)
	var qualifying: Array = []
	if str(competition["confederation"]) == "CEV" and teams.size() > CEV_DIRECT + 2:
		var through := _qualify(teams, keyed, _gender(world), qualifying)
		teams = through
	var format := _format_for(competition, teams.size(), _gender(world))
	var outcome := CompetitionRunner.run(format, teams, keyed)
	if str(competition["kind"]) == "continental_club":
		_earn_points(year, teams, outcome)
		if not qualifying.is_empty():
			_earn_points(year, [], {"results": qualifying, "champion": ""})
	var entry := {"year": year, "id": id, "name": competition["name"], "entrants": teams, "host": host,
		"ranking": outcome["ranking"], "champion": outcome["champion"], "start_day": competition["start_day"],
		"stages": CompetitionSummary.compact(outcome)}
	history["%d|%s" % [year, id]] = entry
	return entry

## Draws every club competition of the season starting in `year` now (the Club World
## Championship's host, and each one's entrants from `domestic` and the finals already
## played), keeps them for when they are played, and returns them in date order as
## [{"id", "host", "entrants", "span": Vector2i, "nations": [nation ids with a club in it]}].
## Entrants don't change between now and then: the club coefficients that seed them only
## move with continental matches, and each competition qualifies from the season before.
func draw(world: SimulationWorldState, year: int, domestic: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for competition in competitions_in(year):
		var host := _pick_host(world, domestic, year, rng) if str(competition["id"]) == "club_world_championship" else ""
		var teams := entrants(world, competition, year, domestic, host)
		var on_year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
		drawn["%d|%s" % [on_year, competition["id"]]] = {"host": host, "entrants": teams.duplicate()}
		var nations: Array = []
		for club_id in teams:
			var nation := _club_nation(world, club_id)
			if nation != "" and not nations.has(nation):
				nations.append(nation)
		nations.sort()
		out.append({"id": competition["id"], "host": host, "entrants": teams, "span": CalendarClashes.span_of(competition),
			"nations": nations})
	return out

## The Club World Championship of draw(), for callers that only want it.
func draw_club_world(world: SimulationWorldState, year: int, domestic: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return draw(world, year, domestic, rng)[0]

## Who plays `competition` in `year`, in seeding order.
func entrants(world: SimulationWorldState, competition: Dictionary, year: int, domestic: Dictionary,
		host: String = "") -> Array[String]:
	var chosen: Array[String] = []
	if str(competition["kind"]) == "club_world":
		var host_champion := _league_champion(domestic, host)
		if host_champion != "":
			chosen.append(host_champion)
		var strengths := _club_strengths(world)
		for confederation in CLUB_WORLD_PLACES:
			var places: int = CLUB_WORLD_PLACES[confederation]
			var final: Array = history.get("%d|club_%s" % [year, confederation], {}).get("ranking", [])
			if final.is_empty():
				# No continental result yet: the strongest league's champion, then runner-up.
				var associations := association_ranking(world, confederation, domestic, year)
				final = _league_ranking(domestic, associations[0]) if not associations.is_empty() else []
			var taken := 0
			for club_id in final:
				if taken >= places:
					break
				if not chosen.has(club_id):
					chosen.append(club_id)
					taken += 1
		# Any place still open: the strongest clubs of the confederations' top leagues.
		if chosen.size() < CLUB_WORLD_SIZE:
			var others: Array = []
			for confederation in CLUB_WORLD_PLACES:
				for nation_id in association_ranking(world, confederation, domestic, year):
					for club_id in _league_ranking(domestic, nation_id).slice(0, 3):
						if not chosen.has(club_id):
							others.append(club_id)
			others.sort_custom(func(a: String, b: String) -> bool: return float(strengths.get(a, 0.0)) > float(strengths.get(b, 0.0)))
			for club_id in others:
				if chosen.size() >= CLUB_WORLD_SIZE:
					break
				chosen.append(club_id)
		chosen = chosen.slice(0, CLUB_WORLD_SIZE)
		_seed(chosen, year, strengths)
		return chosen
	var confederation := str(competition["confederation"])
	var shape: Dictionary = CONTINENTAL.get(confederation, {})
	var associations := association_ranking(world, confederation, domestic, year)
	if str(shape.get("places", "")) == "champions":
		var ranked_nations: Array = associations
		if world.international_circuit != null and not world.international_circuit.ranking.points.is_empty():
			var ranking: Array = world.international_circuit.ranking.ranked()
			ranked_nations = associations.duplicate()
			ranked_nations.sort_custom(func(a: String, b: String) -> bool:
				return _rank_or_last(ranking, a) < _rank_or_last(ranking, b))
		for nation_id in ranked_nations:
			var champion := _league_champion(domestic, nation_id)
			if champion != "" and not chosen.has(champion):
				chosen.append(champion)
	else:
		var holder := champion_of(year - 1, "club_%s" % confederation)
		if holder != "" and _club_nation(world, holder) != "" and associations.has(_club_nation(world, holder)):
			chosen.append(holder)
		var places_list: Array = shape.get("places", [])
		for rank in range(associations.size()):
			var places: int = int(places_list[rank]) if rank < places_list.size() else 1
			var finish: Array = _league_ranking(domestic, associations[rank])
			var taken := 0
			for club_id in finish:
				if taken >= places:
					break
				if not chosen.has(club_id):
					chosen.append(club_id)
				taken += 1
	var cap: int = CEV_MAX if confederation == "CEV" else int(shape.get("size", chosen.size()))
	chosen = chosen.slice(0, mini(chosen.size(), cap))
	_seed(chosen, year, _club_strengths(world))
	return chosen

func champion_of(year: int, id: String) -> String:
	return str(history.get("%d|%s" % [year, id], {}).get("champion", ""))

## A confederation's nations that played a domestic season, strongest association
## first: by association coefficient for the years before `year`, then squad strength.
func association_ranking(world: SimulationWorldState, confederation: String, domestic: Dictionary, year: int = 0) -> Array:
	var strengths := _club_strengths(world)
	var nation_of := _club_nations(world)
	var scored: Array = []
	for nation_id in domestic:
		if _confederation_of(world, nation_id) != confederation:
			continue
		var top: Array = _league_ranking(domestic, nation_id)
		if top.is_empty():
			continue
		var total := 0.0
		for club_id in top:
			total += float(strengths.get(club_id, 0.0))
		scored.append([nation_id, association_coefficient(nation_id, year, nation_of), total / top.size()])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[1] != b[1]:
			return a[1] > b[1]
		return a[2] > b[2] or (a[2] == b[2] and str(a[0]) < str(b[0])))
	return scored.map(func(row: Array) -> String: return str(row[0]))

## A club's coefficient for seeding in `year`: its points over the COEFFICIENT_YEARS before.
func club_coefficient(club_id: String, year: int) -> float:
	var total := 0.0
	for past in range(year - COEFFICIENT_YEARS, year):
		total += float(coefficient_points.get(str(past), {}).get(club_id, 0.0))
	return total

## An association's coefficient for `year`: per year before it, its clubs' points over
## how many clubs it entered, summed. `nation_of` maps club ids to nations.
func association_coefficient(nation_id: String, year: int, nation_of: Dictionary) -> float:
	var total := 0.0
	for past in range(year - COEFFICIENT_YEARS, year):
		var points: Dictionary = coefficient_points.get(str(past), {})
		var sum := 0.0
		var entered := 0
		for club_id in points:
			if str(nation_of.get(club_id, "")) == nation_id:
				sum += float(points[club_id])
				entered += 1
		if entered > 0:
			total += sum / entered
	return total

func to_dict() -> Dictionary:
	return {"history": history.duplicate(true), "coefficient_points": coefficient_points.duplicate(true),
		"drawn": drawn.duplicate(true)}

static func from_dict(data: Dictionary) -> ClubCircuit:
	var circuit := ClubCircuit.new()
	circuit.history = (data.get("history", {}) as Dictionary).duplicate(true)
	circuit.coefficient_points = (data.get("coefficient_points", {}) as Dictionary).duplicate(true)
	circuit.drawn = (data.get("drawn", {}) as Dictionary).duplicate(true)
	return circuit

# --- internals ---------------------------------------------------------------

## The host of the Club World Championship, drawn from the strongest association of each
## confederation.
func _pick_host(world: SimulationWorldState, domestic: Dictionary, year: int, rng: RandomNumberGenerator) -> String:
	var candidates: Array = []
	for confederation in NationCatalogue.CONFEDERATIONS:
		var ranked := association_ranking(world, confederation, domestic)
		if not ranked.is_empty():
			candidates.append(ranked[0])
	if candidates.is_empty():
		return ""
	candidates.sort()
	return str(candidates[rng.randi_range(0, candidates.size() - 1)])

## The format of a continental competition or the Club World Championship for `teams` clubs.
static func _format_for(competition: Dictionary, teams: int, gender: RulesProfile.Gender) -> CompetitionFormat:
	if str(competition["kind"]) == "club_world":
		return CompetitionFormat.club_competition("club_world_championship", "Club World Championship", teams, 2, 2, 0, 1, gender)
	var shape: Dictionary = CONTINENTAL[str(competition["confederation"])]
	return CompetitionFormat.club_competition(str(competition["id"]), str(shape["name"]), teams, int(shape["pools"]),
		int(shape["advance"]), int(shape.get("best_third", 0)), shape["best_of"], gender)

## The CEV Champions League's qualifying round: the clubs past the CEV_DIRECT best seeds
## play two knockouts (best of three, for two legs), whose winners join the pool phase.
## Their results go into `results`. Returns the pool phase's clubs.
func _qualify(teams: Array[String], keyed: Callable, gender: RulesProfile.Gender, results: Array) -> Array[String]:
	var direct: Array[String] = teams.slice(0, CEV_DIRECT)
	var rest: Array = teams.slice(CEV_DIRECT)
	var halves: Array = [[], []]
	for i in range(rest.size()):
		halves[0 if posmod(i, 4) in [0, 3] else 1].append(rest[i])
	var format := CompetitionFormat.club_competition("cev_qualifying", "CEV Champions League qualifying", 2, 1, 1, 0, 3, gender)
	format.stages = [{"type": "knockout", "best_of": 3, "third_place": false}]
	for half_index in range(2):
		var half: Array = halves[half_index]
		if half.is_empty():
			continue
		var half_keyed := func(home: String, away: String, game_key: String) -> Array:
			return keyed.call(home, away, "qualifying %d %s" % [half_index + 1, game_key])
		var outcome := CompetitionRunner.run(format, half, half_keyed)
		results.append_array(outcome["results"])
		direct.append(str(outcome["champion"]))
	return direct

static func _league_ranking(domestic: Dictionary, nation_id: String) -> Array:
	var leagues: Array = domestic.get(nation_id, {}).get("leagues", [])
	if leagues.is_empty():
		return []
	return leagues[0].get("ranking", [])

static func _league_champion(domestic: Dictionary, nation_id: String) -> String:
	var leagues: Array = domestic.get(nation_id, {}).get("leagues", [])
	if leagues.is_empty():
		return ""
	return str(leagues[0].get("champion", ""))

static func _rank_or_last(ranking: Array, nation_id: String) -> int:
	var index := ranking.find(nation_id)
	return index if index >= 0 else ranking.size()

static func _club_strengths(world: SimulationWorldState) -> Dictionary:
	var strengths := {}
	for club in world.clubs:
		strengths[club.id] = InternationalCircuit._strength(club.team)
	return strengths

static func _club_nation(world: SimulationWorldState, club_id: String) -> String:
	for club in world.clubs:
		if club.id == club_id:
			return club.nation_id
	return ""

## Seeding: club coefficient first, then squad strength.
func _seed(chosen: Array[String], year: int, strengths: Dictionary) -> void:
	var coefficients := {}
	for club_id in chosen:
		coefficients[club_id] = club_coefficient(club_id, year)
	chosen.sort_custom(func(a: String, b: String) -> bool:
		if float(coefficients[a]) != float(coefficients[b]):
			return float(coefficients[a]) > float(coefficients[b])
		return float(strengths.get(a, 0.0)) > float(strengths.get(b, 0.0)) or \
			(float(strengths.get(a, 0.0)) == float(strengths.get(b, 0.0)) and a < b))

## Coefficient points from one continental competition's results.
func _earn_points(year: int, teams: Array, outcome: Dictionary) -> void:
	var points: Dictionary = coefficient_points.get(str(year), {})
	coefficient_points[str(year)] = points
	for club_id in teams:
		points[club_id] = float(points.get(club_id, 0.0))
	for result in outcome["results"]:
		var home_sets := 0
		var away_sets := 0
		for set_score in result["sets"]:
			if set_score.x > set_score.y:
				home_sets += 1
			else:
				away_sets += 1
		var winner: String = result["home"] if home_sets > away_sets else result["away"]
		points[winner] = float(points.get(winner, 0.0)) + WIN_POINTS
		if int(result.get("stage", 0)) > 0:
			for club_id in [result["home"], result["away"]]:
				points[club_id] = float(points.get(club_id, 0.0)) + KNOCKOUT_POINTS
	var champion := str(outcome["champion"])
	if champion != "":
		points[champion] = float(points.get(champion, 0.0)) + CHAMPION_POINTS

static func _club_nations(world: SimulationWorldState) -> Dictionary:
	var nations := {}
	for club in world.clubs:
		nations[club.id] = club.nation_id
	return nations

static func _confederation_of(world: SimulationWorldState, nation_id: String) -> String:
	return InternationalCircuit._confederation_of(world, nation_id)

static func _gender(world: SimulationWorldState) -> RulesProfile.Gender:
	return InternationalCircuit._gender(world)
