extends "res://_newhierarchy/tests/framework/TestCase.gd"


## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_full_match_leaves_the_club_team_untouched"]
# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M7: between-rally commands. Substitution and timeout legality, the decision
## point order, set breaks, AI timeouts and the planned double substitution.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]


# --- ledger rules ---

func test_substitution_and_reentry_rules() -> void:
	var data := _match_data(3)
	var ledger := TeamSetLedger.new(1, data.court_players)
	var starter := data.court_players[2]
	var sub := data.bench_players[0]
	var other_sub := data.bench_players[1]
	var liberos: Array[AthleteData] = []

	check_eq(_try(ledger, data, liberos, starter, sub), "", "starter off, substitute on")
	check(_try(ledger, data, liberos, sub, other_sub) != "", "a substitute can only be replaced by their starter")
	check(ledger.validate_substitution(data.court_players, data.bench_players, liberos, data.court_players[0], sub) != "",
		"the substitute is already on court")
	check_eq(_try(ledger, data, liberos, sub, starter), "", "the starter returns for their substitute")
	check_eq(data.court_players[2], starter, "back in the same spot")
	check(_try(ledger, data, liberos, starter, other_sub) != "", "a starter can only leave once per set")
	check(_try(ledger, data, liberos, data.court_players[3], sub) != "", "a substitute can only come on once per set")
	check_eq(ledger.substitutions_used, 2, "two substitutions counted")

func test_six_substitutions_per_set() -> void:
	var data := _match_data(4)
	var ledger := TeamSetLedger.new(1, data.court_players)
	var liberos: Array[AthleteData] = []
	for i in range(3):
		check_eq(_try(ledger, data, liberos, data.court_players[i], data.bench_players[0]), "", "sub %d" % (i + 1))
	# Three swaps so far; bringing the three starters back makes six.
	for i in range(3):
		var substitute := data.court_players[i]
		var starter_key: String = ledger.partner[MatchStatsRecorder.athlete_key(substitute)]
		check_eq(_try(ledger, data, liberos, substitute, data.find_athlete(starter_key)), "", "return %d" % (i + 1))
	check_eq(ledger.substitutions_left(), 0, "all six used")
	check(_try(ledger, data, liberos, data.court_players[4], data.bench_players[0]).contains("no substitutions left"),
		"a seventh is refused")

func test_liberos_are_not_substituted() -> void:
	var data := _match_data(5)
	var ledger := TeamSetLedger.new(1, data.court_players)
	var liberos: Array[AthleteData] = [data.bench_players[0]]
	check(ledger.validate_substitution(data.court_players, data.bench_players, liberos,
		data.court_players[0], data.bench_players[0]).contains("libero"), "libero refused")

func test_two_timeouts_per_set() -> void:
	var ledger := TeamSetLedger.new(1)
	for _i in range(2):
		check_eq(ledger.validate_timeout(), "", "timeout allowed")
		ledger.record_timeout()
	check(ledger.validate_timeout() != "", "third timeout refused")


# --- commands in a match ---

func test_queued_commands_apply_before_the_next_rally() -> void:
	var sim := _sim(11)
	sim.play_point()
	var data := sim.match_data_for_slot("a")
	var outgoing := data.court_players[2]
	var outgoing_slot := RoleResolver.slot_for(data, outgoing)
	var incoming := data.bench_players[0]
	check_eq(sim.submit_command(MatchCommand.substitution("a",
		MatchStatsRecorder.athlete_key(outgoing), MatchStatsRecorder.athlete_key(incoming))), "", "sub accepted")
	check_eq(sim.submit_command(MatchCommand.timeout("a")), "", "timeout accepted")
	check(data.court_players.has(outgoing), "nothing changes until the decision point")

	var point := sim.play_point()
	var applied: Array = point.get("commands_before_rally", [])
	check_eq(applied.size(), 2, "both applied before the rally")
	check(not data.court_players.has(outgoing) and data.court_players.has(incoming), "swapped")
	check_eq(RoleResolver.slot_for(data, incoming), outgoing_slot, "the substitute plays the outgoing slot's role")
	check_eq(incoming.rotation_position, data.court_players.find(incoming) + 1, "rotation position kept in sync")
	var result := sim.build_match_result()
	check_eq(result.team_a.substitutions, 1, "substitution counted in the box score")
	check_eq(result.team_a.timeouts, 1, "timeout counted in the box score")
	check_eq(sim.command_queue.ledger("a").substitutions_used, 1, "ledger")

func test_losing_team_acts_first() -> void:
	var sim := _sim(12)
	_play_points(sim, 3)
	var winner := sim.last_point_winner_slot
	var loser := MatchSimulation.other_slot(winner)
	sim.submit_command(MatchCommand.timeout(winner))
	sim.submit_command(MatchCommand.timeout(loser))
	var applied: Array = sim.play_point().get("commands_before_rally", [])
	# The AI may add a timeout of its own (M7c) when a team is on a run, so check that both
	# submitted timeouts applied rather than an exact count, and that the team that lost
	# the point went first.
	var teams: Array = applied.map(func(command: Dictionary) -> String: return str(command["team"]))
	if check(teams.has(winner) and teams.has(loser), "both timeouts applied: %s" % str(teams)):
		check_eq(applied[0]["team"], loser, "the team that lost the point goes first")

