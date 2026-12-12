extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G4.2: a system's serving formation and setter target, edited through
## `SystemPositionEdit` commands the sim checks, saved with the system, and played in the
## rally, where a formation that screens draws M6c's warning and its fault.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
## Positions 2 and 6 shoulder to shoulder just in front of the server (who stands at
## z = -3): legal at the serve, and a screen for a serve struck low.
const SCREEN_2 := Vector3(8.6, 0.0, -3.0)
const SCREEN_6 := Vector3(8.6, 0.0, -2.5)

func test_built_in_systems_have_no_formation_and_the_same_data() -> void:
	for system: TeamSystem in [RoleTemplates.five_one_system(), RoleTemplates.six_two_system(), RoleTemplates.four_two_system()]:
		check(system.serving_formation.is_empty(), "%s has no serving formation" % system.display_name)
		var data := system.to_dict()
		check(not data.has("serving_formation") and not data.has("setter_target"), "%s: no new keys" % system.display_name)
		for position in TeamSystem.SERVING_POSITIONS:
			check_eq(system.serving_spot(3, position), TeamServeStrategy.SERVE_DEFENCE_SETUP_BY_ROTATION[position], "default spot %d" % position)
		check_eq(system.setter_target(), RoleTacticalSystem.new().setter_target, "default setter target")
	check_eq(RoleTacticalSystem.new().setter_target, TeamStrategy.new().reception_target_local, "the setter target's default is the old one")

func test_edits_round_trip_as_plain_data() -> void:
	var edits := [SystemPositionEdit.serving_spot(4, 3, Vector3(2.5, 0.0, 0.5)),
		SystemPositionEdit.reset_serving_spot(2, 6), SystemPositionEdit.setter_target(Vector3(2.0, 0.0, -0.5))]
	for edit: SystemPositionEdit in edits:
		var data: Dictionary = edit.to_dict()
		var back := SystemPositionEdit.from_dict(data)
		check(back != null, "%s comes back" % edit.kind)
		if back != null:
			check_eq(back.to_dict(), data, "%s round-trips" % edit.kind)
		var through_json := SystemPositionEdit.from_dict(JSON.parse_string(JSON.stringify(data)))
		check(through_json != null and through_json.to_dict() == data, "%s through JSON" % edit.kind)
		var through_bytes := SystemPositionEdit.from_dict(bytes_to_var(var_to_bytes(data)))
		check(through_bytes != null and through_bytes.to_dict() == data, "%s through bytes" % edit.kind)
	for bad in [{}, {"type": "system_position", "kind": "teleport"}, {"type": "system_position", "kind": "serving_spot", "rotation": 1, "position": 2},
			{"type": "system_position", "kind": "serving_spot", "rotation": "one", "position": 2, "spot": [1.0, 0.0]},
			{"type": "system_position", "kind": "setter_target", "spot": [1.0]}, {"type": "match_command"}]:
		check(SystemPositionEdit.from_dict(bad) == null, "not an edit: %s" % str(bad))

func test_legal_edits_apply_and_illegal_ones_are_refused_with_a_reason() -> void:
	var system := RoleTemplates.five_one_system()
	check_eq(SystemPositionEdit.serving_spot(1, 2, SCREEN_2).apply_to(system), "", "position 2 back by the server")
	check_eq(system.serving_spot(1, 2), SCREEN_2, "moved")
	check_eq(system.serving_spot(2, 2), TeamSystem.default_serving_spot(2), "other rotations untouched")
	var before := system.to_dict()
	var refusals := {
		"position 3 behind position 6": SystemPositionEdit.serving_spot(1, 3, Vector3(7.5, 0.0, 0.0)),
		"position 4 right of position 3": SystemPositionEdit.serving_spot(1, 4, Vector3(1.7, 0.0, -1.0)),
		"off the court": SystemPositionEdit.serving_spot(1, 5, Vector3(9.5, 0.0, 2.0)),
		"on another player's spot": SystemPositionEdit.serving_spot(1, 6, SCREEN_2 + Vector3(0.1, 0.0, 0.1)),
		"the server": SystemPositionEdit.serving_spot(1, 1, Vector3(8.0, 0.0, -3.0)),
		"no rotation 7": SystemPositionEdit.serving_spot(7, 2, Vector3(2.0, 0.0, -2.0)),
		"setter target past the attack line": SystemPositionEdit.setter_target(Vector3(4.0, 0.0, 0.0)),
	}
	for label in refusals:
		var problem: String = refusals[label].apply_to(system)
		check(problem != "", "%s refused" % label)
	check_eq(system.to_dict(), before, "refused edits change nothing")
	check(SystemPositionEdit.serving_spot(1, 3, Vector3(7.5, 0.0, 0.0)).problem_with(system).contains("rule 7.4.1"), "the overlap rule named")
	check(SystemPositionEdit.serving_spot(1, 4, Vector3(1.7, 0.0, -1.0)).problem_with(system).contains("position 4 (Player D)"), "the player named")
	# Rotation order is about neighbours: position 6 may stand right by the server.
	check_eq(SystemPositionEdit.serving_spot(1, 6, SCREEN_6).apply_to(system), "", "position 6 beside position 2")
	check_eq(SystemPositionEdit.reset_serving_spot(1, 2).apply_to(system), "", "position 2 back to its default")
	check_eq(SystemPositionEdit.reset_serving_spot(1, 6).apply_to(system), "", "position 6 too")
	check(system.serving_formation.is_empty(), "nothing left once every spot is back")
	check_eq(system.to_dict(), RoleTemplates.five_one_system().to_dict(), "the same data as the built-in")

