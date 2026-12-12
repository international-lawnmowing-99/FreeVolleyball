class_name LiveMatchView
extends VBoxContainer

## The live match day (R6): the human club's match played a rally at a time. Each rally is
## simulated, then played back on the 2D court; between rallies the manager can call a
## timeout, then play the next rally (or let them run on with "Auto"). "Finish" hands the rest
## to the assistant. The score, sets, the rotation on court and the timeouts and substitutions
## left stay in view; "Stats" shows the box score so far, and it opens by itself at full time.
##
## R6.1: beside the court, the legacy match UI's panels rebuilt for the new match: Lineup
## (the six in their rotation spots, the liberos with the libero swap, the bench;
## LiveLineupPanel), Substitutions (who comes off and on, with each pairing's legality and the
## substitutions left; LiveSubstitutionPanel) and Tactics (the system and every in-match
## tactic, by phase; LiveTacticsPanel). "Panels" hides them, and the match log (off while
## they show) can be turned back on under the court.
##
## It never changes the match itself: it asks the career loop to play and to pass on the
## manager's calls as plain MatchCommand data (AGENTS.md rules 4 and 5). The panels only read
## the match and hand their calls to `_send`.
##
## R6.2: between sets the Lineup panel takes the next set's six and rotation (SET_LINEUP),
## and the Substitutions panel calls a double substitution in one go; "Auto" pauses when a
## set ends so there is time to.
##
## G0: `watch()` shows a match outside a career (the one-off game, a tournament): the calls go
## to the match as MatchCommands for the player's side, or, watching neutral, there are none.

signal finished(sim: MatchSimulation)

const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
## The side panels' width.
const PANEL_WIDTH := 600.0