func test_invalid_commands_are_refused() -> void:
	var sim := _sim(13)
	sim.play_point()
	var data := sim.match_data_for_slot("b")
	var six: Array[String] = []
	for athlete in data.court_players:
		six.append(MatchStatsRecorder.athlete_key(athlete))
	check(sim.submit_command(MatchCommand.set_lineup("b", six)).contains("between sets"), "no new lineup mid-set")
	check(sim.submit_command(MatchCommand.tactic_change("b", "team_name", 1.0)) != "", "only whitelisted tactics")
	check(sim.submit_command(MatchCommand.tactic_change("b", "block_commit_tendency", 9.0)) != "", "range checked")
	# A double sub whose second swap is illegal is refused as a whole.
	var bad := MatchCommand.multi_substitution("b") \
		.add_pair(six[0], MatchStatsRecorder.athlete_key(data.bench_players[0])) \
		.add_pair(six[1], MatchStatsRecorder.athlete_key(data.bench_players[0]))
	check(sim.submit_command(bad) != "", "second swap uses a player already on")
	check(sim.submit_command(MatchCommand.libero_change("b", six[0])).contains("libero"), "no liberos designated yet")

## G4.1: the serve editor's weights and the receive editor's priorities are tactic changes
## on the match's own copy; the club's tactics stay as they were.
func test_serve_weights_and_receive_priorities() -> void:
	var team_a := _team("Alpha", 31)
	var team_b := _team("Bravo", 32)
	var sim := MatchSimulation.new(team_a, team_b, 3101)
	sim.record_detail = false
	sim.play_point()
	check(sim.submit_command(MatchCommand.tactic_change("a", "serve_target:target_nowhere", 1.0)) != "", "only known serve weights")
	check(sim.submit_command(MatchCommand.tactic_change("a", "serve_type:jump", 5.0)) != "", "range checked")
	check_eq(sim.submit_command(MatchCommand.tactic_change("a", "serve_type:jump", 0.0)), "", "no jump serves")
	check_eq(sim.submit_command(MatchCommand.tactic_change("a", "serve_target:target_libero", 3.0)), "", "serve at the libero")
	var data := sim.match_data_for_slot("a")
	var receiver := data.court_players[0]
	var key := MatchStatsRecorder.athlete_key(receiver)
	check(sim.submit_command(MatchCommand.tactic_change("a", "receive_priority:nobody", 2.0)) != "", "a receive priority names a player")
	check(sim.submit_command(MatchCommand.tactic_change("a", "receive_priority:" + key, 1.5)) != "", "and is 0, 1 or 2")
	check_eq(sim.submit_command(MatchCommand.tactic_change("a", "receive_priority:" + key, PlayerRoleDefinition.ReceivePriority.PRIMARY)), "",
		"make a player a primary receiver")
	sim.play_point()
	check_eq(data.strategy.serve_strategy.serve_type_weights_for_server(receiver)["jump"], 0.0, "the servers stop jump serving")
	check_eq(data.strategy.serve_strategy.serve_target_weights()["target_libero"], 3.0, "and aim at the libero")
	check(not team_a.team_strategy.serving_strategies.has("serve_types"), "the club's strategy is untouched")
	check_eq(int(RoleResolver.behaviours_for(data, receiver, PlayerRoleException.Phase.RECEIVE).receive_priority),
		PlayerRoleDefinition.ReceivePriority.PRIMARY, "the player receives")
	check(data.get_serve_receive_candidates().has(receiver), "among the receivers")
	while not sim.match_over:
		sim.play_point()
	var types: Array = sim.timeline.of_type("serve").filter(func(event: TimelineEvent) -> bool:
		return event.team == "a" and event.rally > 2).map(func(event: TimelineEvent) -> String:
		return str(event.details.get("serve_type", "")))
	check(not types.is_empty() and not types.has("jump"), "no jump serves after the change: %s" % [types.slice(0, 5)])

