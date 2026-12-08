extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N0: every human command is plain data with a logical position, so a match rebuilt
## from its seed and command journal is the same match, rally for rally.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seed_and_journal_rebuild_the_match"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
const RALLIES := 110

func test_every_command_type_round_trips() -> void:
	var double := MatchCommand.multi_substitution("a", "double sub")
	double.add_pair("out-1", "in-1", 3).add_pair("out-2", "in-2")
	var commands: Array[MatchCommand] = [
		MatchCommand.timeout("b", "run of 3"),
		double,
		MatchCommand.tactic_change("a", "block_commit_tendency", 1.25),
		MatchCommand.libero_change("b", "libero-2"),
		MatchCommand.set_lineup("a", ["k1", "k2", "k3", "k4", "k5", "k6"] as Array[String], "set 2"),
		MatchCommand.forced_removal("b", "hurt-1", "injury"),
	]
	var seen := {}
	for command in commands:
		var data := command.to_dict()
		var rebuilt := MatchCommand.from_dict(str_to_var(var_to_str(data)))
		check_not_null(rebuilt, "%s rebuilds" % command.type_name())
		if rebuilt == null:
			continue
		check_eq(rebuilt.to_dict(), data, "%s round-trips" % command.type_name())
		seen[command.type] = true
	check_eq(seen.size(), MatchCommand.Type.size(), "every command type is covered")
	check(MatchCommand.from_dict({"type": "no_such_command"}) == null, "unknown types are refused")

func test_seed_and_journal_rebuild_the_match() -> void:
	var first := _play_with_commands()
	check(first.journal.size() >= 4, "commands were journaled (%d)" % first.journal.size())
	for kind in ["timeout", "substitution", "tactic_change", "libero_change", "forced_removal", "set_lineup"]:
		check(first.applied.has(kind), "a %s was applied" % kind)
	var replayed := _replay(first.journal)
	check_eq(replayed.score, first.score, "same score")
	check_eq(replayed.hash, first.hash, "same rally-by-rally hash")
	check_eq(replayed.journal, first.journal, "the replay journals the same commands")

func _play_with_commands() -> Dictionary:
	var sim := _sim()
	var hashing := _hashing()
	for _i in range(RALLIES):
		if sim.match_over:
			break
		_submit_planned(sim)
		hashing.update(var_to_bytes(_record(sim.play_point())))
	return _summary(sim, hashing)

func _replay(journal: Array) -> Dictionary:
	var sim := _sim()
	var hashing := _hashing()
	for _i in range(RALLIES):
		if sim.match_over:
			break
		sim.submit_journal_for_next_rally(journal)
		hashing.update(var_to_bytes(_record(sim.play_point())))
	return _summary(sim, hashing)

## A human manager on team "a": a timeout, a substitution, a tactic change, a libero
## change and a removal at fixed points, and a lineup for set 2.
func _submit_planned(sim: MatchSimulation) -> void:
	var data := sim.team_a_match_data
	var next := sim.rally_number + 1
	match next:
		6:
			sim.submit_command(MatchCommand.timeout("a", "planned"))
		12:
			var outgoing := data.court_players[2]
			for candidate in data.bench_players:
				if not data.is_libero(candidate) and candidate != data.libero_replaced:
					sim.submit_command(MatchCommand.substitution("a", MatchStatsRecorder.athlete_key(outgoing),
						MatchStatsRecorder.athlete_key(candidate)))
					break
		18:
			sim.submit_command(MatchCommand.tactic_change("a", "prefer_middle_sets", 1.8))
		24:
			for other in data.liberos:
				if other != data.acting_libero:
					sim.submit_command(MatchCommand.libero_change("a", MatchStatsRecorder.athlete_key(other)))
		30:
			sim.submit_command(MatchCommand.forced_removal("a", MatchStatsRecorder.athlete_key(data.court_players[4]), "illness"))
	if sim.command_queue.at_set_break or sim._set_break_pending:
		if sim.current_set_number() == 2 and not data.court_players.is_empty():
			var six: Array[String] = []
			for athlete in TeamMatchData.rotated(data.court_players, 1):
				# The libero leaves at the set break; their replaced player is in the six.
				var starter: AthleteData = data.libero_replaced if athlete == data.libero_on_court else athlete
				six.append(MatchStatsRecorder.athlete_key(starter))
			sim.submit_command(MatchCommand.set_lineup("a", six, "rotate one on"))

func _sim() -> MatchSimulation:
	var rules := RulesProfile.fivb_senior_event(RulesProfile.Gender.MEN)
	var team_a := _team("Alpha", 41)
	team_a.is_human = true
	var sim := MatchSimulation.new(team_a, _team("Bravo", 141), 41, null, rules)
	sim.team_a_initial_side = -1.0
	# Background mode (about 3x faster): the timeline still records every touch, result,
	# point and command, and its hash goes into the summary.
	sim.record_detail = false
	return sim

func _hashing() -> HashingContext:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	return hashing

func _record(point: Dictionary) -> Dictionary:
	var event: Dictionary = point.get("score_event", {}).duplicate()
	if event.get("winner") is TeamData:
		event["winner"] = event["winner"].team_name
	return {
		"rally": point.get("rally_number", 0),
		"winner": point.get("point_winner_name", ""),
		"score_event": event,
		"replay": point.get("replay", {}),
	}

func _summary(sim: MatchSimulation, hashing: HashingContext) -> Dictionary:
	return {
		"score": var_to_str(sim.score.serialise()),
		"hash": hashing.finish().hex_encode() + sim.timeline.content_hash(),
		"journal": sim.command_journal.duplicate(true),
		"applied": _applied_types(sim),
	}

func _applied_types(sim: MatchSimulation) -> Dictionary:
	var kinds := {}
	for event in sim.match_events():
		if event.get("team", "") == "a" and event.get("applied", false):
			kinds[str(event.get("type", ""))] = true
	return kinds

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, 14)
	return team
