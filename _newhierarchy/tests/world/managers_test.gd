extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E4: managers as world entities. Every club and national team has one; their tactical
## preferences are what the team plays; they save with the world.

func test_every_team_has_a_manager_who_sets_its_play() -> void:
	var world := _world()
	check_eq(world.managers.size(), world.clubs.size() + world.national_team_by_nation.size(), "one per club and national team")
	var by_id := {}
	for manager in world.managers:
		by_id[manager.id] = manager
	var club: ClubData = world.clubs[0]
	var manager: ManagerData = by_id[world.manager_of[club.id]]
	check_eq(manager.current_team("club"), club.id, "in the job")
	check_eq(club.team.team_strategy.set_distribution_preference, manager.set_distribution, "the team sets as the manager wants")
	check_eq(club.team.team_strategy.libero_style, manager.libero_style, "and uses the libero their way")
	var styles := {}
	for other in world.managers:
		styles[snappedf(other.set_distribution, 0.01)] = true
	check(styles.size() > world.managers.size() / 2, "managers differ")

func test_a_new_job_and_saving() -> void:
	var world := _world()
	var manager: ManagerData = world.managers[0]
	var other: ClubData = world.clubs[1]
	manager.take_job(other.id, "club", 9000)
	manager.apply_to(other.team)
	check_eq(manager.current_team("club"), other.id, "moved on")
	check_eq(manager.history.size(), 2, "the old job is in the history")
	check_eq(int(manager.history[0]["to_day"]), 9000, "ended when the new one began")
	manager.is_human = true
	manager.owner_id = "local-profile-1"
	var loaded := WorldSave.restore(WorldSave.create(world))
	check_eq(loaded.managers.size(), world.managers.size(), "every manager saved")
	check_eq(loaded.managers[0].to_dict(), manager.to_dict(), "with everything about them")
	check_eq(loaded.manager_of, world.manager_of, "and who holds which team")
	check_eq(loaded.clubs[1].team.team_strategy.block_commit_tendency, manager.block_commit, "and the team still plays their way")

func _world() -> SimulationWorldState:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "BRA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 81
	SimulationDirector.new().generate_game_world(world, rng)
	return world

func test_standing_orders_shape_the_ai() -> void:
	var manager := ManagerData.generate("M-x", "ITA", 1)
	manager.standing_orders = {"timeout_after_run": 2, "rest_tired_below": 0.9}
	manager.temperament = 0.8
	var team := TeamData.new()
	manager.apply_to(team)
	check_eq(team.team_strategy.timeout_after_run, 2, "the timeout order reaches the team")
	check_eq(team.team_strategy.rest_tired_below, 0.9, "so does the rest order")
	check_eq(team.team_strategy.coach_temperament, 0.8, "and the coach's temper")
	var a := TeamData.new()
	var b := TeamData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var names: Array[String] = ["Ana", "Bea"]
	a.populate_squad(rng, names, names)
	b.populate_squad(rng, names, names)
	a.team_strategy.timeout_after_run = 2
	var sim := MatchSimulation.new(a, b, 3)
	sim.record_detail = false
	sim.play_point()
	sim.last_point_winner_slot = "b"
	sim.run_slot = "b"
	sim.run_length = 2
	var stage := PointBreakStage.new()
	check(stage.decide_timeout(sim, "a") != null, "a run of two brings this manager's timeout")
	a.team_strategy.timeout_after_run = 3
	check(stage.decide_timeout(sim, "a") == null, "but not one who waits for three")

func test_the_system_suits_the_squad() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var team := TeamData.new()
	var names: Array[String] = ["Ana", "Bea"]
	team.populate_squad(rng, names, names)
	var fan := ManagerData.generate("M-62", "ITA", 1)
	fan.preferred_system = "six_two"
	for athlete in team.match_players:
		athlete.set = 5.0
		athlete.dump = 5.0
	team.match_players[0].set = 99.0
	team.match_players[0].dump = 99.0
	check_eq(fan.choose_system(team), "five_one", "one real setter: a 5-1 even for a 6-2 fan")
	team.match_players[1].set = 99.0
	team.match_players[1].dump = 99.0
	check_eq(fan.choose_system(team), "six_two", "two of them: the fan's 6-2")
	var purist := ManagerData.generate("M-51", "ITA", 1)
	purist.preferred_system = "five_one"
	check_eq(purist.choose_system(team), "five_one", "and for a 5-1 manager")
