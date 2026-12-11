extends "res://_newhierarchy/tests/framework/TestCase.gd"

## W1.3 (decision 68): Great Britain plays the Olympics only. A home nation that qualifies
## qualifies Great Britain, which takes one place however many of them do, with a squad from
## all four nations' players; it has no clubs, league, players or ranking of its own, and the
## home nations play everything else.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_only_the_olympics_has_great_britain"]

const NATIONS: Array[String] = [
	"GBR", "ENG", "SCO", "WAL", "NIR",
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL",
	"JPN", "IRI", "CHN", "KOR", "AUS",
	"EGY", "TUN", "CMR",
	"USA", "CAN", "CUB", "MEX",
	"BRA", "ARG", "CHI",
]

var _world: SimulationWorldState

func before_each() -> void:
	if _world == null:
		_world = SimulationWorldState.new()
		_world.generation_settings = WorldGenerationSettings.new()
		_world.generation_settings.nation_ids.assign(NATIONS)
		var rng := RandomNumberGenerator.new()
		rng.seed = 68
		SimulationDirector.new().generate_game_world(_world, rng)
	_world.international_circuit = null

func test_great_britain_has_no_clubs_or_players() -> void:
	check_false(_world.national_team_by_nation.has("GBR"), "no national team of its own")
	check_false(_world.leagues_by_nation.has("GBR"), "no league")
	check(_world.clubs.all(func(c: ClubData) -> bool: return c.nation_id != "GBR"), "no clubs")
	check(_world.players.all(func(a: AthleteData) -> bool: return a.nationality_id != "GBR"), "no players")
	for nation_id in NationCatalogue.HOME_NATIONS:
		check(_world.national_team_by_nation.has(nation_id), "%s has its own team" % nation_id)
	check(_world.nations.get_nation("GBR") != null, "but it stays in the nation data")
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	check_false(circuit.ranking.points.has("GBR"), "and has no ranking")

func test_two_qualifiers_take_one_place() -> void:
	var circuit := _circuit_with_home_nations_last()
	circuit.history["2026|continental_CEV"] = {"champion": "ENG", "ranking": ["ENG"]}
	circuit.history["2027|world_championship"] = {"champion": "SCO", "ranking": ["SCO", "BRA", "POL"]}
	var teams := circuit.entrants(_world, _olympics(), 2028, "")
	check_eq(teams.size(), InternationalCircuit.OLYMPICS_SIZE, "twelve, the spare place filled")
	check_eq(teams.count("GBR"), 1, "Great Britain once, for England and Scotland")
	for nation_id in NationCatalogue.HOME_NATIONS:
		check_false(teams.has(nation_id), "%s doesn't play the Olympics" % nation_id)
	check_eq(teams[0], "BRA", "seeded by the ranking")

func test_none_qualified_means_no_great_britain() -> void:
	var circuit := _circuit_with_home_nations_last()
	var teams := circuit.entrants(_world, _olympics(), 2028, "")
	check_eq(teams.size(), InternationalCircuit.OLYMPICS_SIZE, "twelve")
	check_false(teams.has("GBR"), "no home nation qualified: no Great Britain")
	# A home nation drawn as host qualifies Great Britain, which hosts.
	var hosted := circuit.entrants(_world, _olympics(), 2028, "WAL")
	check(hosted.has("GBR") and not hosted.has("WAL"), "Wales hosting puts Great Britain in")

func test_the_squad_comes_from_all_four() -> void:
	var team := InternationalCircuit.great_britain_team(_world)
	check(team != null, "a Great Britain squad")
	if team == null:
		return
	check_eq(team.team_name, "Great Britain", "named for Great Britain")
	check_eq(team.match_players.size(), _world.generation_settings.national_squad_size, "a full squad")
	check(team.match_players.all(func(a: AthleteData) -> bool: return NationCatalogue.HOME_NATIONS.has(a.nationality_id)),
		"only home nations' players")
	# Picked from all four pools together: in this world more than one nation makes it.
	var from := {}
	for athlete in team.match_players:
		from[athlete.nationality_id] = true
	check(from.size() >= 2, "players from more than one home nation (%s)" % str(from.keys()))

func test_great_britain_plays_the_olympics_unranked() -> void:
	var circuit := _circuit_with_home_nations_last()
	_world.international_circuit = circuit
	circuit.history["2026|continental_CEV"] = {"champion": "NIR", "ranking": ["NIR"]}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var entry := circuit.play_competition(_world, 2028, _olympics(), InternationalCircuit.quick_play(_world, 5), rng)
	check((entry["entrants"] as Array).has("GBR"), "Great Britain plays")
	check((entry["ranking"] as Array).has("GBR"), "and is placed")
	check_false(circuit.ranking.points.has("GBR"), "but not ranked")
	check_false((entry["entrants"] as Array).has("NIR"), "Northern Ireland doesn't play")
	_world.international_circuit = null

