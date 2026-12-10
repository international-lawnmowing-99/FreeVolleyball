extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G4.3: a system kept for a particular opponent, as a standing order on the manager (seam 7),
## set through a checked `opponent_system` command (seam 1), saved with the world and played
## on that opponent's match day.

var _world: SimulationWorldState

## A held-match-day career (G5) at the top club of Italy's top league, with the quick model.
func _career() -> CareerLoop:
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	SimulationDirector.new().generate_game_world(_world, rng)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = true
	loop.start(_world, [_world.leagues_by_nation["ITA"][0].clubs[1].id], 2026, 5)
	return loop

func _opponent(loop: CareerLoop, club_id: String) -> String:
	var data := loop.match_day()
	return str(data["away"] if data["home"] == club_id else data["home"])

func _two_setters(team: TeamData) -> bool:
	return team.team_strategy.preferred_setter_system == TeamStrategy.SetterSystem.TWO_SETTER

func test_the_command_is_plain_data() -> void:
	var command := CareerCommands.opponent_system("ITA-C001", "ITA-C002", "six_two")
	check_eq(CareerCommands.opponent_system_from_dict(command), command, "round-trips")
	var parsed: Variant = JSON.parse_string(JSON.stringify(command))
	check_eq(CareerCommands.opponent_system_from_dict(parsed), command, "through JSON")
	check_eq(bytes_to_var(var_to_bytes(command)), command, "and through bytes")
	check_eq(CareerCommands.opponent_system_from_dict({"type": "opponent_system", "club": "ITA-C001", "opponent": 7, "system": ""}), {},
		"a wrong shape is no command")
	check_eq(CareerCommands.opponent_system_from_dict({"type": "tactics"}), {}, "nor is another command")

func test_the_order_is_checked_and_kept_on_the_manager() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var other: String = _world.leagues_by_nation["ITA"][0].clubs[2].id
	var manager := loop.human_manager()
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, other, "six_two")), "", "kept")
	check_eq(manager.system_against(other), "six_two", "on the manager")
	check_eq(manager.standing_orders[ManagerData.OPPONENT_SYSTEMS], {other: "six_two"}, "as standing-order data")
	check(loop.submit(CareerCommands.opponent_system(club_id, other, "seven_zero")).contains("no system"), "an unknown system")
	check(loop.submit(CareerCommands.opponent_system(club_id, "XXX-C999", "six_two")).contains("no such club"), "an unknown club")
	check(loop.submit(CareerCommands.opponent_system(club_id, club_id, "six_two")).contains("itself"), "not the club itself")
	check(loop.submit(CareerCommands.opponent_system(other, club_id, "six_two")).contains("don't manage"), "only your own club")
	check_eq(manager.system_against(other), "six_two", "refusals change nothing")
	check_eq(loop.command_journal.filter(func(entry: Dictionary) -> bool: return entry["command"]["type"] == "opponent_system").size(), 1, "journaled")
	# A deleted playbook system takes its orders with it.
	var mine := RoleTemplates.four_two_system()
	mine.display_name = "Our 4-2"
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": mine.to_dict()}), "", "saved")
	var third: String = _world.leagues_by_nation["ITA"][0].clubs[3].id
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, third, "custom-1")), "", "a playbook system")
	check_eq(loop.submit({"type": "delete_system", "club": club_id, "system_id": "custom-1"}), "", "deleted")
	check_eq(manager.system_against(third), "", "its order is gone")
	check_eq(manager.system_against(other), "six_two", "the others stay")
	# "" goes back to the usual system, and an empty order list leaves no key behind.
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, other, "")), "", "cleared")
	check(not manager.standing_orders.has(ManagerData.OPPONENT_SYSTEMS), "nothing left")
	check(manager.standing_orders.has("timeout_after_run"), "the other standing orders untouched")

func test_the_order_is_saved_and_old_saves_load() -> void:
	var manager := ManagerData.generate("M-1", "ITA", 4)
	manager.set_system_against("ITA-C003", "six_two")
	var copy := ManagerData.from_dict(bytes_to_var(var_to_bytes(manager.to_dict())))
	check_eq(copy.system_against("ITA-C003"), "six_two", "round-trips with the manager")
	var old := manager.to_dict()
	(old["standing_orders"] as Dictionary).erase(ManagerData.OPPONENT_SYSTEMS)
	check_eq(ManagerData.from_dict(old).system_against("ITA-C003"), "", "a save from before has none")
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var other: String = _world.leagues_by_nation["ITA"][0].clubs[2].id
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, other, "six_two")), "", "kept")
	var path := "user://opponent_systems_test.res"
	check_eq(loop.save_to(path), OK, "saved")
	var loaded := CareerLoop.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check_eq(loaded.human_manager().system_against(other), "six_two", "the career keeps it")

func test_the_kept_system_plays_on_that_match_day() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var team := loop._club_team(club_id)
	for club in _world.leagues_by_nation["ITA"][0].clubs:
		if club.id != club_id:
			check_eq(loop.submit(CareerCommands.opponent_system(club_id, club.id, "six_two")), "", "kept for %s" % club.id)
	check(not _two_setters(team), "the usual 5-1 before the match day")
	loop.advance_to_match_day()
	check(loop.has_match_day(), "a match day")
	var opponent := _opponent(loop, club_id)
	check_eq(loop.match_system_for(club_id), "six_two", "the order for %s" % opponent)
	check(_two_setters(team), "the team is set up with it")
	# A match plan's system for this match comes first; taking it away brings the order back.
	check_eq(loop.submit({"type": "match_plan", "club": club_id, "system": "five_one"}), "", "planned")
	check(not _two_setters(team), "the plan wins")
	check_eq(loop.submit({"type": "match_plan", "club": club_id, "system": ""}), "", "plan cleared")
	check(_two_setters(team), "the order again")
	# Clearing the order while the match day waits takes effect at once.
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, opponent, "")), "", "cleared")
	check(not _two_setters(team), "the usual system")
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, opponent, "six_two")), "", "kept again")
	check(_two_setters(team), "and back")
	loop.play_match_day()
	check(not loop.has_match_day() or _opponent(loop, club_id) != opponent, "the match is played")
	check(not _two_setters(team), "the usual system after it")

func test_without_an_order_the_usual_system_plays() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var team := loop._club_team(club_id)
	loop.advance_to_match_day()
	var opponent := _opponent(loop, club_id)
	var elsewhere := ""
	for club in _world.leagues_by_nation["ITA"][0].clubs:
		if club.id != club_id and club.id != opponent:
			elsewhere = club.id
	check_eq(loop.submit(CareerCommands.opponent_system(club_id, elsewhere, "six_two")), "", "kept for another club")
	check_eq(loop.match_system_for(club_id), "", "nothing for this opponent")
	check(not _two_setters(team), "the usual 5-1")
