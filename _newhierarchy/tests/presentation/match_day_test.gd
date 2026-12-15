extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U4 (docs/ui-design.md §6.11, §8.8): the match day's frame. One score source (the scorebug
## and the ticker show the moment played back, never the sim's state ahead), a ticker in
## plain words, debug detail only under the setting, the four stages, the decision rail lit
## only between rallies, queued calls as chips, the keys, the pulse and reduced motion.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_the_score_has_one_source() -> void:
	var view := _view(41)
	for _i in range(3):
		view.next_rally()
		view.skip_to_decision()
	var seen: Array = view.scorebug.state["points"]
	var line := view.ticker.text
	check_eq(seen, [view.sim.points_for_slot("a"), view.sim.points_for_slot("b")], "between rallies the scorebug has the score")
	view.next_rally()
	check_eq(view.scorebug.state["points"], seen, "while the next rally plays it still shows the moment played back, not the sim's")
	check(view.ticker.text == line or view.ticker.text.contains("serves"), "and the ticker hasn't told the point (%s)" % view.ticker.text)
	view.skip_to_decision()
	check_eq(view.scorebug.state["points"], [view.sim.points_for_slot("a"), view.sim.points_for_slot("b")], "and catches up once watched")
	check(view.ticker.text.begins_with("Point"), "the ticker tells the point (%s)" % view.ticker.text)
	check_eq(view.scorebug.state["timeouts_left"], [2, 2], "timeouts left as pips")
	view.free()

func test_the_ticker_speaks_plainly() -> void:
	var sim := _sim(42)
	sim.record_detail = true
	while not sim.match_over:
		sim.play_point()
	var match_log := MatchLog.new(sim.timeline)
	var number := RegEx.create_from_string("\\d+\\.\\d")
	var lines := 0
	for i in range(sim.timeline.events.size()):
		var line := match_log.ticker_line(i)
		if line == "":
			continue
		lines += 1
		if number.search(line) != null or line.contains("=") or line.contains("_") or line.contains("(x") or line.contains(" m "):
			fail("an engine detail in the ticker: %s" % line)
			break
	check(lines > 100, "a line for most events (%d)" % lines)

func test_debug_detail_only_under_the_setting() -> void:
	var view := _view(43)
	view.next_rally()
	view.skip_to_decision()
	check_false(view.player.event_label.visible, "the engine's event line is hidden")
	check_false(view.player.header_label.visible, "no second score above the court")
	check_false(view.player.controls_row.visible, "no seek controls on the live screen")
	check_false(view.player.match_log.visible, "nor the match log")
	UiKit.show_debug = true
	view.show_panels(true)
	check(view.player.event_label.visible and view.player.event_label.get_parent() == view.player.court, "an overlay on the court under Show debug info")
	UiKit.show_debug = false
	view.show_panels(true)
	view.free()

func test_the_four_stages() -> void:
	var view := _view(44)
	check_eq(view.stage, LiveMatchView.Stage.PRE_MATCH, "pre-match before the first rally")
	check_eq(view._next.text, "Start the match", "its primary action")
	check_false(view.player.visible, "the report, not the court")
	check(view._pre.get_child_count() > 2, "both sixes and the plan")
	view.primary_action()
	check_eq(view.sim.rally_number, 1, "the match starts")
	check_eq(view.stage, LiveMatchView.Stage.LIVE, "live")
	view.finish()
	check_eq(view.stage, LiveMatchView.Stage.FULL_TIME, "full time after Finish")
	check(view.box_score.visible, "with the box score")
	check_eq(view._next.text, "Back to the club", "and the way back")
	var went := [false]
	view.left.connect(func() -> void: went[0] = true)
	view.primary_action()
	check(went[0], "which leaves")
	view.free()

func test_the_rail_is_lit_only_between_rallies() -> void:
	var view := _view(45)
	view.next_rally()
	view.player.controller.seek(0.0)
	view.player.controller.play()
	view.refresh()
	var timeout: Button = view.rail_buttons[&"timeout"]
	check(timeout.disabled and UiButton.disabled_reason(timeout) == "Between rallies", "disabled with the reason while a rally plays")
	check_eq(view._rail_caption.text, "Between rallies", "and the rail says so")
	view.skip_to_decision()
	check_false(timeout.disabled, "lit between rallies")
	view.call_timeout()
	check_eq(view.chips.get_child_count(), 1, "the call queued shows as a chip")
	check_eq(view.call_text(view.sim.command_queue.pending[0]), "Timeout", "named")
	view.next_rally()
	view.skip_to_decision()
	check_eq(view.chips.get_child_count(), 0, "gone once applied")
	view.free()

