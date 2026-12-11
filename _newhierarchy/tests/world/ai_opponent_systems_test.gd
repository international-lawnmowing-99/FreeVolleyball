extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G4.4: AI managers keep a system per opponent in the same standing order as a human's
## (ManagerData.OPPONENT_SYSTEMS), planned before each season from the squads (a 6-2 against
## a block clearly better than their attack, a 5-1 against one clearly weaker), and the
## matches they play set the AI side up with it.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

var _world: SimulationWorldState

func _generated_world() -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	SimulationDirector.new().generate_game_world(world, rng)
	return world

## A held-match-day career (G5) at the second club of Italy's top league, quick model.
func _career() -> CareerLoop:
	_world = _generated_world()
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = true
	loop.start(_world, [_world.leagues_by_nation["ITA"][0].clubs[1].id], 2026, 5)
	return loop

func _two_setters(team: TeamData) -> bool:
	return team.team_strategy.preferred_setter_system == TeamStrategy.SetterSystem.TWO_SETTER

func _manager(world: SimulationWorldState, club_id: String) -> ManagerData:
	return Economy.manager_index(world)[club_id]

func test_the_choice_by_block_and_attack() -> void:
	var edge := ManagerData.OPPONENT_BLOCK_EDGE
	check_eq(ManagerData.opponent_system_choice("five_one", 70.0, 70.0 + edge), "six_two", "a 5-1 side keeps the 6-2 against a clearly better block")
	check_eq(ManagerData.opponent_system_choice("five_one", 70.0, 70.0 + edge - 0.1), "five_one", "not against one just short of the edge")
	check_eq(ManagerData.opponent_system_choice("five_one", 80.0, 60.0), "five_one", "nor against a weak block")
	check_eq(ManagerData.opponent_system_choice("six_two", 70.0 + edge, 70.0), "five_one", "a 6-2 side keeps the 5-1 against a clearly weaker block")
	check_eq(ManagerData.opponent_system_choice("six_two", 60.0, 80.0), "six_two", "and its 6-2 against a strong one")
	check_eq(ManagerData.opponent_system_choice("four_two", 50.0, 90.0), "four_two", "other systems are left alone")

func test_an_ai_manager_keeps_different_systems_for_different_opponents() -> void:
	var world := _generated_world()
	var clubs: Array = world.leagues_by_nation["ITA"][0].clubs
	var blocks := {}
	for club in clubs:
		blocks[club.id] = ManagerData.top_three(club.team, "block")
	var kept_any := false
	var usual_any := false
	for usual in ["five_one", "six_two"]:
		for club in clubs:
			var manager := _manager(world, club.id)
			check(not manager.is_human, "an AI manager at %s" % club.id)
			var opponents := blocks.duplicate()
			opponents.erase(club.id)
			manager.plan_opponent_systems(club.team, usual, opponents)
			var attack := ManagerData.top_three(club.team, "spike")
			for opponent_id in opponents:
				var expected := ManagerData.opponent_system_choice(usual, attack, float(blocks[opponent_id]))
				var kept := manager.system_against(opponent_id)
				check_eq(kept if kept != "" else usual, expected, "%s (%s) against %s" % [club.id, usual, opponent_id])
				kept_any = kept_any or kept != ""
				usual_any = usual_any or kept == ""
	check(kept_any, "some opponents get another system")
	check(usual_any, "and some the usual one")
	# Planned afresh: a manager with nobody to face keeps no orders.
	var manager := _manager(world, clubs[0].id)
	manager.plan_opponent_systems(clubs[0].team, "six_two", {})
	check(not manager.standing_orders.has(ManagerData.OPPONENT_SYSTEMS), "earlier orders go")
	check(manager.standing_orders.has("timeout_after_run"), "the other standing orders stay")

func test_a_squad_that_cannot_play_the_other_system_keeps_none() -> void:
	var world := _generated_world()
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[4]
	var team := club.team
	var manager := _manager(world, club.id)
	# Nobody but the best setter can set any more: the 6-2's second setter slot fits badly.
	var best: AthleteData = null
	for athlete in team.match_players:
		if best == null or athlete.set > best.set:
			best = athlete
	for athlete in team.match_players:
		if athlete != best:
			athlete.set = 1.0
	var fits := ManagerData.system_fits(team)
	check(float(fits["six_two"]) < float(fits["five_one"]) * (1.0 - ManagerData.OPPONENT_FIT_TOLERANCE),
		"the 6-2 fits clearly worse (%s)" % [fits])
	manager.plan_opponent_systems(team, "five_one", {"XXX-C001": 99.0})
	check_eq(manager.system_against("XXX-C001"), "", "no 6-2 kept even against a huge block")

func test_a_human_managers_orders_are_left_alone() -> void:
	var manager := ManagerData.generate("M-1", "ITA", 4)
	manager.is_human = true
	manager.set_system_against("ITA-C003", "six_two")
	var team := TeamData.new()
	manager.plan_opponent_systems(team, "five_one", {"ITA-C003": 10.0})
	check_eq(manager.system_against("ITA-C003"), "six_two", "untouched")
	check(ManagerData.HIDDEN_FIELDS.has("standing_orders"), "standing orders are marked hidden (seam 5)")