var loop: CareerLoop
var sim: MatchSimulation
## G0: whether the player coaches a side (false: watching a match outside a career).
var coaching: bool = true
## The calls hidden when only watching.
var _calls_rows: Array[Control] = []
## The human club's side in the match ("a" or "b").
var slot: String = ""
var player: TimelinePlayer2D
var box_score: BoxScoreView
var auto: CheckBox
## R6.1: the side panels and their tabs.
var panels: TabContainer
var lineup: LiveLineupPanel
var substitutions: LiveSubstitutionPanel
var tactics: LiveTacticsPanel
var _panels_toggle: CheckButton
var _score: Label
var _rotation: Label
var _status: Label
var _next: Button
var _timeout: Button
var _finish: Button
var _stats: CheckButton

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_score = _label("", 20, TEXT)
	add_child(_score)
	_rotation = _label("", 14, DIM)
	add_child(_rotation)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	player = TimelinePlayer2D.new()
	player.size_flags_vertical = Control.SIZE_EXPAND_FILL
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(player)
	panels = TabContainer.new()
	panels.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panels)
	lineup = LiveLineupPanel.new()
	substitutions = LiveSubstitutionPanel.new()
	tactics = LiveTacticsPanel.new()
	for pair in [["Lineup", lineup], ["Substitutions", substitutions], ["Tactics", tactics]]:
		var scroll := ScrollContainer.new()
		scroll.name = pair[0]
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var panel: Control = pair[1]
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.add_child(panel)
		panels.add_child(scroll)
		panel.set("send", _send)
	tactics.say = func(text: String) -> void: _status.text = text
	var calls := HBoxContainer.new()
	calls.add_theme_constant_override("separation", 10)
	add_child(calls)
	_next = _button("Next rally", next_rally, calls)
	auto = CheckBox.new()
	auto.text = "Auto"
	auto.tooltip_text = "Play rally after rally until you pause"
	calls.add_child(auto)
	_timeout = _button("Timeout", call_timeout, calls)
	_calls_rows.append(_timeout)
	_panels_toggle = CheckButton.new()
	_panels_toggle.text = "Panels"
	_panels_toggle.tooltip_text = "The lineup, substitution and tactics panels beside the court"
	_panels_toggle.button_pressed = true
	_panels_toggle.toggled.connect(show_panels)
	calls.add_child(_panels_toggle)
	_calls_rows.append(_panels_toggle)
	_stats = CheckButton.new()
	_stats.text = "Stats"
	_stats.tooltip_text = "The box score so far"
	_stats.toggled.connect(func(on: bool) -> void:
		box_score.visible = on
		refresh())
	calls.add_child(_stats)
	_finish = _button("Finish", finish, calls)
	_finish.tooltip_text = "Let your assistant coach the rest; you see the result"
	_status = _label("", 14, HIGHLIGHT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	box_score = BoxScoreView.new()
	box_score.visible = false
	add_child(box_score)
	show_panels(true)

## Shows or hides the side panels. The match log makes room for them while they show.
func show_panels(on: bool) -> void:
	panels.visible = on and coaching
	_panels_toggle.set_pressed_no_signal(on)
	player.log_button.button_pressed = not panels.visible
	if panels.visible and sim != null:
		for panel in [lineup, substitutions, tactics]:
			panel.refresh()

## Opens a panel by name ("Lineup", "Substitutions", "Tactics").
func open_panel(panel_name: String) -> void:
	show_panels(true)
	for child in panels.get_children():
		if child.name == panel_name:
			panels.current_tab = child.get_index()

## Starts watching the career's waiting match day. Returns false if there is none.
func start(career: CareerLoop) -> bool:
	loop = career
	return _show_match(loop.begin_match_day(), "Your match. Play the first rally when you're ready.")

## P1: picks up the match a loaded save held half-played, at the rally it had reached.
## Returns false if the save held none.
func resume(career: CareerLoop) -> bool:
	loop = career
	if not _show_match(loop.resume_match_day(), "Your match, resumed. Play the next rally when you're ready."):
		return false
	player.controller.seek(player.controller.end_time())
	return true

## G0: shows a match outside a career. `human_slot` ("a", "b") is the side the player coaches;
## "" only watches (the scoreline reads from the home side, and there are no calls).
func watch(match_sim: MatchSimulation, human_slot: String, message: String = "") -> bool:
	loop = null
	coaching = human_slot != ""
	for control in _calls_rows:
		control.visible = coaching
	show_panels(coaching)
	return _show_match(match_sim, message if message != "" else "Play the first rally when you're ready.",
		human_slot if coaching else "a")

func _show_match(match_sim: MatchSimulation, message: String, human_slot: String = "") -> bool:
	sim = match_sim
	if sim == null:
		return false
	slot = loop.human_slot(sim) if loop != null else human_slot
	player.set_timeline(sim.timeline)
	box_score.visible = false
	_stats.set_pressed_no_signal(false)
	_status.text = message
	lineup.absent = SquadView.suspended_names(loop, sim.match_data_for_slot(slot).team) if slot != "" else ([] as Array[String])
	for panel in [lineup, substitutions, tactics]:
		panel.show_match(sim, slot)
	refresh()
	return true

## Plays the next rally and starts its playback from where the last one ended.
func next_rally() -> void:
	if sim == null or sim.match_over:
		return
	var from := player.controller.end_time()
	sim.play_point()
	player.timeline_grew()
	player.controller.seek(from)
	player.controller.play()
	_status.text = _injury_text()
	if sim.match_over:
		_end()
	elif sim.command_queue.at_set_break and coaching:
		# R6.2: a set has just ended. "Auto" stops here, so the manager can choose the next
		# set's six (and libero) before it starts.
		auto.button_pressed = false
		_status.text = "Set %d over. Choose the next set's six on the Lineup panel, or play on with last set's." % (sim.current_set_number() - 1)
	refresh()

## A3b: who was hurt in the last rally, or "".
func _injury_text() -> String:
	var lines: Array[String] = []
	for injury in sim.last_point_injuries:
		var data := sim.match_data_for_slot(str(injury["team"]))
		var athlete := data.find_athlete(str(injury["athlete"]))
		var days := int(injury["days"])
		lines.append("%s is injured %s (%s, out for %d day%s)%s" % [
			"%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else str(injury["athlete"]),
			str(injury["during"]), str(injury["injury"]), days, "" if days == 1 else "s",
			": the rally is played again and he goes off." if bool(injury["serious"]) else ", and plays on."])
	return "\n".join(lines)

func call_timeout() -> void:
	_send(MatchCommand.timeout(slot, "manager").to_dict(), "Timeout called for the next break.")

## Hands the rest of the match to the assistant and shows the result.
func finish() -> void:
	if sim == null:
		return
	if not sim.match_over:
		if loop != null:
			loop.finish_match_day(sim)
		else:
			if coaching and not sim.assisted_slots.has(slot):
				sim.assisted_slots.append(slot)
			sim.play_match()
		player.timeline_grew()
		_end(false)
	refresh()

func _process(_delta: float) -> void:
	if sim != null and not sim.match_over and auto.button_pressed and not player.controller.playing:
		next_rally()

func refresh() -> void:
	if sim == null:
		return
	var data := sim.match_data_for_slot(slot)
	var other := sim.match_data_for_slot(MatchSimulation.other_slot(slot))
	var sets: Array = []
	for set_score in sim.score.previous_set_scores:
		sets.append("%d-%d" % [int(set_score[data.team]), int(set_score[other.team])])
	_score.text = "%s %d – %d %s    sets %d–%d    set %d%s" % [data.team.team_name, sim.points_for_slot(slot),
		sim.points_for_slot(MatchSimulation.other_slot(slot)), other.team.team_name,
		int(sim.score.sets_won[data.team]), int(sim.score.sets_won[other.team]), sim.current_set_number(),
		("   (" + ", ".join(sets) + ")") if not sets.is_empty() else ""]
	var ledger: TeamSetLedger = sim.command_queue.ledger(slot)
	var names: Array = []
	for i in range(data.court_players.size()):
		var athlete: AthleteData = data.court_players[i]
		names.append("P%d %s. %s" % [i + 1, athlete.first_name.left(1), athlete.last_name])
	_rotation.text = "%s   |   %s   |   timeouts left %d, substitutions left %d" % [
		"Serving" if sim.serving_team == data.team else "Receiving", "  ".join(names),
		ledger.timeouts_left() if ledger != null else 0, ledger.substitutions_left() if ledger != null else 0]
	if box_score.visible:
		box_score.show_match(sim)
	if panels.visible:
		for panel in [lineup, substitutions, tactics]:
			panel.refresh()
	var live := not sim.match_over
	for button in [_next, _timeout, _finish]:
		button.disabled = not live

## Hands a call to the match (through the career when there is one) and shows `done`, or
## the reason it was refused, which it returns ("" when accepted).
func _send(command: Dictionary, done: String) -> String:
	var problem := ""
	if loop != null:
		problem = loop.submit_match_command(sim, command)
	elif not coaching or sim.match_over:
		problem = "you're only watching" if not coaching else "the match is over"
	elif str(command.get("team", "")) != slot:
		problem = "you can only coach your own team"
	else:
		var parsed := MatchCommand.from_dict(command)
		problem = sim.submit_command(parsed) if parsed != null else "not a match command"
	_status.text = done if problem == "" else problem
	if panels.visible and problem == "":
		for panel in [lineup, substitutions, tactics]:
			panel.refresh()
	return problem

func _end(record: bool = true) -> void:
	if record and loop != null:
		loop.finish_match_day(sim)
	auto.button_pressed = false
	_stats.set_pressed_no_signal(true)
	box_score.show_match(sim)
	box_score.visible = true
	_status.text = "Full time."
	finished.emit(sim)

static func _button(text: String, action: Callable, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button

static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
