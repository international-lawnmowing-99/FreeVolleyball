class_name TimelinePlayer2D
extends VBoxContainer

## A 2D timeline player (R2): shows what the sim did without any 3D work. It plays a
## MatchTimeline through a MatchPlaybackController, draws each instant on a
## TimelineCourt2D, and offers play and pause, stepping event by event, jumping rally by
## rally, a speed choice and a scrubber. It reads only the timeline (AGENTS.md rule 4).
##
## The match log (R2c, MatchLogPanel) is beside the court and follows the same clock; "Log"
## hides it.
##
## Keys: space plays or pauses; left and right step an event; shift with left or right
## jumps a rally.
##
## U4: `set_live(true)` makes it the live screen's court (docs/ui-design.md §6.11): no score
## header (the scorebug has the score), no seek controls (they belong to the replay viewer),
## and the event line, which has engine detail, becomes a developer overlay on the court,
## shown under "Show debug info". `refreshed` tells the live screen the moment shown changed.
##
## U12: the live court is drawn from the broadcast camera (TimelineCourt2D.broadcast); the
## replay viewer keeps the top-down view, with "Broadcast" in its controls to switch.

signal refreshed

const SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
const DEFAULT_SPEED_INDEX := 2
## Narrower than this, the log goes under the court instead of beside it.
const SIDE_BY_SIDE_WIDTH := 1100.0

var controller: MatchPlaybackController
var court: TimelineCourt2D
var match_log: MatchLogPanel
var log_button: CheckButton
## U12: switches the court between the broadcast camera and the view from above.
var broadcast_button: CheckButton
var header_label: Label
var event_label: Label
var time_label: Label
var play_button: Button
var speed_option: OptionButton
var scrubber: HSlider
## The transport row (play, seek, speed, scrubber, log), hidden on the live screen.
var controls_row: HBoxContainer
## U4: the live screen's court (see set_live).
var live := false
## The playback state refresh() drew last (MatchPlaybackController.state_at, with the score
## the event just passed shows).
var last_state: Dictionary = {}
var _printer := TimelineTextPrinter.new()
## Set while the scrubber is moved by code, so its signal doesn't seek back.
var _updating_scrubber := false

func _init() -> void:
	_build()
	set_timeline(MatchTimeline.new())

func set_timeline(timeline: MatchTimeline) -> void:
	if controller != null:
		controller.time_changed.disconnect(_on_time_changed)
	controller = MatchPlaybackController.new(timeline)
	controller.speed = SPEEDS[speed_option.selected]
	controller.time_changed.connect(_on_time_changed)
	court.team_names = timeline.team_names.duplicate()
	court.court = timeline.court_geometry()
	match_log.set_timeline(timeline)
	_learn_timeline()
	refresh()

## The timeline has new events (a live match's next rally, seam 6): learn them and redraw;
## the clock carries on into them when played.
func timeline_grew() -> void:
	_learn_timeline()
	match_log.timeline_grew()
	refresh()

func _process(delta: float) -> void:
	if controller.playing:
		controller.advance(delta)
		if not controller.playing:
			refresh()

func play_pause() -> void:
	if controller.playing:
		controller.pause()
	else:
		if controller.time >= controller.end_time():
			controller.seek(0.0)
		controller.play()
	refresh()

func step(direction: int) -> void:
	controller.pause()
	controller.step(direction)
	refresh()

## Jumps to the first event of the next rally (direction 1), or back to the first event of
## this rally, or of the previous one when already there (-1). Before the first rally,
## back goes to the start of the match.
func jump_rally(direction: int) -> void:
	controller.pause()
	var target := rally_start_index(controller.current_index(), direction)
	if target < 0:
		controller.seek_to_event(-1)
	elif target >= controller.timeline.events.size():
		controller.seek(controller.end_time())
	else:
		controller.seek_to_event(target)
	refresh()

## The event index jump_rally() lands on from `index`: -1 for the start of the match and
## the number of events for the end.
func rally_start_index(index: int, direction: int) -> int:
	var events := controller.timeline.events
	var current := events[index].rally if index >= 0 else 0
	if direction > 0:
		for i in range(index + 1, events.size()):
			if events[i].rally > current:
				return i
		return events.size()
	var first := _first_event_of_rally(current)
	if current > 0 and first < index:
		return first
	for rally in range(current - 1, 0, -1):
		var start := _first_event_of_rally(rally)
		if start >= 0:
			return start
	return -1

func _first_event_of_rally(rally: int) -> int:
	if rally <= 0:
		return -1
	var events := controller.timeline.events
	for i in range(events.size()):
		if events[i].rally == rally:
			return i
	return -1

func set_speed_index(index: int) -> void:
	speed_option.select(index)
	controller.speed = SPEEDS[index]

## Redraws the court and labels for the controller's current time.
func refresh() -> void:
	var state := controller.state_at(controller.time)
	# Several events can share a time; show the one the clock has just passed.
	var current := controller.current_event()
	if current != null and is_equal_approx(current.time, controller.time):
		state["event"] = current
		state["score"] = current.details.get("score_after", current.score) if current.type == "point" else current.score
	court.block = BroadcastFacts.block_near(controller.timeline, controller.current_index(), controller.time) if court.broadcast else {}
	court.show_state(state, state.get("flight"))
	var names := controller.timeline.team_names
	var score: Array = state["score"]
	header_label.text = "%s  %d – %d  %s      set %d" % [str(names.get("a", "a")), int(score[0]), int(score[1]),
		str(names.get("b", "b")), int(state["set"])]
	var event: TimelineEvent = state["event"]
	event_label.text = _printer.describe(event).strip_edges() if event != null else "Start of the match"
	last_state = state
	match_log.show_up_to(controller.current_index())
	time_label.text = "%s / %s" % [_clock(controller.time), _clock(controller.end_time())]
	play_button.text = "Pause" if controller.playing else "Play"
	_updating_scrubber = true
	scrubber.max_value = maxf(controller.end_time(), 0.01)
	scrubber.value = controller.time
	_updating_scrubber = false
	refreshed.emit()