func test_the_keys() -> void:
	var view := _view(46)
	view.next_rally()
	view.skip_to_decision()
	_press(view, KEY_T)
	check_eq(view.sim.command_queue.pending.size(), 1, "T calls a timeout")
	_press(view, KEY_S)
	check_eq(view.panels.current_tab, view.substitutions.get_parent().get_index(), "S opens the substitutions")
	_press(view, KEY_BRACKETRIGHT)
	check_eq(view.player.controller.speed, 2.0, "] speeds up")
	_press(view, KEY_BRACKETLEFT)
	check_eq(view.player.controller.speed, 1.0, "[ slows down")
	_press(view, KEY_R)
	check(view.player.controller.playing and not view.between_rallies(), "R replays the last rally")
	view.skip_to_decision()
	var rally := view.sim.rally_number
	_press(view, KEY_SPACE)
	check_eq(view.sim.rally_number, rally + 1, "Space plays the next rally")
	view.free()

func test_a_point_pulses_unless_motion_is_reduced() -> void:
	var bug := Scorebug.new()
	UiKit.reduced_motion = false
	var state := {"names": ["A", "B"], "codes": ["AAA", "BBB"], "points": [0, 0], "sets": [0, 0], "set": 1}
	bug.show_state(state)
	state = state.duplicate()
	state["points"] = [1, 0]
	bug.show_state(state)
	check_eq(bug.pulses_started, 1, "a point pulses")
	UiKit.reduced_motion = true
	state = state.duplicate()
	state["points"] = [1, 1]
	bug.show_state(state)
	UiKit.reduced_motion = false
	check_eq(bug.pulses_started, 1, "none under reduced motion")
	bug.free()

## U4 fix: each team's colour and code on the scorebug are the court's colour for that team and
## a code from its own name, whichever end it plays from and whichever side the human coaches.
func test_the_scorebug_matches_the_court_per_team() -> void:
	var view := LiveMatchView.new()
	var sim := MatchSimulation.new(_team("Italy VC 5", 43), _team("Italy VC 1", 143), 43, null, MatchFixtures.short_rules())
	sim.record_detail = false
	view.watch(sim, "b")
	for _i in range(3):
		view.next_rally()
		view.skip_to_decision()
	var state: Dictionary = view.scorebug.state
	check_eq(state["names"], ["Italy VC 5", "Italy VC 1"], "the scorebug keeps a fixed order: team a (home) left")
	check_eq(state["codes"], ["IT5", "IT1"], "codes from the teams' own names")
	for i in range(2):
		var slot: String = ["a", "b"][i]
		check_eq(view.player.court.team_names.get(slot), state["names"][i], "the court names the same team %s" % slot)
		check_eq(state["colours"][i], TimelineCourt2D.team_colour(slot), "team %s: the scorebug's colour is the court's" % slot)
		check_eq((view.scorebug.sides[slot]["block"] as ColorRect).color, TimelineCourt2D.team_colour(slot), "and its block shows it")
		check_eq((view.scorebug.sides[slot]["code"] as Label).text, state["codes"][i], "and its code")
	view.free()

func test_codes_are_told_apart_by_what_differs() -> void:
	check_eq(Scorebug.codes_for(["Italy VC 1", "Italy VC 5"]), ["IT1", "IT5"], "by the number")
	check_eq(Scorebug.codes_for(["Vatican VC 2", "Vatican VC 7"]), ["VA2", "VA7"], "two Vatican clubs")
	check_eq(Scorebug.codes_for(["Italy VC 10", "Italy VC 12"]), ["I10", "I12"], "two-digit numbers")
	check_eq(Scorebug.codes_for(["Vatican VC", "Vatican Roma"]), ["VAV", "VAR"], "by the differing word's initial")
	check_eq(Scorebug.codes_for(["Italy Roma", "Italy Rovigo"]), ["ROM", "ROV"], "else that word's own code")
	check_eq(Scorebug.codes_for(["Vatican VC", "Italy VC 1"]), ["VAT", "ITA"], "different names keep their codes")
	check_eq(Scorebug.codes_for(["Same", "Same"]), ["SA1", "SA2"], "only identical names get 1 and 2")

func test_the_new_settings_are_kept() -> void:
	var path := "user://test_u4_settings.cfg"
	var settings := GameSettings.new()
	check_false(settings.reduced_motion or settings.show_debug, "both off by default")
	settings.reduced_motion = true
	settings.show_debug = true
	settings.save(path)
	var loaded := GameSettings.load_or_default(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded.reduced_motion and loaded.show_debug, "and read back")

func _press(view: Control, keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	view._unhandled_key_input(key)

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
