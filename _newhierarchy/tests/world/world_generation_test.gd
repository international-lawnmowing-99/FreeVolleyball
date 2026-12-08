extends "res://_newhierarchy/tests/framework/TestCase.gd"

## W1–W5: the nation catalogue, talent pools, clubs and league pyramids, initial rosters
## with some players abroad, and national teams, on a small seeded world.

const NATIONS: Array[String] = ["BRA", "ITA", "USA", "VAT", "ANT", "NZL"]

var _world: SimulationWorldState

func before_each() -> void:
	if _world == null:
		_world = _generate(7)

func test_the_nation_catalogue() -> void:
	var catalogue := NationCatalogue.load_default()
	check_eq(catalogue.nations.size(), 222, "every nation in the file")
	check_eq(catalogue.get_nation("ANT").population, 3000, "Antarctica stays")
	check_eq(catalogue.get_nation("VAT").confederation, "CEV", "so does the Vatican")
	check_eq(catalogue.get_nation("ISR").confederation, "CEV", "Israel plays in Europe")
	check_eq(catalogue.get_nation("KAZ").confederation, "AVC", "Kazakhstan in Asia")
	check_eq(catalogue.get_nation("AUS").confederation, "AVC", "Oceania in AVC")
	for confederation in NationCatalogue.CONFEDERATIONS:
		check(catalogue.in_confederation(confederation).size() > 5, "%s has members" % confederation)
	for nation in catalogue.nations:
		# W1.1: only the two nations without an economy keep the default GDP.
		check_eq(nation.has_defaults, nation.id in ["ANT", "PEN"], "%s has GDP and culture data" % nation.id)
		check(nation.volleyball_culture >= 0.1 and nation.volleyball_culture <= 1.0, "%s's culture is in range" % nation.id)
	check(catalogue.get_nation("POL").volleyball_culture > catalogue.get_nation("IND").volleyball_culture, "Poland is keener than India")
	check_eq(catalogue.get_nation("SCO").iso, "GB-SCT", "the home nations use their subdivision codes")

func test_talent_pools_follow_population_and_culture() -> void:
	var model := TalentPoolModel.new()
	var catalogue := NationCatalogue.load_default()
	var big := model.pool_for(catalogue.get_nation("USA"))
	var tiny := model.pool_for(catalogue.get_nation("VAT"))
	check(int(big["size"]) > 10 * int(tiny["size"]), "bigger nations, bigger pools")
	check(float(big["mean_skill"]) > float(tiny["mean_skill"]), "and stronger")
	check(int(tiny["size"]) >= TalentPoolModel.BASE_SIZE and int(tiny["size"]) < TalentPoolModel.BASE_SIZE + 5, "the full world gives everyone a small league")
	var tiny_default := model.pool_for(catalogue.get_nation("VAT"), WorldGenerationSettings.DEFAULT_SCALE)
	check_eq(int(tiny_default["size"]), TalentPoolModel.MIN_SIZE, "the default world gives the smallest a two-club league")
	var keen := NationData.from_dict({"id": "X", "population": 5000000, "volleyball_culture": 0.9})
	var indifferent := NationData.from_dict({"id": "Y", "population": 5000000, "volleyball_culture": 0.1})
	check(float(model.pool_for(keen)["mean_skill"]) > float(model.pool_for(indifferent)["mean_skill"]), "culture makes players better")

func test_every_nation_has_a_league_and_a_national_team() -> void:
	for nation_id in NATIONS:
		var leagues: Array = _world.leagues_by_nation.get(nation_id, [])
		check(not leagues.is_empty(), "%s has a league" % nation_id)
		if not leagues.is_empty():
			check(leagues[0].clubs.size() >= _world.generation_settings.min_teams_per_tier, "%s's top tier has at least two clubs" % nation_id)
			for club in leagues[0].clubs:
				check(club.team.match_players.size() >= 12, "%s can field a squad" % club.name)
		var team: TeamData = _world.national_team_by_nation.get(nation_id)
		check(team != null and team.match_players.size() == 14, "%s has a national squad of 14" % nation_id)
		if team != null:
			for athlete in team.match_players:
				check_eq(athlete.nationality_id, nation_id, "national players are nationals")
	check(_world.leagues_by_nation["USA"].size() > 1, "a big nation has a pyramid")

func test_rosters() -> void:
	var settings := _world.generation_settings
	var abroad := 0
	for club in _world.clubs:
		var foreigners := 0
		for athlete in club.team.match_players:
			if athlete.nationality_id != club.nation_id:
				foreigners += 1
		check(foreigners <= settings.foreign_player_cap, "%s respects the foreign cap" % club.name)
		abroad += foreigners
		if club.tier == 0:
			check_eq(club.team.match_players.size(), settings.squad_size, "%s has a full squad" % club.name)
			check_eq(club.team.court_players.size(), 6, "%s has a starting six" % club.name)
	check(abroad > 0, "some players start abroad (%d)" % abroad)
	var best: ClubData = _world.clubs[0]
	for club in _world.clubs:
		if club.reputation > best.reputation:
			best = club
	check_eq(best.reputation, 1.0, "the best squad sets the reputation scale")
	check_eq(best.tier, 0, "in a top tier")
	var brazil: Array = _world.leagues_by_nation["BRA"]
	check(brazil[0].clubs[0].reputation > brazil.back().clubs.back().reputation, "the best players go to the best clubs")

func test_same_seed_same_world() -> void:
	var again := _generate(7)
	check_eq(again.players.size(), _world.players.size(), "same size")
	var same := true
	for i in range(mini(200, again.players.size())):
		same = same and again.players[i].athlete_id == _world.players[i].athlete_id \
			and is_equal_approx(again.players[i].spike, _world.players[i].spike)
	check(same, "same athletes")
	check(_generate(8).players[0].spike != _world.players[0].spike, "another seed, another world")

func test_a_generated_league_plays() -> void:
	var league: LeagueData = _world.leagues_by_nation["NZL"][0]
	var by_id := {}
	for club in league.clubs.slice(0, 3):
		by_id[club.id] = club.team
	var format := CompetitionFormat.league(false, 0)
	var run := CompetitionRunner.run(format, by_id.keys(), func(home: String, away: String, _key: String) -> Array:
		return [Vector2i(25, 20), Vector2i(25, 20), Vector2i(25, 20)] if home < away else [Vector2i(20, 25), Vector2i(20, 25), Vector2i(20, 25)])
	check_eq(run["results"].size(), 3, "the clubs play a round robin")
	var sim := MatchSimulation.new(league.clubs[0].team, league.clubs[1].team, 3)
	for _i in range(10):
		sim.play_point()
	check_eq(sim.rally_number, 10, "generated clubs play real matches")

func _generate(seed_value: int) -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids = NATIONS
	world.generation_settings.scale = 0.3
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	SimulationDirector.new().generate_game_world(world, rng)
	return world
