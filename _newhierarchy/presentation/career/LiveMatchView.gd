class_name LiveMatchView
extends VBoxContainer

## The live match day (R6): the human club's match played a rally at a time. Each rally is
## simulated, then played back on the 2D court; between rallies the manager can call a
## timeout or make a substitution, then play the next rally (or let them run on with
## "Auto"). "Finish" hands the rest to the assistant. The score, sets, the rotation on court
## and the timeouts and substitutions left stay in view, with the box score at the end.
##
## It never changes the match itself: it asks the career loop to play and to pass on the
## manager's calls as plain MatchCommand data (AGENTS.md rules 4 and 5).

signal finished(sim: MatchSimulation)

const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)

var loop: CareerLoop
var sim: MatchSimulation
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
	calls.add_child(_label("Sub off", 14, DIM))
	_sub_out = OptionButton.new()
	_sub_out.custom_minimum_size = Vector2(170, 0)
	calls.add_child(_sub_out)
	calls.add_child(_label("on", 14, DIM))
	_sub_in = OptionButton.new()
	_sub_in.custom_minimum_size = Vector2(170, 0)
	calls.add_child(_sub_in)
	_substitute = _button("Substitute", call_substitution, calls)
	_finish = _button("Finish", finish, calls)
	_finish.tooltip_text = "Let your assistant coach the rest; you see the result"
	_status = _label("", 14, HIGHLIGHT)
	add_child(_status)
	box_score = BoxScoreView.new()
	box_score.visible = false
	add_child(box_score)

## Starts watching the career's waiting match day. Returns false if there is none.
func start(career: CareerLoop) -> bool:
	loop = career
	sim = loop.begin_match_day()
	if sim == null:
		return false
	slot = loop.human_slot(sim)
	player.set_timeline(sim.timeline)
	box_score.visible = false
	_status.text = "Your match. Play the first rally when you're ready."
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

## Hands the rest of the match to the assistant and shows the result.
func finish() -> void:
	if sim == null:
		return
	if not sim.match_over:
		loop.finish_match_day(sim)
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
	var live := not sim.match_over
	for button in [_next, _timeout, _substitute, _finish]:
		button.disabled = not live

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

func _send(command: Dictionary, done: String) -> void:
	var problem := loop.submit_match_command(sim, command)
	_status.text = done if problem == "" else problem

func _end(record: bool = true) -> void:
	if record:
		loop.finish_match_day(sim)
	auto.button_pressed = false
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
