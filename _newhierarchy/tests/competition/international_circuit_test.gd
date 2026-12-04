extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5: the international calendar. The cycle of competitions by year, the GDD's
## qualification rules for the Olympics and the World Championship, the VNL's relegation
## and promotion, and a few seasons played with the quick model: every competition has a
## champion, the ranking stays zero-sum, and the same seed gives the same history.

const NATIONS: Array[String] = [
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL", "CZE", "UKR",
	"JPN", "IRI", "CHN", "KOR", "AUS", "QAT", "IND", "PAK", "KAZ", "THA",
	"EGY", "TUN", "ALG", "CMR", "NGA", "KEN", "MAR", "RWA",
	"USA", "CAN", "CUB", "MEX", "PUR", "DOM", "GUA", "PAN",
	"BRA", "ARG", "CHI", "COL", "VEN", "PER",
]

var _world: SimulationWorldState

func before_each() -> void:
	if _world == null:
		_world = SimulationWorldState.new()
		_world.generation_settings = WorldGenerationSettings.new()
		_world.generation_settings.nation_ids.assign(NATIONS)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		SimulationDirector.new().generate_game_world(_world, rng)

func test_the_cycle_of_years() -> void:
	check(InternationalCircuit.is_olympic_year(2028) and InternationalCircuit.is_olympic_year(2024), "Olympics every four years")
	check(not InternationalCircuit.is_olympic_year(2026), "not in between")
	check_eq(_ids(2028), ["vnl", "olympics", "continental_AVC", "continental_CEV", "continental_NORCECA",
		"continental_CAVB", "continental_CSV"], "an Olympic year: VNL, Olympics, continental championships")
	check_eq(_ids(2027), ["vnl", "pan_american_games", "world_championship"],
		"the year before: VNL, the Pan American Games and the World Championship")
	check_eq(_ids(2026), ["vnl", "continental_AVC", "continental_CEV", "continental_NORCECA",
		"continental_CAVB", "continental_CSV", "asian_games"], "two years before: continental championships, then the Asian Games")
	check_eq(GameDate.to_ymd(int(InternationalCircuit.competitions_in(2026)[0]["start_day"])), {"year": 2026, "month": 6, "day": 10},
		"the VNL from 10 June")
	check_eq(GameDate.to_ymd(int(InternationalCircuit.competitions_in(2028)[1]["start_day"])), {"year": 2028, "month": 7, "day": 15},
		"LA28 from 15 July")
	for year in [2026, 2027, 2028]:
		var last := 0
		for competition in InternationalCircuit.competitions_in(year):
			var day := int(competition["start_day"])
			check(day >= last, "%d: in date order" % year)
			last = day
			var date := GameDate.to_ymd(day)
			check(int(date["year"]) == year and int(date["month"]) >= 5 and int(date["month"]) <= 9,
				"%d: between the club seasons (May to September)" % year)

func test_olympic_qualification_follows_the_gdd() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var ranked := circuit._ranked_nations(_world)
	# Continental champions two years before, and a World Championship the year before.
	var champions := {"CAVB": "KEN", "AVC": "THA", "CEV": "CZE", "NORCECA": "GUA", "CSV": "PER"}
	for confederation in champions:
		circuit.history["2026|continental_%s" % confederation] = {"champion": champions[confederation], "ranking": [champions[confederation]]}
	circuit.history["2027|world_championship"] = {"champion": "MAR", "ranking": ["MAR", "PAN", "PAK", "ITA"]}
	var olympics := InternationalCircuit.competitions_in(2028)[1]
	var teams := circuit.entrants(_world, olympics, 2028, "RWA")
	check_eq(teams.size(), InternationalCircuit.OLYMPICS_SIZE, "twelve teams")
	for team in ["RWA"] + champions.values() + ["MAR", "PAN", "PAK"]:
		check(teams.has(team), "%s qualifies" % team)
	var by_ranking := ranked.filter(func(id: String) -> bool:
		return not (["RWA", "MAR", "PAN", "PAK"] + champions.values()).has(id)).slice(0, 3)
	for team in by_ranking:
		check(teams.has(team), "%s qualifies by ranking" % team)
	_check_unique_and_seeded(teams, ranked)

func test_world_championship_qualification_follows_the_gdd() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var ranked := circuit._ranked_nations(_world)
	var podiums := {"CAVB": ["KEN", "MAR", "RWA"], "AVC": ["THA", "PAK", "IND"], "CEV": ["CZE", "UKR", "BUL"],
		"NORCECA": ["GUA", "PAN", "DOM"], "CSV": ["PER", "VEN", "COL"]}
	for confederation in podiums:
		circuit.history["2026|continental_%s" % confederation] = {"champion": podiums[confederation][0], "ranking": podiums[confederation]}
	circuit.history["2025|world_championship"] = {"champion": "CMR", "ranking": ["CMR"]}
	var championship: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "world_championship")[0]
	var teams := circuit.entrants(_world, championship, 2027, "EGY")
	check_eq(teams.size(), InternationalCircuit.WORLD_CHAMPIONSHIP_SIZE, "32 teams")
	for team in ["EGY", "CMR"]:
		check(teams.has(team), "%s qualifies (host and holder)" % team)
	for confederation in podiums:
		for team in podiums[confederation]:
			check(teams.has(team), "%s qualifies from the %s podium" % [team, confederation])
	_check_unique_and_seeded(teams, ranked)

