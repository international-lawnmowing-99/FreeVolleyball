extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M6: libero designation and replacement, the libero's front-zone set, back-row attacks
## and positional faults (overlap at the serve).

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_libero_replaces_the_back_row_middle_and_leaves_before_the_front_row"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

## Puts every receiver of the team at the same spot as position 6's anchor, so position
## 5 ends up right of 6 and in front of 4's column: an overlap at every serve.
class OverlappingStrategy extends TeamStrategy:
	func phase_local_target(athlete: AthleteData, team_match_data: TeamMatchData, phase: String,
			highlighted_player: AthleteData = null, _has_ball_control: bool = false) -> Vector3:
		var base := super(athlete, team_match_data, phase, highlighted_player, _has_ball_control)
		if phase == "receive" and int(athlete.rotation_position) == 5:
			return Vector3(1.0, 0.0, -4.0)
		return base


# --- designation ---

func test_one_libero_from_twelve_and_two_from_fourteen() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 3), _team("Bravo", 103), 3)
	var data := sim.team_a_match_data
	check_eq(data.liberos.size(), 1, "one libero from twelve")
	check(data.bench_players.has(data.liberos[0]), "the libero starts on the bench")
	check_eq(data.acting_libero, data.liberos[0], "and is the acting libero")

	var rules := RulesProfile.fivb_senior_event(RulesProfile.Gender.MEN)
	var big := MatchSimulation.new(_team("Alpha", 4, 14), _team("Bravo", 104, 14), 4, null, rules)
	check_eq(big.team_a_match_data.liberos.size(), 2, "two liberos are mandatory with fourteen")
	check_eq(LiberoReplacement.libero_count(12, RulesProfile.new()), 1, "twelve: one")
	check_eq(LiberoReplacement.libero_count(6, RulesProfile.new()), 0, "six: none")

# --- replacement ---

func test_libero_replaces_the_back_row_middle_and_leaves_before_the_front_row() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 5), _team("Bravo", 105), 5)
	var seen_on := 0
	for _i in range(120):
		if sim.match_over:
			break
		sim._prepare_pending_rally()
		var ctx: RallyState = sim.pending_rally_result["rally_result"]
		for data in [sim.team_a_match_data, sim.team_b_match_data]:
			var libero: AthleteData = data.libero_on_court
			if libero == null:
				continue
			seen_on += 1
			var position: int = data.court_players.find(libero) + 1
			check(not CourtCoordinateSystem.is_front_court(position), "libero never in the front row (P%d)" % position)
			var serving: bool = data == ctx.serving_team_match_data
			check(not (serving and position == 1), "libero never serves")
			check_eq(RoleResolver.system_for(data).role_for_slot(data.libero_replaced_slot).id, RoleTemplates.MIDDLE_ID,
				"replaces a middle")
			check(data.bench_players.has(data.libero_replaced), "the replaced middle waits on the bench")
			var behaviours := RoleResolver.behaviours_for(data, libero)
			check_false(bool(behaviours["may_block"]), "the libero doesn't block")
			check_false(bool(behaviours["may_attack_above_net"]), "nor attack above the net")
		sim._commit_pending_rally()
	check(seen_on > 50, "the libero plays most rallies (%d)" % seen_on)

func test_a_completed_rally_separates_two_replacements() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 6), _team("Bravo", 106), 6)
	var data := sim.team_a_match_data
	while LiberoReplacement.replacement_target(data, false) == null:
		data.rotate_on_sideout()
	var events := LiberoReplacement.before_rally(data, false, 10)
	check_eq(events.size(), 1, "the libero comes on")
	check_eq(events[0]["direction"], "in", "in")
	# Force the libero off by rotating them into the front row.
	while not CourtCoordinateSystem.is_front_court(data.court_players.find(data.libero_on_court) + 1):
		data.rotate_on_sideout()
	events = LiberoReplacement.before_rally(data, false, 11)
	check_eq(events.size(), 1, "forced off in the front row, with no new entry before the next rally")
	check_eq(events[0]["direction"], "out", "out")

func test_the_replaced_player_only_returns_for_the_libero() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 7), _team("Bravo", 107), 7)
	sim.play_point()
	var data := sim.team_a_match_data
	if data.libero_on_court == null:
		while LiberoReplacement.replacement_target(data, false) == null:
			data.rotate_on_sideout()
		LiberoReplacement.before_rally(data, false, sim.rally_number + 1)
	check_not_null(data.libero_on_court, "the libero is on")
	var replaced := data.libero_replaced
	var outgoing: AthleteData = null
	for athlete in data.court_players:
		if athlete != data.libero_on_court:
			outgoing = athlete
			break
	var command := MatchCommand.substitution("a", MatchStatsRecorder.athlete_key(outgoing), MatchStatsRecorder.athlete_key(replaced))
	check(sim.submit_command(command).contains("libero"), "refused while the libero holds their spot")

func test_libero_change_swaps_the_libero_on_court() -> void:
	var rules := RulesProfile.fivb_senior_event(RulesProfile.Gender.MEN)
	var sim := MatchSimulation.new(_team("Alpha", 8, 14), _team("Bravo", 108, 14), 8, null, rules)
	var data := sim.team_a_match_data
	var target := LiberoReplacement.replacement_target(data, false)
	while target == null:
		data.rotate_on_sideout()
		target = LiberoReplacement.replacement_target(data, false)
	LiberoReplacement.before_rally(data, false, 1)
	var first := data.libero_on_court
	var second: AthleteData = data.liberos[1] if data.liberos[0] == first else data.liberos[0]
	var index := data.court_players.find(first)
	LiberoReplacement.change_acting(data, second)
	check_eq(data.court_players[index], second, "the other libero takes the spot")
	check(data.bench_players.has(first), "the first goes to the bench")
	check_eq(data.acting_libero, second, "and the second is acting")

