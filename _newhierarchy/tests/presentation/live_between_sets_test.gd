extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R6.2: between sets the live screen's Lineup panel takes the next set's six and rotation
## (SET_LINEUP) and the libero swap; the Substitutions panel calls a double substitution in
## one MatchCommand. Both are refused with the command queue's reasons when illegal.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_the_next_sets_six_and_rotation_from_the_lineup_panel() -> void:
	var view := _view(21)
	var panel := view.lineup
	# A second designated libero (the fixture squad has one), for the libero choice.
	var match_data := view.sim.match_data_for_slot("a")
	if match_data.liberos.size() < 2:
		match_data.liberos.append(match_data.bench_players[match_data.bench_players.size() - 1])
	view.open_panel("Lineup")
	view.next_rally()
	check_false(panel._next_set.visible, "no next-set editor during a set")
	check_eq(view._send(MatchCommand.set_lineup("a", panel.next_six()).to_dict(), "ok"),
		"a new lineup can only be given between sets", "and a lineup sent mid-set is refused with the reason")
	view.auto.button_pressed = true
	_play_to_set_break(view)
	check_false(view.auto.button_pressed, "Auto pauses when a set ends")
	check_false(view._status.text.contains("Set 1 over"), "not told before the set's last rally has been watched (U4)")
	check_eq(view.stage, LiveMatchView.Stage.LIVE, "still live while it plays")
	view.skip_to_decision()
	check_eq(view.stage, LiveMatchView.Stage.SET_BREAK, "the set break once it has been watched")
	check(view._status.text.contains("Set 1 over"), "and says so")
	check_eq(view._next.text, "Start set 2", "the primary action starts the next set")
	check(panel._next_set.visible, "the editor shows between sets")
	var data := view.sim.match_data_for_slot("a")
	var last_six: Array[String] = []
	for athlete in view.sim.set_start_six("a"):
		last_six.append(MatchStatsRecorder.athlete_key(athlete))
	check_eq(panel.next_six(), last_six, "filled with the six that started the last set")
	# Rotated one spot on, with a bench player in for the new P3.
	panel.rotate_next_six(1)
	var wanted := panel.next_six()
	check_eq(wanted[0], last_six[1], "rotating on brings P2 to P1")
	var bench_player: AthleteData = null
	for athlete in data.bench_players:
		if not data.is_libero(athlete) and data.is_available(athlete):
			bench_player = athlete
			break
	wanted[2] = MatchStatsRecorder.athlete_key(bench_player)
	panel.choose_next_six(wanted)
	check_eq(panel.next_six_problem(), "", "a legal six")
	# The second designated libero, if any, acts from the next set.
	var new_libero: AthleteData = null
	for athlete in data.liberos:
		if athlete != data.acting_libero:
			new_libero = athlete
	check(new_libero != null, "a second libero to choose")
	panel.swap_libero()
	panel.use_next_six()
	check(panel._next_verdict.text.begins_with("Called"), "the panel shows the six as called")
	panel.refresh()
	check_eq(panel.next_six(), wanted, "and a refresh keeps the picks")
	view.next_rally()
	var started: Array[String] = []
	for athlete in view.sim.set_start_six("a"):
		started.append(MatchStatsRecorder.athlete_key(athlete))
	check_eq(started, wanted, "set 2 starts with that six in that rotation")
	check(view.sim.command_queue.events.any(func(e: Dictionary) -> bool:
		return e.get("type") == "set_lineup" and e.get("team") == "a" and e.get("applied", false)), "applied as a SET_LINEUP")
	check_eq(data.acting_libero, new_libero, "with the libero chosen")
	check_false(panel._next_set.visible, "the editor goes once the set starts")
	view.free()

func test_an_illegal_six_is_refused_with_the_reason() -> void:
	var view := _view(22)
	var panel := view.lineup
	view.next_rally()
	_play_to_set_break(view)
	var six := panel.next_six()
	six[1] = six[0]
	panel.choose_next_six(six)
	check(panel.next_six_problem().contains("listed twice"), "a player twice is refused")
	check(panel._use_lineup.disabled, "so the six can't be called")
	check(panel._next_verdict.text.contains("listed twice"), "and the panel says why")
	var data := view.sim.match_data_for_slot("a")
	if not data.liberos.is_empty():
		six = view.lineup.next_six()
		six[1] = MatchStatsRecorder.athlete_key(data.liberos[0])
		check_eq(view._send(MatchCommand.set_lineup("a", six).to_dict(), "ok"), "a libero can't be in the starting six",
			"a libero in the six is refused by the screen's call")
	view.free()

