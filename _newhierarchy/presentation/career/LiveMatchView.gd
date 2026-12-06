class_name LiveMatchView
extends VBoxContainer

## The live match day (R6): the human club's match played a rally at a time. Each rally is
## simulated, then played back on the 2D court; between rallies the manager can call a
## timeout, make a substitution, change a tactic for the rest of the match or swap the
## acting libero (when two are designated), then play the next rally (or let them run on
## with "Auto"). "Finish" hands the rest to the assistant. The score, sets, the rotation on
## court and the timeouts and substitutions left stay in view; "Stats" shows the box score
## so far, and it opens by itself at full time.
##
## It never changes the match itself: it asks the career loop to play and to pass on the
## manager's calls as plain MatchCommand data (AGENTS.md rules 4 and 5).
##
## G0: `watch()` shows a match outside a career (the one-off game, a tournament): the calls go
## to the match as MatchCommands for the player's side, or, watching neutral, there are none.

signal finished(sim: MatchSimulation)

const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
## The in-match tactics the screen offers (MatchCommand.TACTIC_RANGES), with their names.
const TACTIC_NAMES := {
	"block_commit_tendency": "Block commitment", "set_distribution_preference": "Feed the best hitter",
	"prefer_front_court_sets": "Front-court sets", "prefer_back_court_sets": "Back-row sets",
	"prefer_middle_sets": "Middle sets", "prefer_outside_sets": "Outside sets", "dog_shot_rate": "Dog shot", "setter_chase": "Setter chases",
	# G4.1: the serve editor (MatchCommand.SERVE_WEIGHT_GROUPS): how often each choice is made.
	"serve_target:target_weakest_receiver": "Serve at: weakest receiver", "serve_target:target_libero": "Serve at: the libero",
	"serve_target:target_strongest_receiver": "Serve at: strongest receiver", "serve_target:target_middle_attacker": "Serve at: middle attacker",
	"serve_target:target_deep_middle": "Serve at: deep middle", "serve_target:target_short_zone": "Serve at: short",
	"serve_target:target_seam": "Serve at: the seams", "serve_type:underarm": "Serve: underarm", "serve_type:float": "Serve: float",
	"serve_type:jump": "Serve: jump", "serve_aggression:safety": "Serve: safe", "serve_aggression:moderate": "Serve: moderate",
	"serve_aggression:aggressive": "Serve: aggressive",
}
## G4.1: the receive editor's priorities (PlayerRoleDefinition.ReceivePriority order).
const RECEIVE_PRIORITY_NAMES: Array[String] = ["Doesn't receive", "Secondary receiver", "Primary receiver"]