## U4: the live screen's court, or back to the replay viewer's (see the top).
func set_live(on: bool) -> void:
	live = on
	set_broadcast(on)
	header_label.visible = not on
	controls_row.visible = not on
	set_process_unhandled_key_input(not on)
	var overlay_parent: Control = court if on else self
	if event_label.get_parent() != overlay_parent:
		event_label.get_parent().remove_child(event_label)
		overlay_parent.add_child(event_label)
		if not on:
			move_child(event_label, controls_row.get_index())
	if on:
		event_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		event_label.theme_type_variation = &"LabelCaption"
	else:
		event_label.theme_type_variation = &""
	show_debug(UiKit.show_debug if on else true)

## U12: the court from the broadcast camera (true) or from above.
func set_broadcast(on: bool) -> void:
	court.broadcast = on
	broadcast_button.set_pressed_no_signal(on)
	refresh()

## U4: the developer overlay (the event line, the match log) on the live screen.
func show_debug(on: bool) -> void:
	event_label.visible = on
	if live:
		match_log.visible = on
		log_button.set_pressed_no_signal(on)

## Plays the last rally again from its first event (U4: "Replay last rally").
func replay_last_rally() -> void:
	var events := controller.timeline.events
	var start := -1
	for i in range(events.size() - 1, -1, -1):
		if events[i].type == "rally_start":
			start = i
			break
	if start < 0:
		return
	controller.seek_to_event(start)
	controller.play()
	refresh()

func _unhandled_key_input(input: InputEvent) -> void:
	var key := input as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_SPACE:
			play_pause()
		KEY_RIGHT, KEY_LEFT:
			var direction := 1 if key.keycode == KEY_RIGHT else -1
			if key.shift_pressed:
				jump_rally(direction)
			else:
				step(direction)
		_:
			return
	get_viewport().set_input_as_handled()

func _on_time_changed(_time: float) -> void:
	if controller.playing:
		refresh()

func _on_scrubbed(value: float) -> void:
	if _updating_scrubber:
		return
	controller.seek(value)
	refresh()

## Names and liberos for the whole timeline (the printer learns names as it reads).
func _learn_timeline() -> void:
	court.libero_keys.clear()
	for event in controller.timeline.events:
		for key in event.details.get("liberos", []):
			court.libero_keys[str(key)] = true
		if event.type == "libero_change" and event.details.has("libero"):
			court.libero_keys[str(event.details["libero"])] = true
	_printer.learn(controller.timeline)
	court.numbers = BroadcastFacts.squad_numbers(controller.timeline)

func _build() -> void:
	header_label = Label.new()
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.theme_type_variation = &"LabelHeading"
	add_child(header_label)
	var split := SplitContainer.new()
	resized.connect(func() -> void: split.vertical = size.x < SIDE_BY_SIDE_WIDTH)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	court = TimelineCourt2D.new()
	court.size_flags_vertical = Control.SIZE_EXPAND_FILL
	court.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(court)
	match_log = MatchLogPanel.new()
	match_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(match_log)
	event_label = Label.new()
	event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_label.custom_minimum_size = Vector2(0, 44)
	add_child(event_label)
	var controls := HBoxContainer.new()
	controls_row = controls
	add_child(controls)
	for spec in [["|<", jump_rally.bind(-1), "Previous rally (shift+left)"],
			["<", step.bind(-1), "Previous event (left)"]]:
		controls.add_child(_button(spec[0], spec[1], spec[2]))
	play_button = _button("Play", play_pause, "Play or pause (space)")
	play_button.custom_minimum_size = Vector2(70, 0)
	controls.add_child(play_button)
	for spec in [[">", step.bind(1), "Next event (right)"], [">|", jump_rally.bind(1), "Next rally (shift+right)"]]:
		controls.add_child(_button(spec[0], spec[1], spec[2]))
	speed_option = OptionButton.new()
	for speed in SPEEDS:
		speed_option.add_item("%sx" % str(speed))
	speed_option.select(DEFAULT_SPEED_INDEX)
	speed_option.item_selected.connect(set_speed_index)
	controls.add_child(speed_option)
	scrubber = HSlider.new()
	scrubber.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrubber.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scrubber.step = 0.0
	scrubber.value_changed.connect(_on_scrubbed)
	controls.add_child(scrubber)
	time_label = Label.new()
	controls.add_child(time_label)
	log_button = CheckButton.new()
	log_button.text = "Log"
	log_button.tooltip_text = "Show or hide the match log"
	log_button.focus_mode = Control.FOCUS_NONE
	log_button.button_pressed = true
	log_button.toggled.connect(func(on: bool) -> void: match_log.visible = on)
	controls.add_child(log_button)
	broadcast_button = CheckButton.new()
	broadcast_button.text = "Broadcast"
	broadcast_button.tooltip_text = "Draw the court from the broadcast camera, or from above"
	broadcast_button.focus_mode = Control.FOCUS_NONE
	broadcast_button.toggled.connect(set_broadcast)
	controls.add_child(broadcast_button)

static func _button(text: String, action: Callable, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button

static func _clock(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
