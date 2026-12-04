extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G4: a manager's own systems (their playbook) as plain data, saved, chosen and played
## through career commands, and a system for a single match in the match plan.

const Phase = PlayerRoleException.Phase
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_a_system_survives_plain_data() -> void:
	for original in RoleTemplates.systems():
		var data := original.to_dict()
		check_eq(TeamSystem.problem_with(data), "", "%s is a valid system" % original.display_name)
		var bytes_back: Variant = bytes_to_var(var_to_bytes(data))
		check_eq(bytes_back, data, "%s is plain data" % original.display_name)
		var copy := TeamSystem.from_dict(data)
		check_eq(copy.to_dict(), data, "%s round-trips" % original.display_name)
		for slot in range(6):
			for rotation in range(1, 7):
				for phase in [Phase.RECEIVE, Phase.TRANSITION, Phase.DEFENCE]:
					for in_system in [true, false]:
						check_eq(copy.instructions_for(slot, rotation, phase, in_system), original.instructions_for(slot, rotation, phase, in_system),
							"%s: slot %d, rotation %d, phase %d" % [original.display_name, slot, rotation, phase])

func test_a_bad_system_is_refused() -> void:
	var good := RoleTemplates.five_one_system().to_dict()
	check(TeamSystem.problem_with("5-1") != "", "not a dictionary")
	var bad := good.duplicate(true)
	bad["roles"].pop_back()
	check(TeamSystem.problem_with(bad).contains("six roles"), "five roles")
	bad = good.duplicate(true)
	bad["roles"][0]["behaviours"]["fly"] = true
	check(TeamSystem.problem_with(bad).contains("fly"), "an unknown behaviour")
	bad = good.duplicate(true)
	bad["roles"][2]["behaviours"]["block_lane"] = 9
	check(TeamSystem.problem_with(bad).contains("block_lane"), "a lane out of range")
	bad = good.duplicate(true)
	bad["exceptions"].append({"slot": 1, "rotations": [7], "phases": 7, "changes": {}})
	check(TeamSystem.problem_with(bad).contains("rotations"), "rotation 7")
	bad = good.duplicate(true)
	bad["name"] = "  "
	check(TeamSystem.problem_with(bad).contains("name"), "no name")

var _world: SimulationWorldState

func _career() -> CareerLoop:
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	SimulationDirector.new().generate_game_world(_world, rng)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(_world, [_world.leagues_by_nation["ITA"][0].clubs[0].id], 2026, 5)
	return loop

func _custom(name: String) -> Dictionary:
	var system := RoleTemplates.four_two_system()
	system.display_name = name
	system.id = "made-up-by-the-client"
	return system.to_dict()

func test_the_playbook_is_kept_through_commands() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var manager := loop.human_manager()
	var team := loop._club_team(club_id)
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": _custom("Our 4-2")}), "", "saved")
	check_eq(manager.systems.size(), 1, "in the playbook")
	check_eq(str(manager.systems[0]["id"]), "custom-1", "the career gives the id")
	check_eq(loop.submit({"type": "tactics", "club": club_id, "values": {"preferred_system": "custom-1"}}), "", "chosen")
	check_eq(team.team_strategy.playing_system().display_name, "Our 4-2", "the team plays it")
	check_eq(team.team_strategy.preferred_setter_system, TeamStrategy.SetterSystem.TWO_SETTER, "two setters")
	check_eq(manager.choose_system(team), "custom-1", "a human's choice is final")
	# Saving with its id again replaces it, and the team plays the new version.
	var edited := _custom("Our 4-2, revised")
	edited["id"] = "custom-1"
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": edited}), "", "replaced")
	check_eq(manager.systems.size(), 1, "still one system")
	check_eq(team.team_strategy.playing_system().display_name, "Our 4-2, revised", "the team plays the new version")
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": _custom("Second")}), "", "another")
	check_eq(str(manager.systems[1]["id"]), "custom-2", "the next id")
	# Refusals.
	check(loop.submit({"type": "tactics", "club": club_id, "values": {"preferred_system": "custom-9"}}).contains("no system"), "an unknown system")
	var broken := _custom("Broken")
	broken["roles"] = []
	check(loop.submit({"type": "save_system", "club": club_id, "system": broken}).contains("six roles"), "a broken system")
	check(loop.submit({"type": "save_system", "club": _world.clubs[1].id, "system": _custom("Theirs")}).contains("don't manage"), "only your own club")
	# Deleting the system the team plays puts it back on the 5-1.
	check_eq(loop.submit({"type": "delete_system", "club": club_id, "system_id": "custom-1"}), "", "deleted")
	check_eq(manager.preferred_system, "five_one", "back to the 5-1")
	check_eq(team.team_strategy.playing_system().id, RoleTemplates.FIVE_ONE_ID, "and the team plays it")
	check(loop.submit({"type": "delete_system", "club": club_id, "system_id": "five_one"}) != "", "built-ins can't be deleted")
	check_eq(loop.command_journal.filter(func(entry: Dictionary) -> bool: return str(entry["command"]["type"]).ends_with("_system")).size(), 4, "journaled")