func test_the_formation_and_setter_target_are_saved_with_the_system() -> void:
	var system := _screening_system()
	check_eq(SystemPositionEdit.setter_target(Vector3(2.2, 0.0, -0.4)).apply_to(system), "", "setter target moved")
	var data := system.to_dict()
	check_eq(TeamSystem.problem_with(data), "", "a system the career accepts")
	var copy := TeamSystem.from_dict(data)
	check_eq(copy.to_dict(), data, "round-trips")
	check_eq(copy.serving_spot(4, 6), SCREEN_6, "spot kept")
	check(copy.setter_target().is_equal_approx(Vector3(2.2, 0.0, -0.4)), "setter target kept")
	var saved: Variant = bytes_to_var(var_to_bytes(data))
	check_eq(TeamSystem.problem_with(saved), "", "accepted as saved")
	check_eq(TeamSystem.from_dict(saved).serving_spot(4, 2), SCREEN_2, "and the same spots")
	var illegal := data.duplicate(true)
	illegal["serving_formation"].append({"rotation": 2, "position": 3, "spot": [8.9, 0.0]})
	check(TeamSystem.problem_with(illegal).contains("rule 7.4.1"), "an illegal formation refused: %s" % TeamSystem.problem_with(illegal))
	var bad_shape := data.duplicate(true)
	bad_shape["serving_formation"] = [{"rotation": 1, "position": 2}]
	check(TeamSystem.problem_with(bad_shape) != "", "a spot without a spot refused")
	var far_target := data.duplicate(true)
	far_target["setter_target"] = [6.0, 0.0]
	check(TeamSystem.problem_with(far_target).contains("setter target"), "a setter target out of range refused")

func test_an_edited_formation_that_screens_draws_the_warning() -> void:
	var system := RoleTemplates.five_one_system()
	SystemPositionEdit.serving_spot(1, 2, SCREEN_2).apply_to(system)
	SystemPositionEdit.serving_spot(1, 6, SCREEN_6).apply_to(system)
	var warned := _screening_rotations(system)
	check_eq(warned, [1], "rotation 1 warned, the others not")
	check_eq(_screening_rotations(RoleTemplates.five_one_system()), [], "the 5-1 itself not")
	# Spread out, the same two players don't screen.
	SystemPositionEdit.serving_spot(1, 6, Vector3(8.6, 0.0, -0.5)).apply_to(system)
	check_eq(_screening_rotations(system), [], "spread out, no warning")

func test_the_rally_stands_the_serving_team_in_its_formation_and_faults_a_screen() -> void:
	var alpha := _team("Alpha", 31)
	var bravo := _team("Bravo", 131)
	for team: TeamData in [alpha, bravo]:
		_play(team, _screening_system())
	var sim := MatchSimulation.new(alpha, bravo, 31)
	var ctx := sim._create_rally_context()
	var serving := ctx.serving_team_match_data
	var side := ctx.court_side_for(ctx.serving_team)
	check(RoleResolver.team_rotation(serving) > 0, "the serving team's rotation is known")
	var spots := RotationOverlap.serve_positions(serving, side, true)
	check(spots[2].is_equal_approx(SCREEN_2) and spots[6].is_equal_approx(SCREEN_6), "2 and 6 stand where the formation says: %s" % str(spots))
	check(spots[3].is_equal_approx(TeamSystem.default_serving_spot(3)), "the others on their usual spots")
	check(RotationOverlap.team_faults(serving, side, true).is_empty(), "a legal formation, no positional fault")
	# An underarm serve, struck low from where the server stands, is screened.
	var server := serving.get_server()
	var contact := CourtGeometry.to_world(serving.strategy.serve_strategy.server_local(server), side)
	contact.y = ServeAttempt.contact_height_for(server, "underarm")
	var velocity := ServeAttempt.intended_velocity(contact, CourtGeometry.to_world(Vector3(5.0, 0.0, 0.0), -side), 10.5, 0.5, 1.0)
	ctx.ball_position = contact
	var outcome := ServeOutcome.new()
	outcome.success = true
	outcome.metadata["action"] = "serve"
	outcome.metadata["result"] = AttemptResults.SERVE_IN_PLAY
	outcome.metadata["projected_velocity"] = velocity
	outcome.metadata["gravity_scale"] = 1.0
	RallyFaults.check_screening(ctx, outcome)
	check_eq(str(outcome.metadata.get("fault_kind", "")), "screening", "the screen is a serve fault")