func test_full_match_leaves_the_club_team_untouched() -> void:
	var team_a := _team("Alpha", 21)
	var team_b := _team("Bravo", 22)
	team_a.team_strategy.plan_setter_opposite_double_sub = true
	var before := _world_state(team_a)
	var sim := MatchSimulation.new(team_a, team_b, 2101)
	sim.record_detail = false
	sim.play_point()
	check_eq(sim.submit_command(MatchCommand.tactic_change("a", "block_commit_tendency", 1.5)), "", "tactic accepted")
	sim.play_point()
	check(is_equal_approx(sim.match_data_for_slot("a").strategy.block_commit_tendency, 1.5), "applied to the match copy")
	check(is_equal_approx(team_a.team_strategy.block_commit_tendency, 1.0), "the club's strategy is untouched")
	for athlete in sim.match_data_for_slot("a").court_players:
		check(not team_a.match_players.has(athlete), "the match plays with athlete copies")

	var first_servers: Array[TeamData] = [sim.first_server_of_set]
	var set_number := sim.current_set_number()
	while not sim.match_over:
		sim.play_point()
		if sim.current_set_number() != set_number and not sim.match_over:
			set_number = sim.current_set_number()
			sim.play_point()
			first_servers.append(sim.first_server_of_set)

	check(is_equal_approx(team_a.team_strategy.block_commit_tendency, 1.0), "club strategy untouched after the match")
	check_eq(_world_state(team_a), before, "club athletes' roles and rotation spots untouched")
	for i in range(1, mini(first_servers.size(), 4)):
		check(first_servers[i] != first_servers[i - 1], "first serve alternates (set %d)" % (i + 1))

	var double_subs := 0
	for event in sim.match_events():
		if str(event.get("reason", "")).begins_with("planned double sub") and event.get("applied", false):
			double_subs += 1
		if event.get("type") == "substitution":
			check(event.get("applied", false), "AI substitutions are legal: %s" % event.get("rejected_because", ""))
	check(double_subs >= 2, "planned double sub went in and came back (%d)" % double_subs)
	var result := sim.build_match_result()
	check(result.team_a.substitutions <= 6 * result.set_scores.size(), "at most six subs a set")
	check(result.team_a.timeouts + result.team_b.timeouts <= 4 * result.set_scores.size(), "at most two timeouts a team a set")
	check_eq(sim.create_save_data().match_events.size(), sim.match_events().size(), "events saved")

func test_human_lineup_at_set_break() -> void:
	var team_a := _team("Alpha", 31)
	var team_b := _team("Bravo", 32)
	team_b.is_human = true
	var sim := MatchSimulation.new(team_a, team_b, 3101)
	sim.record_detail = false
	while sim.current_set_number() == 1:
		sim.play_point()
	# Between sets: the human picks a new six from the squad, in a new order.
	var data := sim.match_data_for_slot("b")
	var squad: Array[AthleteData] = data.court_players + data.bench_players
	var six: Array[String] = []
	for i in range(squad.size() - 1, -1, -1):
		if six.size() < 6 and not data.is_libero(squad[i]):
			six.append(MatchStatsRecorder.athlete_key(squad[i]))
	check_eq(sim.submit_command(MatchCommand.set_lineup("b", six)), "", "lineup accepted between sets")
	sim.play_point()
	check_eq(sim.command_queue.ledger("b").starters, six, "the new six start set 2")
	var applied := false
	for event in sim.match_events():
		if event.get("type") == "set_lineup" and event.get("team") == "b":
			applied = event.get("applied", false)
	check(applied, "lineup event recorded")
	check(sim.command_queue.ledger("b").timeouts_used == 0, "human team gets no AI timeouts")


# --- AI decisions ---

func test_ai_timeout_on_a_run() -> void:
	var sim := _sim(14)
	sim.play_point()
	var stage := PointBreakStage.new()
	_set_situation(sim, 8, 11, "b", 3)
	check_not_null(stage.decide_timeout(sim, "a"), "run of 3 while trailing")
	check_eq(stage.decide_timeout(sim, "b"), null, "the team on the run doesn't call one")
	_set_situation(sim, 8, 11, "b", 1)
	check_eq(stage.decide_timeout(sim, "a"), null, "no run, no timeout")
	_set_situation(sim, 21, 22, "b", 2)
	check_not_null(stage.decide_timeout(sim, "a"), "late in a close set a shorter run is enough")
	_set_situation(sim, 15, 9, "b", 3)
	check_eq(stage.decide_timeout(sim, "a"), null, "not while well ahead")
	sim.command_queue.ledger("a").timeouts_used = 2
	_set_situation(sim, 8, 11, "b", 3)
	check_eq(stage.decide_timeout(sim, "a"), null, "none left")


# --- helpers ---

## Rotation spots of the club's own athletes, which a match must not write.
func _world_state(team: TeamData) -> Array:
	var state: Array = []
	for athlete in team.match_players:
		state.append(athlete.rotation_position)
	return state

func _try(ledger: TeamSetLedger, data: TeamMatchData, liberos: Array[AthleteData],
		outgoing: AthleteData, incoming: AthleteData) -> String:
	var problem := ledger.validate_substitution(data.court_players, data.bench_players, liberos, outgoing, incoming)
	if problem.is_empty():
		ledger.record_substitution(outgoing, incoming)
		data.substitute(outgoing, incoming)
	return problem

func _set_situation(sim: MatchSimulation, a_points: int, b_points: int, run_slot: String, run: int) -> void:
	sim.score.points[sim.team_a] = a_points
	sim.score.points[sim.team_b] = b_points
	sim.run_slot = run_slot
	sim.run_length = run
	sim.last_point_winner_slot = run_slot

func _play_points(sim: MatchSimulation, count: int) -> void:
	for _i in range(count):
		sim.play_point()

func _match_data(seed_value: int) -> TeamMatchData:
	return TeamMatchData.new(_team("T%d" % seed_value, seed_value))

func _sim(seed_value: int) -> MatchSimulation:
	var background_sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value)
	background_sim.record_detail = false
	return background_sim

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