func test_a_double_substitution_in_one_call() -> void:
	var view := _view(23)
	view.next_rally()
	var data := view.sim.match_data_for_slot("a")
	var panel := view.substitutions
	view.open_panel("Substitutions")
	var pairs := _two_pairs(panel, data)
	check_eq(pairs.size(), 2, "two legal pairs")
	var out_slots := [int(data.role_slots[data.find_athlete(pairs[0][0])]), int(data.role_slots[data.find_athlete(pairs[1][0])])]
	panel.choose_outgoing(pairs[0][0])
	panel.choose_incoming(pairs[0][1])
	panel.hold_pair()
	check_eq(panel.held.size(), 1, "the first pair is held")
	check(panel.can_come_off(data.find_athlete(pairs[0][0])) != "", "its player can't be picked to come off again")
	panel.choose_outgoing(pairs[1][0])
	for card in panel._bench.get_children():
		if str(card.get_meta("athlete_key")) == pairs[0][1]:
			check((card as Button).disabled, "the player already coming on can't come on again")
			check(card.tooltip_text.contains("already coming on"), "and says why")
	check(panel.swap_roles.visible, "two pairs offer the role swap")
	panel.choose_incoming(pairs[1][1])
	panel.swap_roles.button_pressed = true
	check_false(panel._substitute.disabled, "both pairs may be called")
	panel.substitute()
	var subs := view.sim.command_queue.pending.filter(func(c: MatchCommand) -> bool: return c.type == MatchCommand.Type.SUBSTITUTION)
	check_eq(subs.size(), 1, "one call")
	check_eq((subs[0] as MatchCommand).players_out.size(), 2, "with both pairs")
	var round_trip := MatchCommand.from_dict(subs[0].to_dict())
	check_eq(round_trip.to_dict(), subs[0].to_dict(), "which round-trips as plain data")
	check(panel.held.is_empty(), "the panel is cleared")
	view.next_rally()
	for pair in pairs:
		check(data.court_players.has(data.find_athlete(pair[1])), "%s is on court" % pair[1])
	check_eq(view.sim.command_queue.ledger("a").substitutions_used, 2, "two substitutions used")
	check_eq(int(data.role_slots[data.find_athlete(pairs[0][1])]), out_slots[1], "the first comes on in the second's role")
	check_eq(int(data.role_slots[data.find_athlete(pairs[1][1])]), out_slots[0], "and the second in the first's")
	view.free()

func test_a_double_substitution_past_the_limit_is_refused() -> void:
	var view := _view(24)
	view.next_rally()
	var data := view.sim.match_data_for_slot("a")
	var panel := view.substitutions
	var pairs := _two_pairs(panel, data)
	# Use up all but one of the set's substitutions.
	var ledger: TeamSetLedger = view.sim.command_queue.ledger("a")
	ledger.substitutions_used = view.sim.rules.substitutions_per_set - 1
	panel.choose_outgoing(pairs[0][0])
	panel.choose_incoming(pairs[0][1])
	panel.hold_pair()
	check(panel.legality(pairs[1][0], pairs[1][1]).contains("no substitutions left"),
		"the second pair is refused: the first uses the last substitution")
	var command := MatchCommand.multi_substitution("a").add_pair(pairs[0][0], pairs[0][1]).add_pair(pairs[1][0], pairs[1][1])
	check(view._send(command.to_dict(), "ok").contains("no substitutions left"), "and the screen's call says why")
	view.free()

## Opening the editor at every set break and holding a pair without calling it leaves the
## match as it plays unwatched.
func test_looking_between_sets_never_changes_the_match() -> void:
	var watched := _view(25)
	var plain := _sim(25)
	plain.match_data_for_slot("a").team.is_human = true
	while not plain.match_over:
		plain.play_point()
	while not watched.sim.match_over:
		watched.open_panel("Lineup")
		watched.lineup.rotate_next_six(1)
		watched.open_panel("Substitutions")
		var data := watched.sim.match_data_for_slot("a")
		if watched.substitutions.held.is_empty():
			var pairs := _two_pairs(watched.substitutions, data)
			if not pairs.is_empty():
				watched.substitutions.choose_outgoing(pairs[0][0])
				watched.substitutions.choose_incoming(pairs[0][1])
				watched.substitutions.hold_pair()
		watched.next_rally()
	check_eq(watched.sim.rally_number, plain.rally_number, "the same number of rallies")
	check_eq(watched.sim.score.previous_set_scores.map(func(s: Dictionary) -> Array: return s.values()),
		plain.score.previous_set_scores.map(func(s: Dictionary) -> Array: return s.values()), "and the same sets")
	watched.free()

func _play_to_set_break(view: LiveMatchView) -> void:
	while not view.sim.match_over and not view.sim.command_queue.at_set_break:
		view.next_rally()
	check(view.sim.command_queue.at_set_break and not view.sim.match_over, "a set break reached")

## Two pairs that are legal together, as [out_key, in_key] (empty if none).
func _two_pairs(panel: LiveSubstitutionPanel, data: TeamMatchData) -> Array:
	var pairs: Array = []
	var used := {}
	for athlete in data.court_players:
		if data.is_libero(athlete):
			continue
		var out_key := MatchStatsRecorder.athlete_key(athlete)
		for other in data.bench_players:
			var in_key := MatchStatsRecorder.athlete_key(other)
			if data.is_libero(other) or used.has(in_key):
				continue
			var command := MatchCommand.multi_substitution("a")
			for pair in pairs:
				command.add_pair(pair[0], pair[1])
			command.add_pair(out_key, in_key)
			if panel.sim.command_queue.validate(panel.sim, command) == "":
				pairs.append([out_key, in_key])
				used[in_key] = true
				break
		if pairs.size() == 2:
			return pairs
	return []

func _view(seed_value: int) -> LiveMatchView:
	var view := LiveMatchView.new()
	var sim := _sim(seed_value)
	# The manager's own calls, with no AI set review or point-break calls on top.
	sim.match_data_for_slot("a").team.is_human = true
	view.watch(sim, "a")
	return view

func _sim(seed_value: int) -> MatchSimulation:
	var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value, null,
		MatchFixtures.short_rules())
	sim.record_detail = false
	return sim

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