func test_underarm_servers_behind_a_screen_fault_in_play() -> void:
	var alpha := _team("Alpha", 32)
	var bravo := _team("Bravo", 132)
	_play(alpha, _screening_system())
	alpha.team_strategy.serving_strategies["serve_types"] = {"underarm": 1.0, "float": 0.0, "jump": 0.0}
	var sim := MatchSimulation.new(alpha, bravo, 32)
	sim.record_detail = false
	var screened := 0
	var alpha_serves := 0
	for _i in range(40):
		if sim.match_over:
			break
		sim._prepare_pending_rally()
		var ctx: RallyState = sim.pending_rally_result["rally_result"]
		if ctx.serving_team == alpha:
			alpha_serves += 1
		for event in ctx.event_log.events:
			if str(event.metadata.get("fault_kind", "")) == "screening":
				screened += 1
				check(ctx.serving_team == alpha, "only the screening team faults")
		sim._commit_pending_rally()
	check(alpha_serves > 0 and screened > 0, "screening faults in play (%d of %d serves)" % [screened, alpha_serves])

func test_the_setter_target_moves_the_setter_window() -> void:
	var team := _team("Alpha", 33)
	var system := RoleTemplates.five_one_system()
	SystemPositionEdit.setter_target(Vector3(2.4, 0.0, -0.6)).apply_to(system)
	_play(team, system)
	var tmd := TeamMatchData.new(team)
	var setter := team.team_strategy.choose_setter(tmd)
	var plain := _team("Bravo", 33)
	var plain_tmd := TeamMatchData.new(plain)
	var window := team.team_strategy.setting_strategy.setter_window_local(tmd, setter)
	var plain_window := plain.team_strategy.setting_strategy.setter_window_local(plain_tmd, plain.team_strategy.choose_setter(plain_tmd))
	check(is_equal_approx(window.x, 2.4), "the setter sets from 2.4 m: %s" % str(window))
	check(is_equal_approx(window.z - plain_window.z, -0.6), "and 0.6 m to the right of the usual window")
	check(CourtGeometry.to_team_relative(team.team_strategy.reception_target_for_side(-1.0), -1.0).is_equal_approx(Vector3(2.4, 0.0, -0.6)), "the team passes there")

func test_the_career_keeps_a_formation_and_refuses_an_illegal_one() -> void:
	var loop := _career()
	var club_id: String = loop.human_clubs[0]
	var data := _screening_system().to_dict()
	data["name"] = "Screen"
	check_eq(loop.submit({"type": "save_system", "club": club_id, "system": data}), "", "saved")
	var entry: Dictionary = loop.human_manager().systems[0]
	check(entry.has("serving_formation"), "kept in the playbook")
	check_eq(loop.submit({"type": "tactics", "club": club_id, "values": {"preferred_system": str(entry["id"])}}), "", "chosen")
	check_eq(loop._club_team(club_id).team_strategy.playing_system().serving_spot(5, 2), SCREEN_2, "the team plays the formation")
	var illegal := data.duplicate(true)
	illegal["serving_formation"] = [{"rotation": 3, "position": 4, "spot": [1.7, -3.0]}]
	var problem := loop.submit({"type": "save_system", "club": club_id, "system": illegal})
	check(problem.contains("rule 7.4.2"), "refused with the reason: %s" % problem)
	check_eq(loop.human_manager().systems.size(), 1, "nothing added")


## The 5-1 with positions 2 and 6 grouped in front of the server in every rotation.
func _screening_system() -> TeamSystem:
	var system := RoleTemplates.five_one_system()
	for rotation in range(1, 7):
		check_eq(SystemPositionEdit.serving_spot(rotation, 2, SCREEN_2).apply_to(system), "", "rotation %d, position 2" % rotation)
		check_eq(SystemPositionEdit.serving_spot(rotation, 6, SCREEN_6).apply_to(system), "", "rotation %d, position 6" % rotation)
	return system

func _screening_rotations(system: TeamSystem) -> Array:
	var rotations := []
	for finding in SystemValidator.validate(system):
		if str(finding["area"]) == "Serve":
			rotations.append(int(finding["rotation"]))
	return rotations

func _play(team: TeamData, system: TeamSystem) -> void:
	team.active_system = system
	team.team_strategy.configure_system(system)

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team

func _career() -> CareerLoop:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	SimulationDirector.new().generate_game_world(world, rng)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [world.leagues_by_nation["VAT"][0].clubs[0].id], 2026, 5)
	return loop