func test_a_system_for_one_match() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var team := loop._club_team(club_id)
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": _custom("Saturday special")}), "", "saved")
	check_eq(loop.submit({"type": "match_plan", "club": club_id, "server": "", "libero": "", "system": "custom-1"}), "", "planned")
	check_eq(team.team_strategy.playing_system().display_name, "Saturday special", "for the next match")
	# A tactics change before the match keeps the plan's system for it.
	check_eq(loop.submit({"type": "tactics", "club": club_id, "values": {"block_commit": 1.2}}), "", "tactics")
	check_eq(team.team_strategy.playing_system().display_name, "Saturday special", "still planned")
	check(loop.submit({"type": "match_plan", "club": club_id, "system": "nonsense"}).contains("no system"), "an unknown system")
	var path := "user://playbook_test.res"
	check_eq(loop.save_to(path), OK, "saved")
	var loaded := CareerLoop.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check_eq(loaded.match_systems, {club_id: "custom-1"}, "the plan is saved")
	check_eq(loaded.human_manager().systems, loop.human_manager().systems, "and the playbook")
	check_eq(loaded._club_team(club_id).team_strategy.playing_system().display_name, "Saturday special", "and the team's system")
	var news: Array[Dictionary] = []
	while not news.any(func(item: Dictionary) -> bool: return item["kind"] == "result") and loop.current_day() < GameDate.from_ymd(2027, 1, 1):
		news.append_array(loop.continue_to_next_stop())
	check(news.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "the match is played")
	check(loop.match_systems.is_empty(), "the plan is used up")
	check_eq(team.team_strategy.playing_system().id, RoleTemplates.FIVE_ONE_ID, "the usual system is back")

func test_a_match_plays_with_a_custom_system() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var names: Array[String] = ["Ana", "Bea", "Cleo"]
	var home := TeamData.new()
	home.populate_squad(rng, names, names)
	var away := TeamData.new()
	away.populate_squad(rng, names, names)
	var manager := ManagerData.generate("M-G4", "ITA", 3)
	manager.is_human = true
	var system := RoleTemplates.five_one_system()
	system.display_name = "Setter blocks the middle"
	system.set_role_changes(0, {"block_lane": PlayerRoleDefinition.Lane.MIDDLE})
	var data := system.to_dict()
	data["id"] = "custom-1"
	manager.systems.append(data)
	manager.preferred_system = "custom-1"
	manager.apply_to(home)
	check_eq(home.team_strategy.playing_system().display_name, "Setter blocks the middle", "the team has it")
	var sim := MatchSimulation.new(home, away, 4, null, MatchFixtures.short_rules())
	sim.record_detail = false
	sim.play_match()
	check(sim.match_over, "the match is played to the end")