var loop: CareerLoop
var sim: MatchSimulation
## G0: whether the player coaches a side (false: watching a match outside a career).
var coaching: bool = true
## The rows of calls, hidden when only watching.
var _calls_rows: Array[Control] = []
## The human club's side in the match ("a" or "b").
var slot: String = ""
var player: TimelinePlayer2D
var box_score: BoxScoreView
var auto: CheckBox
var _score: Label
var _rotation: Label
var _status: Label
var _next: Button
var _timeout: Button
var _sub_out: OptionButton
var _sub_in: OptionButton
var _substitute: Button
var _finish: Button
var _tactic: OptionButton
var _tactic_value: HSlider
var _tactic_label: Label
var _change_tactic: Button
var _libero: OptionButton
var _receiver: OptionButton
var _receive_priority: OptionButton
var _change_receiver: Button
var _change_libero: Button
var _stats: CheckButton

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_score = _label("", 20, TEXT)
	add_child(_score)
	_rotation = _label("", 14, DIM)
	add_child(_rotation)
	player = TimelinePlayer2D.new()
	player.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(player)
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
	var sub_off_label := _label("Sub off", 14, DIM)
	calls.add_child(sub_off_label)
	_calls_rows.append(sub_off_label)
	_sub_out = OptionButton.new()
	_sub_out.custom_minimum_size = Vector2(170, 0)
	calls.add_child(_sub_out)
	var sub_on_label := _label("on", 14, DIM)
	calls.add_child(sub_on_label)
	_calls_rows.append(sub_on_label)
	_sub_in = OptionButton.new()
	_sub_in.custom_minimum_size = Vector2(170, 0)
	calls.add_child(_sub_in)
	_substitute = _button("Substitute", call_substitution, calls)
	_stats = CheckButton.new()
	_stats.text = "Stats"
	_stats.tooltip_text = "The box score so far"
	_stats.toggled.connect(func(on: bool) -> void:
		box_score.visible = on
		refresh())
	calls.add_child(_stats)
	_finish = _button("Finish", finish, calls)
	_finish.tooltip_text = "Let your assistant coach the rest; you see the result"
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 10)
	add_child(more)
	_calls_rows.append(more)
	more.add_child(_label("Tactic", 14, DIM))
	_tactic = OptionButton.new()
	for key in TACTIC_NAMES:
		_tactic.add_item(TACTIC_NAMES[key])
		_tactic.set_item_metadata(_tactic.item_count - 1, key)
	_tactic.item_selected.connect(func(_index: int) -> void: _show_tactic())
	more.add_child(_tactic)
	_tactic_value = HSlider.new()
	_tactic_value.custom_minimum_size = Vector2(220, 0)
	_tactic_value.step = 0.05
	_tactic_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tactic_value.value_changed.connect(func(value: float) -> void: _tactic_label.text = "%.2f" % value)
	more.add_child(_tactic_value)
	_tactic_label = _label("", 14, TEXT)
	more.add_child(_tactic_label)
	_change_tactic = _button("Change", change_tactic, more)
	more.add_child(_label("   Libero", 14, DIM))
	_libero = OptionButton.new()
	_libero.custom_minimum_size = Vector2(170, 0)
	more.add_child(_libero)
	_change_libero = _button("Swap libero", swap_libero, more)
	# G4.1: the receive editor: a player's part in serve receive for the rest of the match.
	var receive := HBoxContainer.new()
	receive.add_theme_constant_override("separation", 10)
	add_child(receive)
	_calls_rows.append(receive)
	receive.add_child(_label("Receive", 14, DIM))
	_receiver = OptionButton.new()
	_receiver.custom_minimum_size = Vector2(170, 0)
	_receiver.item_selected.connect(func(_index: int) -> void: _show_receiver())
	receive.add_child(_receiver)
	_receive_priority = OptionButton.new()
	for name in RECEIVE_PRIORITY_NAMES:
		_receive_priority.add_item(name)
	receive.add_child(_receive_priority)
	_change_receiver = _button("Set", change_receiver, receive)
	_status = _label("", 14, HIGHLIGHT)
	add_child(_status)
	box_score = BoxScoreView.new()
	box_score.visible = false
	add_child(box_score)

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
	for control in [_sub_out, _sub_in, _substitute]:
		control.visible = coaching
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
	_status.text = ""
	if sim.match_over:
		_end()
	refresh()

func call_timeout() -> void:
	_send(MatchCommand.timeout(slot, "manager").to_dict(), "Timeout called for the next break.")

func call_substitution() -> void:
	if _sub_out.selected < 0 or _sub_in.selected < 0:
		return
	var command := MatchCommand.substitution(slot, str(_sub_out.get_item_metadata(_sub_out.selected)),
		str(_sub_in.get_item_metadata(_sub_in.selected)), MatchCommand.KEEP_OUTGOING_SLOT, "manager")
	_send(command.to_dict(), "Substitution made for the next rally.")

## Changes the chosen tactic to the slider's value for the rest of the match (the match's
## own copy of the strategy: the club's saved tactics stay as they are).
func change_tactic() -> void:
	var key := str(_tactic.get_item_metadata(maxi(_tactic.selected, 0)))
	_send(MatchCommand.tactic_change(slot, key, _tactic_value.value, "manager").to_dict(),
		"%s set to %.2f for the rest of the match." % [TACTIC_NAMES[key], _tactic_value.value])

