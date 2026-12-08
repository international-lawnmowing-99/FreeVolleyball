extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G0 (decision 58): the one-off game and the tournament mode, on the simulation side.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_tournament_plays_to_a_champion_with_the_players_matches_waiting"]

var _world: SimulationWorldState

func before_each() -> void:
	if _world != null:
		return
	_world = NewCareerScreen.make_world(21, RulesProfile.Gender.MEN,
		["ITA", "BRA", "POL", "USA", "JPN", "FRA", "ARG", "SRB", "TUR", "IRI", "CUB", "CAN", "GER", "CHN"] as Array[String], 0.1)

func test_teams_by_key_and_random_picks_by_nation() -> void:
	var clubs := OneOffGame.keys(_world, "club")
	var nationals := OneOffGame.keys(_world, "national")
	check(not clubs.is_empty() and nationals.size() >= 12, "clubs and national teams to choose from")
	check_eq(OneOffGame.team_for(_world, "national:ITA"), _world.national_team_by_nation["ITA"], "a national key")
	check_eq(OneOffGame.nation_of(_world, clubs[0]), _world.clubs.filter(func(c: ClubData) -> bool: return "club:" + c.id == clubs[0])[0].nation_id, "a club key's nation")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var nations_seen := {}
	for _i in range(200):
		var key := OneOffGame.random_key(_world, "club", rng, clubs[0])
		check(key != clubs[0], "never the other side's team")
		nations_seen[OneOffGame.nation_of(_world, key)] = int(nations_seen.get(OneOffGame.nation_of(_world, key), 0)) + 1
	check_eq(nations_seen.size(), OneOffGame.nations(_world, "club").size(), "every nation comes up")
	var counts: Array = nations_seen.values()
	counts.sort()
	check(float(counts.back()) < 3.0 * float(counts.front()), "about as often each, however many clubs (%s)" % str(nations_seen))

func test_an_evaluation_and_a_one_off_match() -> void:
	var team := OneOffGame.team_for(_world, "national:BRA")
	var evaluation := OneOffGame.evaluate(team)
	check(float(evaluation["overall"]) > 0.0 and float(evaluation["spike"]) > 0.0, "ratings to compare")
	check(str(evaluation["best"]) != "", "and the best player")
	var sim := OneOffGame.make_match(_world, "national:BRA", "national:ITA", 5, "a")
	check(sim != null, "a match")
	check(sim.team_a.is_human and not sim.team_b.is_human, "coached from the chosen side")
	check_eq(sim.rules.max_squad_size, 14, "national teams under a senior event's rules")
	sim.record_detail = false
	sim.assisted_slots.append("a")
	sim.play_match()
	check(sim.match_over, "played to the end")
	OneOffGame.release(sim)
	check(not sim.team_a.is_human, "and the team goes back to the AI")
	check(OneOffGame.make_match(_world, "national:BRA", "national:BRA", 5) == null, "not against itself")

func test_a_tournament_plays_to_a_champion_with_the_players_matches_waiting() -> void:
	var olympics := TournamentMode.create(_world, "olympics", {}, "national:CUB", 3)
	check_eq(olympics.entrants.size(), 12, "twelve at the Olympics")
	check(olympics.entrants.has("national:CUB"), "the player's team is in")
	var watched := 0
	while true:
		var fixture := olympics.play_until_human()
		if fixture.is_empty():
			break
		check(fixture["home"] == "national:CUB" or fixture["away"] == "national:CUB", "only the player's matches wait")
		if watched == 0:
			var sim := olympics.make_match(fixture)
			sim.record_detail = false
			olympics.record_match(fixture, sim)
		else:
			olympics.play_quick(fixture)
		watched += 1
	check(watched >= 3, "the player's team played its pool (%d)" % watched)
	check(olympics.is_finished() and olympics.outcome()["champion"] != "", "to a champion")
	check_eq(olympics.summary().size(), 2, "with pools and a bracket to show")

func test_presets_and_a_custom_format_with_a_saved_team() -> void:
	var vnl := TournamentMode.create(_world, "nations_league", {}, "", 1)
	check(vnl != null and vnl.entrants.size() <= 18, "the VNL takes up to eighteen")
	var champions := TournamentMode.create(_world, "champions_league", {}, "", 1)
	check(champions != null and champions.entrants.all(func(k: String) -> bool: return k.begins_with("club:")), "clubs in the Champions League")
	var saved := OneOffGame.team_for(_world, OneOffGame.keys(_world, "club")[0])
	var custom := TournamentMode.create(_world, "custom", {"kind": "national", "teams": 6, "pools": 2, "advance": 2,
		"best_of": 3, "save_team": saved}, TournamentMode.SAVE_KEY, 4)
	check_eq(custom.entrants.size(), 6, "six in the custom format")
	check(custom.entrants.has(TournamentMode.SAVE_KEY), "the team from the save is in")
	while not custom.is_finished():
		var fixture := custom.play_until_human()
		if not fixture.is_empty():
			custom.play_quick(fixture)
	check(custom.outcome()["champion"] != "", "the custom tournament has a champion")
	check(custom.results_so_far().size() > 6, "and its results")
	check(TournamentMode.create(_world, "no such format") == null, "an unknown preset is refused")
