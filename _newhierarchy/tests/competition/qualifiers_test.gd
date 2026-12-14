extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5.2: the continental Olympic qualifiers. Each confederation's in January of an Olympic
## year, in the club season; the nations already at the Olympics (host, the World
## Championship's top three) stay home; the winner takes the confederation's Olympic place,
## not the ranking or the continental champion.

const NATIONS: Array[String] = [
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL", "CZE", "UKR",
	"JPN", "IRI", "CHN", "KOR", "AUS", "QAT", "IND", "PAK", "KAZ", "THA",
	"EGY", "TUN", "ALG", "CMR", "NGA", "KEN", "MAR", "RWA",
	"USA", "CAN", "CUB", "MEX", "PUR", "DOM", "GUA", "PAN",
	"BRA", "ARG", "CHI", "COL", "VEN", "PER",
]

var _world: SimulationWorldState

func before_each() -> void:
	InternationalCircuit.olympic_qualifiers = true
	if _world == null:
		_world = SimulationWorldState.new()
		_world.generation_settings = WorldGenerationSettings.new()
		_world.generation_settings.nation_ids.assign(NATIONS)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		SimulationDirector.new().generate_game_world(_world, rng)

func test_the_calendar_has_them() -> void:
	for year in [2026, 2027]:
		check(InternationalCircuit.competitions_in(year).all(func(c: Dictionary) -> bool:
			return str(c["kind"]) != "olympic_qualification"), "%d: no Olympics, no qualifiers" % year)
	var olympics_day := int(InternationalCircuit.competition_in(2028, "olympics")["start_day"])
	var calendar := Calendar.new(GameDate.from_ymd(2027, 7, 1))
	InternationalCircuit.schedule(calendar, 2028)
	for confederation in NationCatalogue.CONFEDERATIONS:
		var qualifier := InternationalCircuit.competition_in(2028, "olympic_qualifier_%s" % confederation)
		if not check(not qualifier.is_empty(), "%s has a qualifier in 2028" % confederation):
			continue
		var shape: Dictionary = InternationalCircuit.OLYMPIC_QUALIFIERS[confederation]
		check_eq(qualifier["kind"], "olympic_qualification", "ranked as an Olympic qualification")
		check_eq(qualifier["confederation"], confederation, "for its own confederation")
		var span := CalendarClashes.span_of(qualifier)
		check_eq(GameDate.to_ymd(span.x)["month"], 1, "%s's starts in January" % confederation)
		check_eq(span.y - span.x + 1, int(shape["days"]), "and lasts its days")
		check(span.y < olympics_day, "before the Olympics")
		check(int(shape["size"]) >= 4, "at least four teams")
		check_eq(calendar.events_on(span.x).filter(func(e: Dictionary) -> bool:
			return str(e["data"].get("id", "")) == qualifier["id"]).size(), 1, "%s is on the calendar" % qualifier["id"])
	check_eq(InternationalCircuit.title_of("olympic_qualifier_CEV"), "CEV Olympic Qualifier", "named for the page and the news")
	var europe := InternationalCircuit._format_for(InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV"), 8,
		RulesProfile.Gender.MEN)
	check_eq(europe.stages[0]["pools"], 2, "Europe: two pools of four")
	check_eq(europe.stages[1]["type"], "knockout", "then semi-finals and a final")
	var africa := InternationalCircuit._format_for(InternationalCircuit.competition_in(2028, "olympic_qualifier_CAVB"), 5,
		RulesProfile.Gender.MEN)
	check_eq(africa.stages.size(), 1, "Africa: one round robin")

func test_the_qualified_stay_home() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	circuit.olympic_hosts["2028"] = "ITA"
	circuit.history["2027|world_championship"] = {"champion": "POL", "ranking": ["POL", "FRA", "BRA", "SVN"]}
	var europe := circuit.entrants(_world, InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV"), 2028)
	check_eq(europe.size(), 8, "eight in Europe")
	for team in ["ITA", "POL", "FRA"]:
		check_false(europe.has(team), "%s is already at the Olympics" % team)
	var ranked_europe := circuit._ranked_nations(_world).filter(func(id: String) -> bool:
		return _world.nations.get_nation(id).confederation == "CEV" and not ["ITA", "POL", "FRA"].has(id))
	check_eq(europe, ranked_europe.slice(0, 8), "the best-ranked eight of the rest")
	check(europe.all(func(id: String) -> bool: return _world.nations.get_nation(id).confederation == "CEV"), "all European")
	var south := circuit.entrants(_world, InternationalCircuit.competition_in(2028, "olympic_qualifier_CSV"), 2028)
	check_false(south.has("BRA"), "Brazil is already in")
	check_eq(south.size(), 4, "four in South America")
	var ranked := circuit._ranked_nations(_world)
	check_eq(europe, ranked.filter(func(id: String) -> bool: return europe.has(id)), "seeded by ranking")

func test_winners_go_through() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_world.international_circuit = circuit
	var play := InternationalCircuit.quick_play(_world, 11)
	var winners := {}
	for confederation in NationCatalogue.CONFEDERATIONS:
		# The continental champions of two years before, who no longer qualify by that alone.
		circuit.history["2026|continental_%s" % confederation] = {"champion": "RWA", "ranking": ["RWA"]}
		var entry := circuit.play_competition(_world, 2028, InternationalCircuit.competition_in(2028,
			"olympic_qualifier_%s" % confederation), play, rng)
		if not check(not entry.is_empty(), "%s's qualifier is played" % confederation):
			continue
		check((entry["entrants"] as Array).has(entry["host"]), "hosted by an entrant")
		winners[confederation] = str(entry["champion"])
	var host := str(circuit.olympic_hosts.get("2028", ""))
	check(host != "", "the Olympic host is drawn before the qualifiers")
	for confederation in winners:
		check(winners[confederation] != host, "the host doesn't play a qualifier")
	# Rwanda, bottom of the ranking, was a continental champion and lost its qualifier.
	var ranking_before := circuit._ranked_nations(_world)
	var olympics := circuit.play_competition(_world, 2028, InternationalCircuit.competition_in(2028, "olympics"), play, rng)
	_world.international_circuit = null
	var olympians: Array = olympics["entrants"]
	check_eq(olympics["host"], host, "the Olympics keep that host")
	for confederation in winners:
		check(olympians.has(winners[confederation]), "%s wins the %s qualifier and plays" % [winners[confederation], confederation])
	if not winners.values().has("RWA") and ranking_before.find("RWA") >= InternationalCircuit.OLYMPICS_SIZE:
		check_false(olympians.has("RWA"), "a continental champion who didn't win a qualifier stays home")
	var loaded := InternationalCircuit.from_dict(circuit.to_dict())
	check_eq(loaded.olympic_hosts, circuit.olympic_hosts, "the host survives a save")
	check(InternationalCircuit.from_dict({}).olympic_hosts.is_empty(), "a save from before has none")

## The continental Olympic qualifiers are off by default (LA28 has none); these tests keep
## C5.2 and C5.4.1 working for a cycle that brings them back.
func after_each() -> void:
	InternationalCircuit.olympic_qualifiers = false