## G4.1: gives the chosen player the chosen part in serve receive for the rest of the match.
func change_receiver() -> void:
	if _receiver.selected < 0:
		return
	var key := str(_receiver.get_item_metadata(_receiver.selected))
	_send(MatchCommand.tactic_change(slot, MatchCommand.RECEIVE_PRIORITY + ":" + key, _receive_priority.selected, "manager").to_dict(),
		"%s: %s for the rest of the match." % [_receiver.get_item_text(_receiver.selected), RECEIVE_PRIORITY_NAMES[_receive_priority.selected].to_lower()])

## Makes the other designated libero the acting one.
func swap_libero() -> void:
	if _libero.selected < 0:
		return
	_send(MatchCommand.libero_change(slot, str(_libero.get_item_metadata(_libero.selected))).to_dict(),
		"Libero swapped for the next rally.")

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
	_fill_choices(data)
	if box_score.visible:
		box_score.show_match(sim)
	if _tactic_label.text.is_empty():
		_show_tactic()
	var live := not sim.match_over
	for button in [_next, _timeout, _substitute, _finish, _change_tactic]:
		button.disabled = not live
	_change_libero.disabled = not live or _libero.item_count == 0

func _fill_choices(data: TeamMatchData) -> void:
	_sub_out.clear()
	for athlete in data.court_players:
		if data.is_libero(athlete):
			continue
		_sub_out.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_sub_out.set_item_metadata(_sub_out.item_count - 1, MatchStatsRecorder.athlete_key(athlete))
	_sub_in.clear()
	for athlete in data.bench_players:
		if data.is_libero(athlete) or not data.is_available(athlete):
			continue
		_sub_in.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_sub_in.set_item_metadata(_sub_in.item_count - 1, MatchStatsRecorder.athlete_key(athlete))
	var chosen_receiver := str(_receiver.get_item_metadata(_receiver.selected)) if _receiver.selected >= 0 else ""
	_receiver.clear()
	for athlete in data.court_players:
		_receiver.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_receiver.set_item_metadata(_receiver.item_count - 1, MatchStatsRecorder.athlete_key(athlete))
		if MatchStatsRecorder.athlete_key(athlete) == chosen_receiver:
			_receiver.select(_receiver.item_count - 1)
	_show_receiver()
	_libero.clear()
	for athlete in data.liberos:
		if athlete == data.acting_libero or not data.is_available(athlete):
			continue
		_libero.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_libero.set_item_metadata(_libero.item_count - 1, MatchStatsRecorder.athlete_key(athlete))

## The slider for the chosen tactic: its range and the match's current value.
func _show_tactic() -> void:
	if sim == null:
		return
	var key := str(_tactic.get_item_metadata(maxi(_tactic.selected, 0)))
	var bounds: Vector2 = MatchCommand.tactic_range(key)
	_tactic_value.min_value = bounds.x
	_tactic_value.max_value = bounds.y
	_tactic_value.value = tactic_value(sim.match_data_for_slot(slot).strategy, key)
	_tactic_label.text = "%.2f" % _tactic_value.value

## A tactic's value in a match's strategy; a serve weight is the one set, or the default.
static func tactic_value(strategy: TeamStrategy, key: String) -> float:
	if not key.contains(":"):
		return float(strategy.get(key))
	var group := key.get_slice(":", 0)
	var name := key.get_slice(":", 1)
	var configured: Dictionary = strategy.serving_strategies
	match group:
		"serve_type":
			configured = strategy.serving_strategies.get("serve_types", {})
		"serve_aggression":
			configured = strategy.serving_strategies.get("aggression", {})
	return float(configured.get(name, (MatchCommand.SERVE_WEIGHT_GROUPS[group] as Dictionary)[name]))

## The receive editor shows the chosen player's current part in serve receive.
func _show_receiver() -> void:
	if sim == null or _receiver.selected < 0:
		return
	var data := sim.match_data_for_slot(slot)
	var athlete := data.find_athlete(str(_receiver.get_item_metadata(_receiver.selected)))
	if athlete != null:
		_receive_priority.select(int(RoleResolver.behaviours_for(data, athlete, PlayerRoleException.Phase.RECEIVE).receive_priority))

func _send(command: Dictionary, done: String) -> void:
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