func test_continental_shapes_follow_the_2026_editions() -> void:
	var europe := InternationalCircuit._format_for({"id": "continental_CEV", "kind": "continental_championship",
		"confederation": "CEV"}, 24, RulesProfile.Gender.MEN)
	check_eq(europe.stages[0]["pools"], 4, "EuroVolley: four pools")
	check_eq(europe.stages[0]["advance_per_pool"], 4, "of six, the top four to a round of 16")
	var small := InternationalCircuit._format_for({"id": "continental_CEV", "kind": "continental_championship",
		"confederation": "CEV"}, 7, RulesProfile.Gender.MEN)
	check_eq(small.stages[0]["pools"], 2, "fewer teams, fewer pools (at least three a pool)")
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var pan_am: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "pan_american_games")[0]
	var teams := circuit.entrants(_world, pan_am, 2027, "")
	check_eq(teams.size(), 8, "the Pan American Games: eight")
	for team in teams:
		check(InternationalCircuit._confederation_of(_world, team) in ["NORCECA", "CSV"], "%s is from the Americas" % team)

func test_the_vnl_plays_twelve_each() -> void:
	var circuit := InternationalCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var entry := circuit.play_competition(_world, 2026, InternationalCircuit.competitions_in(2026)[0],
		InternationalCircuit.quick_play(_world, 3), rng)
	check_eq((entry["entrants"] as Array).size(), InternationalCircuit.VNL_SIZE, "eighteen teams")
	check((entry["entrants"] as Array).has(entry["host"]), "the Final Eight's host is a member")
	var host_rank := (entry["ranking"] as Array).find(entry["host"])
	check(host_rank >= 0 and host_rank < 8, "and plays the Final Eight (finished %d)" % (host_rank + 1))
	var played := {}
	for team in entry["entrants"]:
		played[team] = 0
	var preliminary := 0
	var format := CompetitionFormat.nations_league()
	var outcome := CompetitionRunner.run(format, entry["entrants"], InternationalCircuit.quick_play(_world, 3))
	for result in outcome["results"]:
		if int(result.get("stage", 0)) == 0:
			preliminary += 1
			played[result["home"]] += 1
			played[result["away"]] += 1
	check_eq(preliminary, 108, "108 preliminary matches, as in the real VNL")
	check(played.values().all(func(n: int) -> bool: return n == 12), "twelve each")

func test_seasons_play_out_and_the_vnl_moves() -> void:
	var circuit := _played(4)
	for year in range(2025, 2029):
		for competition in InternationalCircuit.competitions_in(year):
			var entry: Dictionary = circuit.history.get("%d|%s" % [year, competition["id"]], {})
			check(not entry.is_empty() and str(entry["champion"]) != "", "%d %s has a champion" % [year, competition["id"]])
	# The 2028 Olympics took the 2026 continental champions and the 2027 podium.
	var olympians: Array = circuit.history["2028|olympics"]["entrants"]
	for confederation in NationCatalogue.CONFEDERATIONS:
		check(olympians.has(circuit.champion_of(2026, "continental_%s" % confederation)), "%s's champion at the Olympics" % confederation)
	for team in circuit.top_of(2027, "world_championship", 3):
		check(olympians.has(team), "%s from the World Championship podium" % team)
	# VNL: 2028's last place is out, and the best-ranked outsider is in.
	var final: Array = circuit.history["2028|vnl"]["ranking"]
	check(not circuit.vnl_members.has(final.back()), "the VNL's last place is relegated")
	check_eq(circuit.vnl_members.size(), InternationalCircuit.VNL_SIZE, "the VNL keeps its size")
	# The ranking only moves points between teams.
	var total := 0.0
	for team in circuit.ranking.points:
		total += float(circuit.ranking.points[team])
	var fresh := InternationalCircuit.new()
	fresh.seed_ranking(_world)
	var start := 0.0
	for team in fresh.ranking.points:
		start += float(fresh.ranking.points[team])
	check(absf(total - start) < 0.01, "the ranking is zero-sum (%.2f vs %.2f)" % [total, start])

func test_same_seed_same_history() -> void:
	check_eq(_played(2).to_dict(), _played(2).to_dict(), "same seed, same years")

func _played(years: int) -> InternationalCircuit:
	var circuit := InternationalCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for year in range(2025, 2025 + years):
		circuit.run_year(_world, year, InternationalCircuit.quick_play(_world, year), rng)
	return circuit

func _ids(year: int) -> Array:
	return InternationalCircuit.competitions_in(year).map(func(c: Dictionary) -> String: return c["id"])

func _check_unique_and_seeded(teams: Array, ranked: Array) -> void:
	var seen := {}
	for team in teams:
		check(not seen.has(team), "%s entered once" % team)
		seen[team] = true
	var in_order := true
	for i in range(1, teams.size()):
		in_order = in_order and ranked.find(teams[i - 1]) < ranked.find(teams[i])
	check(in_order, "seeded by ranking")
