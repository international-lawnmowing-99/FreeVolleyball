extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Europe's continental championship qualifier (user 2026-12-14, replacing C5.2's Olympic
## qualifiers): in August of the year before the championship, pools of three home and away,
## the pool winners and best runners-up joining the nations that go straight in. And C5.1.1
## (decision 82): volleyball at the Commonwealth Games only from 2034, announced that day.

var _world: SimulationWorldState

func before_each() -> void:
	if _world != null:
		return
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.scale = 0.02
	var europe: Array[String] = []
	for nation in NationCatalogue.load_default().in_confederation("CEV"):
		if not NationCatalogue.is_olympics_only(nation.id):
			europe.append(nation.id)
	_world.generation_settings.nation_ids.assign(europe)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	SimulationDirector.new().generate_game_world(_world, rng)

func _members(circuit: InternationalCircuit) -> Array:
	return circuit._ranked_nations(_world).filter(func(id: String) -> bool:
		return _world.nations.get_nation(id).confederation == "CEV")

func test_the_calendar_has_it_in_august_before_a_championship() -> void:
	for year in [2026, 2028]:
		check(InternationalCircuit.competition_in(year, "continental_qualifier_CEV").is_empty(), "%d: a championship year, none" % year)
	var qualifier := InternationalCircuit.competition_in(2027, "continental_qualifier_CEV")
	if not check(not qualifier.is_empty(), "2027 has one"):
		return
	check_eq(GameDate.to_ymd(int(qualifier["start_day"])), {"year": 2027, "month": 8, "day": 13}, "from 13 August")
	check_eq(qualifier["kind"], "continental_qualification", "ranked as a championship qualifier")
	check_eq(InternationalCircuit.title_of("continental_qualifier_CEV"), "CEV Championship Qualifier", "named for the pages")
	check(InternationalCircuit.competition_in(2027, "continental_qualifier_AVC").is_empty(), "Europe's only")
	check(InternationalCircuit.competitions_in(2028).all(func(c: Dictionary) -> bool:
		return str(c["kind"]) != "olympic_qualification"), "no Olympic qualifiers: LA28's route")

func test_the_format_is_pools_of_three_home_and_away() -> void:
	var format := InternationalCircuit._format_for(InternationalCircuit.competition_in(2027, "continental_qualifier_CEV"), 21,
		RulesProfile.Gender.MEN)
	check_eq(format.stages.size(), 1, "pools only")
	var stage: Dictionary = format.stages[0]
	check_eq([stage["pools"], stage["double"], stage["advance_per_pool"], stage["best_count"]], [7, true, 1, 5],
		"seven pools, home and away, winners and five best runners-up")
	var small := InternationalCircuit._format_for(InternationalCircuit.competition_in(2027, "continental_qualifier_CEV"), 7,
		RulesProfile.Gender.MEN)
	check_eq([small.stages[0]["pools"], small.stages[0]["best_count"]], [2, 1], "fewer teams, fewer pools")

func test_the_best_go_straight_in_and_the_rest_play_for_places() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var ranked := _members(circuit)
	if not check(ranked.size() >= 33, "enough European nations (%d)" % ranked.size()):
		return
	var qualifier := InternationalCircuit.competition_in(2027, "continental_qualifier_CEV")
	var entrants := circuit.entrants(_world, qualifier, 2027)
	check_eq(entrants, ranked.slice(12, 33), "with no previous edition: the best twelve go straight in, the next 21 play")
	# With a 2026 edition, its top twelve go straight in instead.
	var previous: Array = ranked.slice(20, 32)
	circuit.history["2026|continental_CEV"] = {"champion": previous[0], "ranking": previous}
	entrants = circuit.entrants(_world, qualifier, 2027)
	for team in previous:
		check_false(entrants.has(team), "%s went straight in" % team)
	check(entrants.has(ranked[0]), "the best ranked plays when it wasn't in the last edition's top twelve")

func test_the_qualified_reach_the_championship() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	_world.international_circuit = circuit
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var entry := circuit.play_competition(_world, 2027, InternationalCircuit.competition_in(2027, "continental_qualifier_CEV"),
		InternationalCircuit.quick_play(_world, 2027), rng)
	if not check(not entry.is_empty(), "the qualifier is played"):
		_world.international_circuit = null
		return
	check((entry["entrants"] as Array).has(entry["host"]), "hosted by an entrant")
	check_eq((entry["qualified"] as Array).size(), 12, "seven winners and five runners-up")
	check_eq((entry["direct"] as Array).size(), 12, "twelve went straight in")
	var championship := circuit.entrants(_world, InternationalCircuit.competition_in(2028, "continental_CEV"), 2028)
	_world.international_circuit = null
	check_eq(championship.size(), 24, "twenty-four at the championship")
	for team in entry["direct"] + entry["qualified"]:
		check(championship.has(team), "%s is there" % team)
	var loaded := InternationalCircuit.from_dict(circuit.to_dict())
	check_eq(loaded.history["2027|continental_qualifier_CEV"]["qualified"], entry["qualified"], "a save keeps who qualified")

func test_commonwealth_volleyball_from_2034() -> void:
	for year in [2026, 2030]:
		check(InternationalCircuit.competition_in(year, "commonwealth_games").is_empty(), "%d: no volleyball" % year)
	check(not InternationalCircuit.competition_in(2034, "commonwealth_games").is_empty(), "2034: volleyball")
	check(not InternationalCircuit.competition_in(2038, "commonwealth_games").is_empty(), "and every four years after")

func test_the_manager_hears_on_new_year_2034() -> void:
	var loop := CareerLoop.new()
	loop.world = _world
	loop.calendar = Calendar.new(GameDate.from_ymd(2033, 12, 31))
	loop._on_day_start(GameDate.from_ymd(2033, 12, 31), loop.calendar)
	check(loop.inbox.is_empty(), "nothing on New Year's Eve")
	loop._on_day_start(GameDate.from_ymd(2034, 1, 1), loop.calendar)
	var told := loop.inbox.filter(func(n: Dictionary) -> bool: return str(n["text"]).contains("Commonwealth Games"))
	check_eq(told.size(), 1, "told once, on 1 January 2034")
