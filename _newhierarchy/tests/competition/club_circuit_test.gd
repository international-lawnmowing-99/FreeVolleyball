extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C4: continental club competitions and the Club World Championship, qualified from a
## domestic season played with the quick model.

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

func test_the_year_of_club_competitions() -> void:
	var ids: Array = []
	var last := 0
	for competition in ClubCircuit.competitions_in(2026):
		ids.append(competition["id"])
		check(int(competition["start_day"]) >= last, "in date order")
		last = int(competition["start_day"])
	check_eq(ids, ["club_CAVB", "club_AVC", "club_CEV", "club_NORCECA", "club_CSV", "club_world_championship"],
		"five continental club competitions, then the Club World Championship")

func test_every_competition_is_played_with_a_champion() -> void:
	check_eq(_played.size(), 6, "all six played")
	for entry in _played:
		check(str(entry["champion"]) != "", "%s has a champion" % entry["id"])
		check((entry["entrants"] as Array).has(entry["champion"]), "%s: the champion entered" % entry["id"])

func test_stronger_leagues_send_more_clubs() -> void:
	var entry: Dictionary = _circuit.history["2026|club_CEV"]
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
	var entry: Dictionary = _circuit.history["2026|club_AVC"]
	var nations := {}
	for club_id in entry["entrants"]:
		var nation := ClubCircuit._club_nation(_world, club_id)
		check(not nations.has(nation), "one club per nation")
		nations[nation] = true
		check_eq(club_id, ClubCircuit._league_champion(_domestic, nation), "its league champion")

func test_the_club_world_championship() -> void:
	var entry: Dictionary = _circuit.history["2026|club_world_championship"]
	var entrants: Array = entry["entrants"]
	check_eq(entrants.size(), ClubCircuit.CLUB_WORLD_SIZE, "eight clubs")
	for confederation in NationCatalogue.CONFEDERATIONS:
		check(entrants.has(_circuit.champion_of(2026, "club_%s" % confederation)), "the %s champion" % confederation)
	check(entrants.has(ClubCircuit._league_champion(_domestic, str(entry["host"]))), "the host's champion")

func test_same_seed_same_history_and_round_trip() -> void:
	var again := ClubCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	again.run_year(_world, 2026, _domestic, SeasonRunner.quick_play(_world, 42), rng)
	check_eq(again.to_dict(), _circuit.to_dict(), "the same seed gives the same history")
	check_eq(ClubCircuit.from_dict(_circuit.to_dict()).to_dict(), _circuit.to_dict(), "save round trip")
	var next_year := ClubCircuit.from_dict(_circuit.to_dict())
	var holder := _circuit.champion_of(2026, "club_CEV")
	var competition: Dictionary = ClubCircuit.competitions_in(2027)[2]
	check(next_year.entrants(_world, competition, 2027, _domestic).has(holder), "the holder is back the next year")
