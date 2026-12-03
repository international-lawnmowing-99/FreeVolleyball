extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C4: continental club competitions and the Club World Championship, qualified from a
## domestic season played with the quick model; C6: the club and association coefficients
## they earn.

const NATIONS: Array[String] = [
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "TUR",
	"JPN", "IRI", "CHN", "KOR", "QAT",
	"EGY", "TUN", "ALG", "CMR", "NGA",
	"USA", "CAN", "CUB", "MEX", "PUR",
	"BRA", "ARG", "CHI", "COL", "VEN",
]

var _world: SimulationWorldState
var _domestic: Dictionary
var _played: Array[Dictionary]
var _circuit: ClubCircuit

func before_each() -> void:
	if _world != null:
		return
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.nation_ids.assign(NATIONS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	SimulationDirector.new().generate_game_world(_world, rng)
	_domestic = SeasonRunner.new().run(_world, SeasonRunner.quick_play(_world, 41)).duplicate(true)
	_circuit = ClubCircuit.new()
	var circuit_rng := RandomNumberGenerator.new()
	circuit_rng.seed = 3
	_played = _circuit.run_year(_world, 2026, _domestic, SeasonRunner.quick_play(_world, 42), circuit_rng)

func test_the_season_of_club_competitions() -> void:
	var ids: Array = []
	var last := 0
	for competition in ClubCircuit.competitions_in(2026):
		ids.append(competition["id"])
		check(int(competition["start_day"]) >= last, "in date order")
		last = int(competition["start_day"])
	check_eq(ids, ["club_world_championship", "club_CSV", "club_CAVB", "club_AVC", "club_CEV"],
		"the Club World Championship in December, then the continental competitions in the new year")
	var dates: Array = ClubCircuit.competitions_in(2026).map(func(c: Dictionary) -> Dictionary: return GameDate.to_ymd(int(c["start_day"])))
	check_eq(dates[0], {"year": 2026, "month": 12, "day": 16}, "the Club World Championship in mid-December")
	check_eq(dates[4], {"year": 2027, "month": 5, "day": 17}, "the Champions League's Final Four in mid-May")

func test_every_competition_is_played_with_a_champion() -> void:
	check_eq(_played.size(), 5, "all five played")
	for entry in _played:
		check(str(entry["champion"]) != "", "%s has a champion" % entry["id"])
		check((entry["entrants"] as Array).has(entry["champion"]), "%s: the champion entered" % entry["id"])

func test_stronger_leagues_send_more_clubs() -> void:
	var entry: Dictionary = _circuit.history["2027|club_CEV"]
	var associations := _circuit.association_ranking(_world, "CEV", _domestic)
	var by_nation := {}
	for club_id in entry["entrants"]:
		var nation := ClubCircuit._club_nation(_world, club_id)
		check(associations.has(nation), "every entrant is from the confederation")
		by_nation[nation] = int(by_nation.get(nation, 0)) + 1
	var strongest: String = associations[0]
	var weakest: String = associations.back()
	check(int(by_nation.get(strongest, 0)) >= int(by_nation.get(weakest, 0)), "the strongest league sends at least as many")
	check(int(by_nation.get(strongest, 0)) >= 2, "and more than one (%s)" % str(by_nation))
	check((entry["entrants"] as Array).has(ClubCircuit._league_champion(_domestic, strongest)), "its champion among them")

func test_the_asian_club_championship_mirrors_the_national_event() -> void:
	var entry: Dictionary = _circuit.history["2027|club_AVC"]
	var nations := {}
	for club_id in entry["entrants"]:
		var nation := ClubCircuit._club_nation(_world, club_id)
		check(not nations.has(nation), "one club per nation")
		nations[nation] = true
		check_eq(club_id, ClubCircuit._league_champion(_domestic, nation), "its league champion")

func test_the_club_world_championship() -> void:
	# The first season has no continental results yet: each confederation's places go to
	# its strongest league's champion and runner-up.
	var entry: Dictionary = _circuit.history["2026|club_world_championship"]
	var entrants: Array = entry["entrants"]
	check_eq(entrants.size(), ClubCircuit.CLUB_WORLD_SIZE, "eight clubs")
	check(entrants.has(ClubCircuit._league_champion(_domestic, str(entry["host"]))), "the host's champion")
	for confederation in ClubCircuit.CLUB_WORLD_PLACES:
		var strongest: String = _circuit.association_ranking(_world, confederation, _domestic, 2026)[0]
		check(entrants.has(ClubCircuit._league_champion(_domestic, strongest)), "%s's strongest champion" % confederation)
	# A season later, the continental finalists of the spring qualify.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var competition: Dictionary = ClubCircuit.competitions_in(2027)[0]
	var copy := ClubCircuit.from_dict(_circuit.to_dict())
	var next := copy.play_competition(_world, 2027, competition, _domestic, SeasonRunner.quick_play(_world, 43), rng)
	for confederation in ClubCircuit.CLUB_WORLD_PLACES:
		var final: Array = copy.history["2027|club_%s" % confederation]["ranking"]
		for club_id in final.slice(0, ClubCircuit.CLUB_WORLD_PLACES[confederation]):
			check((next["entrants"] as Array).has(club_id), "%s's %s qualifies" % [confederation, club_id])

func test_the_champions_league_has_qualifying_and_pools_of_four() -> void:
	var format := ClubCircuit._format_for({"id": "club_CEV", "kind": "continental_club", "confederation": "CEV"}, 20,
		RulesProfile.Gender.MEN)
	check_eq(format.stages[0]["pools"], 5, "five pools of four")
	check_eq(format.stages[0].get("best_count", 0), 1, "the best third goes through too")
	var teams: Array[String] = []
	for i in range(26):
		teams.append("C%02d" % i)
	var results: Array = []
	var play := func(home: String, away: String, _key: String) -> Array:
		return [Vector2i(25, 20), Vector2i(25, 20), Vector2i(25, 20)] if home < away else [Vector2i(20, 25), Vector2i(20, 25), Vector2i(20, 25)]
	var through := _circuit._qualify(teams, play, RulesProfile.Gender.MEN, results)
	check_eq(through.size(), ClubCircuit.CEV_DIRECT + 2, "the direct entrants and two qualifiers")
	check(not results.is_empty(), "the qualifiers played")

func test_same_seed_same_history_and_round_trip() -> void:
	var again := ClubCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	again.run_year(_world, 2026, _domestic, SeasonRunner.quick_play(_world, 42), rng)
	check_eq(again.to_dict(), _circuit.to_dict(), "the same seed gives the same history")
	check_eq(ClubCircuit.from_dict(_circuit.to_dict()).to_dict(), _circuit.to_dict(), "save round trip")
	var next_year := ClubCircuit.from_dict(_circuit.to_dict())
	var holder := _circuit.champion_of(2027, "club_CEV")
	check(next_year.entrants(_world, _cev(2027), 2028, _domestic).has(holder), "the holder is back the next season")

func test_coefficients_follow_continental_results() -> void:
	var points: Dictionary = _circuit.coefficient_points.get("2027", {})
	var entry: Dictionary = _circuit.history["2027|club_CEV"]
	for club_id in entry["entrants"]:
		check(points.has(club_id), "every entrant has a coefficient line")
	var champion := str(entry["champion"])
	for club_id in entry["entrants"]:
		check(float(points[champion]) >= float(points[club_id]), "the champion earned the most")
	check_eq(_circuit.club_coefficient(champion, 2028), float(points[champion]), "it counts the next year")
	check_eq(_circuit.club_coefficient(champion, 2027 + ClubCircuit.COEFFICIENT_YEARS + 1), 0.0, "and drops out after five")
	var world_cup: Dictionary = _circuit.history["2026|club_world_championship"]
	var only_world := (world_cup["entrants"] as Array).filter(func(c: String) -> bool: return not points.has(c))
	for club_id in only_world:
		check_eq(_circuit.club_coefficient(club_id, 2028), 0.0, "the Club World Championship earns none")

func test_the_next_year_ranks_associations_by_coefficient() -> void:
	var ranking := _circuit.association_ranking(_world, "CEV", _domestic, 2028)
	var nation_of := ClubCircuit._club_nations(_world)
	var last := INF
	for nation_id in ranking:
		var coefficient := _circuit.association_coefficient(nation_id, 2028, nation_of)
		check(coefficient <= last, "in coefficient order (%s %.1f)" % [nation_id, coefficient])
		last = coefficient
	var entrants := _circuit.entrants(_world, _cev(2027), 2028, _domestic)
	for i in range(1, entrants.size()):
		check(_circuit.club_coefficient(entrants[i - 1], 2028) >= _circuit.club_coefficient(entrants[i], 2028),
			"seeded by club coefficient")

## The CEV Champions League of the club season starting in `year`.
func _cev(year: int) -> Dictionary:
	return ClubCircuit.competitions_in(year).filter(func(c: Dictionary) -> bool: return c["id"] == "club_CEV")[0]
