extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R6.1: the live screen's lineup, substitution and tactics panels. They only read the
## match and hand serialisable MatchCommands to the screen, which passes them on between
## rallies; looking at them never changes how the match plays.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_the_lineup_panel_shows_the_rotation_and_the_bench() -> void:
	var view := _view(11)
	view.next_rally()
	var data := view.sim.match_data_for_slot("a")
	view.open_panel("Lineup")
	check(view.panels.visible, "the panels show while coaching")
	check_false(view.player.match_log.visible, "the match log makes room for them")
	var cards := view.lineup._court.get_children()
	check_eq(cards.size(), 6, "six spots on court")
	for i in range(6):
		var position: int = LiveLineupPanel.COURT_LAYOUT[i]
		check_eq(str(cards[i].get_meta("athlete_key", "")), MatchStatsRecorder.athlete_key(data.court_players[position - 1]),
			"P%d is in its spot" % position)
		check((cards[i] as PlayerCard).summary().begins_with("P%d" % position), "and labelled with it")
	check_eq(LiveLineupPanel.COURT_LAYOUT.slice(0, 3), [4, 3, 2], "the front row at the net")
	var bench := data.bench_players.filter(func(a: AthleteData) -> bool: return not data.is_libero(a))
	check_eq(view.lineup._bench.get_child_count(), bench.size(), "every bench player but the liberos")
	check(view.lineup._header.text.contains(RoleResolver.system_for(data).display_name), "the system played")
	view.free()

func test_a_substitution_from_the_panel_with_its_legality() -> void:
	var view := _view(12)
	view.next_rally()
	var data := view.sim.match_data_for_slot("a")
	var panel := view.substitutions
	view.open_panel("Substitutions")
	check(panel._left.text.begins_with("6 substitutions left"), "the substitutions left")
	var outgoing: AthleteData = null
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			outgoing = athlete
			break
	var out_key := MatchStatsRecorder.athlete_key(outgoing)
	panel.choose_outgoing(out_key)
	var legal: Array[String] = []
	for card in panel._bench.get_children():
		var in_key := str(card.get_meta("athlete_key"))
		var verdict := view.sim.command_queue.validate(view.sim, MatchCommand.substitution("a", out_key, in_key))
		check_eq((card as Button).disabled, verdict != "", "a card is choosable exactly when the match allows it")
		# U2 (§8.11): legality is a badge and a word, not only a colour.
		check_eq((card as PlayerCard).legality, PlayerCard.Legality.CAN if verdict == "" else PlayerCard.Legality.CANNOT, "the card says whether")
		check(verdict == "" or (card as PlayerCard).summary().contains(verdict), "and why not")
		if verdict == "":
			legal.append(in_key)
	check(not legal.is_empty(), "someone may come on")
	panel.choose_incoming(legal[0])
	panel.substitute()
	check(view.sim.command_queue.pending.any(func(c: MatchCommand) -> bool: return c.type == MatchCommand.Type.SUBSTITUTION),
		"called for the next rally")
	check(panel._pending.text.contains("Called for the next rally"), "and shown as called")
	check(panel.can_come_off(outgoing) != "", "the player called off can't be called off again")
	view.next_rally()
	var incoming := data.find_athlete(legal[0])
	check(data.court_players.has(incoming), "the substitute is on court")
	check(panel._left.text.begins_with("5 substitutions left"), "one substitution used")
	# Only the starter may replace the substitute (FIVB 15.6): the others show the reason.
	panel.choose_outgoing(legal[0])
	for card in panel._bench.get_children():
		var in_key := str(card.get_meta("athlete_key"))
		check_eq((card as Button).disabled, in_key != out_key, "only %s may come back for them" % outgoing.last_name)
	check(panel._verdict.text.contains("Not allowed"), "the refusals are listed with their reasons")
	view.free()

func test_tactics_from_the_panel() -> void:
	var view := _view(13)
	view.next_rally()
	var data := view.sim.match_data_for_slot("a")
	var panel := view.tactics
	view.open_panel("Tactics")
	check(panel._system.text.contains(RoleResolver.system_for(data).display_name), "the system played")
	check_eq(panel.sliders.size(), MatchCommand.TACTIC_RANGES.size() + 13, "every in-match tactic and serve weight has a slider")
	for key in panel.sliders:
		check(MatchCommand.tactic_range(key) != null, "%s is one the match takes" % key)
	panel.set_slider("block_commit_tendency", 1.5)
	panel.set_slider("serve_type:jump", 0.0)
	var receiver: AthleteData = data.court_players[1]
	var receiver_key := MatchStatsRecorder.athlete_key(receiver)
	var choice: OptionButton = panel.receive_choices[receiver_key]
	var wanted := PlayerRoleDefinition.ReceivePriority.NONE if choice.selected != PlayerRoleDefinition.ReceivePriority.NONE \
		else PlayerRoleDefinition.ReceivePriority.PRIMARY
	choice.select(wanted)
	panel.apply_page("Block")
	panel.apply_page("Serve")
	panel.apply_page("Receive")
	var pending := view.sim.command_queue.pending.filter(func(c: MatchCommand) -> bool: return c.type == MatchCommand.Type.TACTIC_CHANGE)
	check_eq(pending.size(), 3, "one call per setting moved")
	check(is_equal_approx(panel.current_value("block_commit_tendency"), 1.5), "the panel shows the call before it is applied")
	panel.apply_page("Block")
	check_eq(view.sim.command_queue.pending.size(), 3, "applying again calls nothing new")
	view.next_rally()
	check(is_equal_approx(data.strategy.block_commit_tendency, 1.5), "the block tactic plays from the next rally")
	check(is_equal_approx(LiveTacticsPanel.tactic_value(data.strategy, "serve_type:jump"), 0.0), "so does the serve weight")
	check_eq(int(data.receive_priorities.get(receiver_key, -1)), wanted, "and the receive priority")
	check_eq((panel.receive_choices[receiver_key] as OptionButton).selected, wanted, "which the panel now reads back")
	view.free()

func test_watching_neutral_has_no_panels() -> void:
	var sim := _sim(14)
	var view := LiveMatchView.new()
	view.watch(sim, "")
	check_false(view.panels.visible, "no panels when only watching")
	check_false(view.player.match_log.visible, "the match log is a developer view (U4)")
	view.free()

## Looking at every panel between rallies leaves the match exactly as it plays unwatched.
func test_the_panels_never_change_the_match() -> void:
	var watched := _view(15)
	var plain := _sim(15)
	while not plain.match_over:
		plain.play_point()
	var pages := ["Lineup", "Substitutions", "Tactics"]
	var turn := 0
	while not watched.sim.match_over:
		watched.open_panel(pages[turn % 3])
		if turn % 3 == 1:
			var data := watched.sim.match_data_for_slot("a")
			for athlete in data.court_players:
				watched.substitutions.can_come_off(athlete)
			watched.substitutions.choose_outgoing(MatchStatsRecorder.athlete_key(data.court_players[0]))
		watched.next_rally()
		turn += 1
	check_eq(watched.sim.rally_number, plain.rally_number, "the same number of rallies")
	check_eq(watched.sim.score.previous_set_scores.map(func(s: Dictionary) -> Array: return s.values()),
		plain.score.previous_set_scores.map(func(s: Dictionary) -> Array: return s.values()), "and the same sets")
	watched.free()

func _view(seed_value: int) -> LiveMatchView:
	var view := LiveMatchView.new()
	view.watch(_sim(seed_value), "a")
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