func test_the_match_team_is_a_copy_set_up_for_the_opponent() -> void:
	var world := _generated_world()
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[3]
	var opponent: ClubData = world.leagues_by_nation["ITA"][0].clubs[0]
	var team := club.team
	var manager := _manager(world, club.id)
	manager.apply_to(team, "five_one")
	var six_before := team.court_players.duplicate()
	var spots_before: Array = six_before.map(func(a: AthleteData) -> int: return a.rotation_position)
	check(ManagerData.team_for_match(world, club.id, opponent.id, team) == team, "no order: the club's own team")
	manager.set_system_against(opponent.id, "six_two")
	var unavailable: AthleteData = team.court_players[0]
	team.unavailable[unavailable] = true
	var view := ManagerData.team_for_match(world, club.id, opponent.id, team)
	check(view != team, "an order: a copy")
	check(_two_setters(view), "set up for the 6-2")
	check(not _two_setters(team), "the club's team still plays its 5-1")
	check_eq(team.court_players, six_before, "and keeps its six")
	check_eq(six_before.map(func(a: AthleteData) -> int: return a.rotation_position), spots_before, "and their rotation spots")
	check_eq(view.court_players.size(), 6, "the copy has a six")
	check(not view.court_players.has(unavailable) and not view.bench_players.has(unavailable), "without an unavailable player")
	check(view.match_players == team.match_players, "the same athletes")
	check(ManagerData.team_for_match(world, club.id, "XXX-C999", team) == team, "another opponent: the usual team")
	team.unavailable.erase(unavailable)
	team.is_human = true
	check(ManagerData.team_for_match(world, club.id, opponent.id, team) == team, "a human club's team is never swapped")
	team.is_human = false

func test_a_detailed_match_plays_the_kept_system() -> void:
	var world := _generated_world()
	var clubs: Array = world.leagues_by_nation["ITA"][0].clubs
	var home: ClubData = clubs[2]
	var away: ClubData = clubs[3]
	_manager(world, home.id).set_system_against(away.id, "six_two")
	var teams := {home.id: home.team, away.id: away.team}
	var seen := {}
	var on_played := func(_h: String, _a: String, _key: String, sim: MatchSimulation) -> void:
		seen["home"] = sim.match_data_for_slot("a").strategy.preferred_setter_system
		seen["away"] = sim.match_data_for_slot("b").strategy.preferred_setter_system
	var team_for := func(club_id: String, opponent_id: String, team: TeamData) -> TeamData:
		return ManagerData.team_for_match(world, club_id, opponent_id, team)
	var play := CompetitionRunner.simulated_play(teams, MatchFixtures.short_rules(1, 5, 5), 3, on_played, team_for)
	var sets: Array = play.call(home.id, away.id, "g1")
	check(not sets.is_empty(), "played")
	check_eq(seen.get("home"), TeamStrategy.SetterSystem.TWO_SETTER, "the home side plays the 6-2 kept for this opponent")
	check_eq(seen.get("away"), away.team.team_strategy.preferred_setter_system, "the away side its usual system")
	check(not _two_setters(home.team), "the club's own team unchanged")

func test_a_career_plans_orders_applies_them_and_saves_them() -> void:
	var loop := _career()
	var human_id: String = loop.human_clubs[0]
	check(not loop.human_manager().standing_orders.has(ManagerData.OPPONENT_SYSTEMS), "the human manager gets no orders")
	var orders := {}
	for club in _world.leagues_by_nation["ITA"][0].clubs:
		var manager := loop._manager_for(club.id)
		if manager.is_human:
			continue
		var kept: Dictionary = manager.standing_orders.get(ManagerData.OPPONENT_SYSTEMS, {})
		for opponent_id in kept:
			check(_world.leagues_by_nation["ITA"][0].clubs.any(func(c: ClubData) -> bool: return c.id == opponent_id),
				"%s's orders are for its league's clubs" % club.id)
		if not kept.is_empty():
			orders[manager.id] = kept.duplicate()
	check(not orders.is_empty(), "some AI managers keep a system for an opponent")
	# The human club's opponent plays the system its manager keeps against the human club.
	loop.advance_to_match_day()
	check(loop.has_match_day(), "a match day")
	var data := loop.match_day()
	var slot := "b" if data["home"] == human_id else "a"
	var opponent_id := str(data["away"] if slot == "b" else data["home"])
	var opponent_manager := loop._manager_for(opponent_id)
	var usual_two := _two_setters(loop._club_team(opponent_id))
	opponent_manager.set_system_against(human_id, "five_one" if usual_two else "six_two")
	var sim := loop._match_day_sim(data, false)
	check_eq(sim.match_data_for_slot(slot).strategy.preferred_setter_system == TeamStrategy.SetterSystem.TWO_SETTER, not usual_two,
		"the opponent plays the kept system")
	check_eq(loop.human_slot(sim), "a" if slot == "b" else "b", "the human side is still the club's own team")
	# The orders save and load with the managers.
	var path := "user://ai_opponent_systems_test.res"
	check_eq(loop.save_to(path), OK, "saved")
	var loaded := CareerLoop.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	orders[opponent_manager.id] = opponent_manager.standing_orders[ManagerData.OPPONENT_SYSTEMS].duplicate()
	var by_id := {}
	for manager in loaded.world.managers:
		by_id[manager.id] = manager
	for manager_id in orders:
		check_eq((by_id[manager_id] as ManagerData).standing_orders.get(ManagerData.OPPONENT_SYSTEMS, {}), orders[manager_id],
			"%s's orders come back" % manager_id)
	check_eq((by_id[opponent_manager.id] as ManagerData).system_against(human_id), "five_one" if usual_two else "six_two",
		"including one set later")

func test_a_new_job_drops_an_ai_managers_orders() -> void:
	var manager := ManagerData.generate("M-1", "ITA", 4)
	manager.set_system_against("ITA-C003", "six_two")
	manager.take_job("ITA-C002", "club", 10)
	check_eq(manager.system_against("ITA-C003"), "", "planned for the old squad, so gone")
	var human := ManagerData.generate("M-2", "ITA", 4)
	human.is_human = true
	human.set_system_against("ITA-C003", "six_two")
	human.take_job("ITA-C002", "club", 10)
	check_eq(human.system_against("ITA-C003"), "six_two", "a human's orders stay")