func test_only_the_olympics_has_great_britain() -> void:
	var circuit := InternationalCircuit.new()
	_world.international_circuit = circuit
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var olympics_with: Array = []
	for year in range(2025, 2029):
		for entry in circuit.run_year(_world, year, InternationalCircuit.quick_play(_world, year), rng):
			var entrants: Array = entry["entrants"]
			if str(entry["id"]) == "olympics":
				olympics_with.append(entrants.has("GBR"))
				var home := entrants.filter(func(t: String) -> bool: return NationCatalogue.HOME_NATIONS.has(t))
				check(home.is_empty(), "no home nation at the Olympics")
				var qualified := false
				for confederation in NationCatalogue.CONFEDERATIONS:
					# C5.2: the qualifier's winner, or the continental champion if none was played.
					var qualifier := "olympic_qualifier_%s" % confederation
					var winner := circuit.champion_of(year, qualifier) if circuit.history.has("%d|%s" % [year, qualifier]) \
						else circuit.champion_of(year - 2, "continental_%s" % confederation)
					qualified = qualified or NationCatalogue.HOME_NATIONS.has(winner)
				for team in circuit.top_of(year - 1, "world_championship", 3):
					qualified = qualified or NationCatalogue.HOME_NATIONS.has(team)
				if qualified:
					check(entrants.has("GBR"), "a home nation qualified, so Great Britain plays")
			else:
				check_false(entrants.has("GBR") or entrants.has("GBR/B"), "%d %s: no Great Britain" % [year, entry["id"]])
	check_eq(olympics_with.size(), 1, "one Olympics in the cycle")
	check_false(circuit.ranking.points.has("GBR"), "never ranked")
	_world.international_circuit = null

## A world made before W1.3 has Great Britain as an ordinary nation: its clubs and players
## stay (docs/done-when.md Q3) but it loses its ranking and VNL place, and enters only the
## Olympics, for its home nations.
func test_an_older_save_follows_the_rule() -> void:
	var old_world := _world
	var british := old_world.players.filter(func(a: AthleteData) -> bool: return a.nationality_id == "ENG").slice(0, 14)
	var old_team := WorldGenerator.select_national_team(old_world.nations.get_nation("GBR"), british, 14)
	old_world.national_team_by_nation["GBR"] = old_team
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(old_world)
	circuit.ranking.points["GBR"] = 10000.0
	circuit.vnl_members.assign(["GBR", "ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL", "JPN",
		"IRI", "CHN", "KOR", "USA", "BRA", "ARG"])
	var loaded := InternationalCircuit.from_dict(circuit.to_dict())
	check_false(loaded.ranking.points.has("GBR"), "the loaded ranking has no Great Britain")
	old_world.international_circuit = loaded
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var vnl := loaded.play_competition(old_world, 2027, InternationalCircuit.competitions_in(2027)[0],
		InternationalCircuit.quick_play(old_world, 4), rng)
	check_false((vnl["entrants"] as Array).has("GBR"), "out of the VNL")
	check_eq((vnl["entrants"] as Array).size(), InternationalCircuit.VNL_SIZE, "its place taken")
	check_false(loaded.vnl_members.has("GBR"), "and out of its members")
	var euro: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "european_games")[0]
	check_false(loaded.entrants(old_world, euro, 2027, "").has("GBR"), "not at the European Games")
	loaded.history["2026|continental_CEV"] = {"champion": "ENG", "ranking": ["ENG"]}
	var olympics := loaded.entrants(old_world, _olympics(), 2028, "")
	check(olympics.has("GBR") and not olympics.has("ENG"), "at the Olympics for England")
	old_world.national_team_by_nation.erase("GBR")
	old_world.international_circuit = null

# --- helpers ---

func _olympics() -> Dictionary:
	return InternationalCircuit.competitions_in(2028).filter(func(c: Dictionary) -> bool: return c["id"] == "olympics")[0]

## A circuit whose ranking puts the home nations last, so none qualifies by ranking.
func _circuit_with_home_nations_last() -> InternationalCircuit:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	for nation_id in NationCatalogue.HOME_NATIONS:
		circuit.ranking.points[nation_id] = 0.0
	circuit.ranking.points["BRA"] = 100000.0
	return circuit
