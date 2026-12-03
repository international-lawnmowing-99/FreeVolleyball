class_name ClubCircuit
extends RefCounted

## Club competitions beyond a nation's own (C4): a continental club competition in every
## confederation, and the Club World Championship, qualified from the domestic seasons
## (C3's `SeasonRunner.outcomes`) of the season before. Plain data in, plain data out, so
## a save can keep it (P1), like InternationalCircuit.
##
## - **Continental club competitions** (the CEV Champions League and its counterparts),
##   from early November: the holder, then each nation's top-league clubs in finishing
##   order, more places for stronger leagues (ENTRY_PLACES by association rank), up to
##   CONTINENTAL_MAX in pools of four. The **Asian Club Championship** mirrors the Asian
##   national event instead, as the GDD says: one club per nation, its league champion,
##   taken in the order of the national teams' world ranking.
## - **Club World Championship**, in mid-December: the host nation's champion, the five
##   continental champions, then the best runners-up by squad strength, CLUB_WORLD_SIZE in all.
##
## Association strength (for places and seeding) is a placeholder until C6 builds club
## coefficients: the mean strength of the nation's top-tier clubs. The sizes, places and
## dates are first guesses for the user to confirm. Every random roll (the Club World
## Championship's host) uses the RNG passed in.

const CONTINENTAL_MAX := 20
const CLUB_WORLD_SIZE := 8
## Places in a confederation's competition by association rank: the best three leagues
## send three clubs, the next five two, the rest one.
const ENTRY_PLACES: Array[int] = [3, 3, 3, 2, 2, 2, 2, 2]
const CONTINENTAL_START := Vector2i(11, 4)
const CLUB_WORLD_START := Vector2i(12, 12)
const NAMES := {
	"CEV": "CEV Champions League", "AVC": "AVC Asian Club Championship", "CAVB": "CAVB African Club Championship",
	"NORCECA": "NORCECA Club Championship", "CSV": "CSV South American Club Championship",
}

## "year|id" -> {"year", "id", "name", "entrants", "host", "ranking", "champion", "start_day"}.
var history: Dictionary = {}

## The competitions of `year`, in date order.
static func competitions_in(year: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for confederation in NationCatalogue.CONFEDERATIONS:
		list.append({"id": "club_%s" % confederation, "kind": "continental_club", "confederation": confederation,
			"name": NAMES[confederation], "start_day": GameDate.from_ymd(year, CONTINENTAL_START.x, CONTINENTAL_START.y)})
	list.append({"id": "club_world_championship", "kind": "club_world", "confederation": "",
		"name": "Club World Championship", "start_day": GameDate.from_ymd(year, CLUB_WORLD_START.x, CLUB_WORLD_START.y)})
	return list

static func schedule(calendar: Calendar, year: int) -> void:
	for competition in competitions_in(year):
		calendar.schedule(int(competition["start_day"]), "club_competition", competition.duplicate(), [Calendar.FLAG_MATCHES])

## Plays `year`'s club competitions with `play` (a CompetitionRunner play Callable over club
## ids, such as SeasonRunner.quick_play), qualified from `domestic`, the SeasonRunner
## outcomes of the season just finished. Returns the year's history entries in order.
func run_year(world: SimulationWorldState, year: int, domestic: Dictionary, play: Callable,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var played: Array[Dictionary] = []
	var gender := _gender(world)
	for competition in competitions_in(year):
		var id := str(competition["id"])
		var host := ""
		if id == "club_world_championship":
			host = _pick_host(world, domestic, year, rng)
		var teams := entrants(world, competition, year, domestic, host)
		if teams.size() < 2:
			continue
		var format := CompetitionFormat.club_championship(teams.size(), gender)
		var prefix := "%d|%s|" % [year, id]
		var keyed := func(home: String, away: String, game_key: String) -> Array:
			return play.call(home, away, prefix + game_key)
		var outcome := CompetitionRunner.run(format, teams, keyed)
		var entry := {"year": year, "id": id, "name": competition["name"], "entrants": teams, "host": host,
			"ranking": outcome["ranking"], "champion": outcome["champion"], "start_day": competition["start_day"]}
		history["%d|%s" % [year, id]] = entry
		played.append(entry)
	return played

## Who plays `competition` in `year`, in seeding order.
func entrants(world: SimulationWorldState, competition: Dictionary, year: int, domestic: Dictionary,
		host: String = "") -> Array[String]:
	var chosen: Array[String] = []
	if str(competition["kind"]) == "club_world":
		var host_champion := _league_champion(domestic, host)
		if host_champion != "":
			chosen.append(host_champion)
		for confederation in NationCatalogue.CONFEDERATIONS:
			var champion := champion_of(year, "club_%s" % confederation)
			if champion != "" and not chosen.has(champion):
				chosen.append(champion)
		var runners_up: Array[String] = []
		for confederation in NationCatalogue.CONFEDERATIONS:
			var final: Array = history.get("%d|club_%s" % [year, confederation], {}).get("ranking", [])
			for club_id in final.slice(0, 4):
				if not chosen.has(club_id):
					runners_up.append(club_id)
		var strengths := _club_strengths(world)
		runners_up.sort_custom(func(a: String, b: String) -> bool: return float(strengths.get(a, 0.0)) > float(strengths.get(b, 0.0)))
		for club_id in runners_up:
			if chosen.size() >= CLUB_WORLD_SIZE:
				break
			chosen.append(club_id)
		_seed_by_strength(chosen, strengths)
		return chosen
	var confederation := str(competition["confederation"])
	var associations := association_ranking(world, confederation, domestic)
	if confederation == "AVC":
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
		for rank in range(associations.size()):
			var places: int = ENTRY_PLACES[rank] if rank < ENTRY_PLACES.size() else 1
			var finish: Array = _league_ranking(domestic, associations[rank])
			var taken := 0
			for club_id in finish:
				if taken >= places:
					break
				if not chosen.has(club_id):
					chosen.append(club_id)
				taken += 1
	chosen = chosen.slice(0, _competition_size(chosen.size()))
	_seed_by_strength(chosen, _club_strengths(world))
	return chosen

func champion_of(year: int, id: String) -> String:
	return str(history.get("%d|%s" % [year, id], {}).get("champion", ""))

## A confederation's nations that played a domestic season, strongest league first.
func association_ranking(world: SimulationWorldState, confederation: String, domestic: Dictionary) -> Array:
	var strengths := _club_strengths(world)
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
		scored.append([nation_id, total / top.size()])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] > b[1] or (a[1] == b[1] and str(a[0]) < str(b[0])))
	return scored.map(func(pair: Array) -> String: return str(pair[0]))

func to_dict() -> Dictionary:
	return {"history": history.duplicate(true)}

static func from_dict(data: Dictionary) -> ClubCircuit:
	var circuit := ClubCircuit.new()
	circuit.history = (data.get("history", {}) as Dictionary).duplicate(true)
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

static func _competition_size(available: int) -> int:
	if available < 4:
		return available
	return mini(available, CONTINENTAL_MAX) / 4 * 4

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

static func _seed_by_strength(chosen: Array[String], strengths: Dictionary) -> void:
	chosen.sort_custom(func(a: String, b: String) -> bool:
		return float(strengths.get(a, 0.0)) > float(strengths.get(b, 0.0)) or \
			(float(strengths.get(a, 0.0)) == float(strengths.get(b, 0.0)) and a < b))

static func _confederation_of(world: SimulationWorldState, nation_id: String) -> String:
	return InternationalCircuit._confederation_of(world, nation_id)

static func _gender(world: SimulationWorldState) -> RulesProfile.Gender:
	return InternationalCircuit._gender(world)