func test_set_break_takes_the_libero_off() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 9), _team("Bravo", 109), 9)
	sim.play_set()
	sim.play_point()
	for data in [sim.team_a_match_data, sim.team_b_match_data]:
		check_eq(data.squad_size(), 12, "nobody lost between sets")
		for athlete in data.court_players:
			if athlete == data.libero_on_court:
				continue
			check(RoleResolver.slot_for(data, athlete) >= 0, "every non-libero holds a system slot")

# --- rules in the rally ---

func test_a_front_zone_libero_sets_with_the_forearms() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 10), _team("Bravo", 110), 10)
	var ctx := sim._create_rally_context()
	var libero: AthleteData = ctx.team_with_ball_match_data.liberos[0]
	var side := ctx.court_side_for(ctx.team_with_ball)
	check_eq(SetAttempt.technique_for(ctx, libero, CourtGeometry.to_world(Vector3(2.0, 2.5, 0.0), side)), "forearm",
		"in front of the attack line")
	check_eq(SetAttempt.technique_for(ctx, libero, CourtGeometry.to_world(Vector3(5.0, 2.5, 0.0), side)), "overhand",
		"behind it")
	check_eq(SetAttempt.technique_for(ctx, ctx.team_with_ball_match_data.court_players[0],
		CourtGeometry.to_world(Vector3(2.0, 2.5, 0.0), side)), "overhand", "anyone else sets overhand")

func test_attack_faults_from_the_front_zone() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 11), _team("Bravo", 111), 11)
	var engine := sim.rally_engine
	var ctx := sim._create_rally_context()
	var side := ctx.court_side_for(ctx.team_with_ball)
	var back_row: AthleteData = ctx.team_with_ball_match_data.court_players[0]  # position 1
	ctx.chosen_set_option = {
		"contact_position": CourtGeometry.to_world(Vector3(1.0, 3.2, 0.0), side),
		"horizontal_share": SpikeJump.BACK_HORIZONTAL_SHARE,
	}
	check(RallyFaults.attack_rule_fault(engine, ctx, back_row), "a back-row hit from the front zone is a fault")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq([fault.metadata["result"], fault.metadata["rule"]], [AttemptResults.FAULT_BACK_ROW_ATTACK, "13.3.3"], "recorded")
	check_eq(ctx.point_winner, ctx.team_without_ball, "point to the opponents")

	ctx = sim._create_rally_context()
	ctx.chosen_set_option = {
		"contact_position": CourtGeometry.to_world(Vector3(SpikeJump.ideal_contact_distance(back_row, true), 3.2, 0.0), side),
		"horizontal_share": SpikeJump.BACK_HORIZONTAL_SHARE,
	}
	check_false(RallyFaults.attack_rule_fault(engine, ctx, back_row), "a legal back-row attack")

	ctx = sim._create_rally_context()
	ctx.chosen_set_option = {
		"contact_position": CourtGeometry.to_world(Vector3(1.0, 3.2, 0.0), side),
		"libero_front_zone_overhand_set": true,
	}
	check(RallyFaults.attack_rule_fault(engine, ctx, ctx.team_with_ball_match_data.court_players[2]),
		"an attack above the net off a libero's front-zone finger set is a fault")
	check_eq(ctx.event_log.events.back().metadata["rule"], "19.3.1.4", "rule recorded")

# --- overlap ---

func test_overlap_rules() -> void:
	var anchors := CourtCoordinateSystem.ROTATION_ANCHORS.duplicate()
	check(RotationOverlap.faults(anchors).is_empty(), "the rotation anchors are legal")
	var swapped := anchors.duplicate()
	swapped[5] = Vector3(2.0, 0.0, 3.0)  # 5 in front of 4
	var faults := RotationOverlap.faults(swapped)
	check_eq(faults.size(), 1, "one fault")
	check_eq([faults[0]["kind"], faults[0]["positions"]], ["front_back", [4, 5]], "5 in front of 4")
	var crossed := anchors.duplicate()
	crossed[6] = Vector3(8.0, 0.0, -3.5)  # 6 right of 1
	check_eq(RotationOverlap.faults(crossed)[0]["positions"], [6, 1], "6 right of 1")
	check(RotationOverlap.faults(crossed, 1).is_empty(), "but position 1 is the exempt server")

func test_an_overlapping_receive_formation_loses_the_point() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 12), _team("Bravo", 112), 12)
	var ctx := sim._create_rally_context()
	var receivers := ctx.receiving_team_match_data
	var overlapping := OverlappingStrategy.new(receivers.team)
	overlapping.configure_system(receivers.team.active_system)
	receivers.strategy = overlapping
	var result := sim.rally_engine.resolve(ctx)
	check_eq(result.point_winner, ctx.serving_team, "the servers win the point")
	var fault: AttemptOutcome = result.event_log.events[0]
	check_eq([fault.metadata["action"], fault.metadata["result"]], ["fault", AttemptResults.FAULT_POSITIONAL], "positional fault")
	check_eq(result.event_log.events.size(), 1, "no serve was played")

func test_built_in_systems_have_no_overlap() -> void:
	for system in [RoleTemplates.five_one_system(), RoleTemplates.six_two_system(), RoleTemplates.four_two_system()]:
		for finding in RoleLineupValidator.validate(system):
			check(not str(finding["message"]).contains("overlap"), "%s: %s" % [system.display_name, finding["message"]])


func _team(team_name: String, seed_value: int, count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, count)
	return team
