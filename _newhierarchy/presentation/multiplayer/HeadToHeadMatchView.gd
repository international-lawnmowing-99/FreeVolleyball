class_name HeadToHeadMatchView
extends VBoxContainer

## A head-to-head match on the client (N4): R6's live view as far as a client can have it.
## The 2D court (TimelinePlayer2D) plays the timeline the server streams, which grows while it
## plays (seam 6): each new rally starts playing from its first serve when it arrives. Above it
## the score as played back so far (never ahead of what the manager has seen) and our six; under
## it the decision clock, "Ready" (and "Auto", which says ready once the rally has been watched),
## and the between-rally calls (a timeout, a substitution), sent to the server as MatchCommand
## data. The server checks every call and the answer shows under the buttons.
##
## It holds no match of its own: everything comes from the session's timeline, so R6.1's
## panels, which read a MatchSimulation, aren't here yet (N4.1).

const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
## A gap in the timeline longer than this (the pause between rallies) is skipped in playback.
const SKIP_GAP := 2.0

var session: HeadToHeadSession
var player: TimelinePlayer2D
var auto: CheckBox
var ready_button: Button
var timeout_button: Button
var substitute_button: Button
## Who comes off (our players on court) and who comes on (our bench), by athlete key.
var off_choice: OptionButton
var on_choice: OptionButton
var _score: Label
var _rotation: Label
var _clock: Label
var _status: Label
## The rally we last said ready after (Auto says it once a rally).
var _readied_rally: int = -1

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
	_clock = _label("", 16, HIGHLIGHT)
	_clock.custom_minimum_size = Vector2(230, 0)
	calls.add_child(_clock)
	ready_button = _button("Ready", say_ready, calls)
	ready_button.tooltip_text = "Ready for the next rally (it starts when both managers are, or when the clock runs out)"
	auto = CheckBox.new()
	auto.text = "Auto"
	auto.tooltip_text = "Say ready by yourself once each rally has been watched"
	calls.add_child(auto)
	timeout_button = _button("Timeout", call_timeout, calls)
	calls.add_child(VSeparator.new())
	calls.add_child(_label("Off", 14, DIM))
	off_choice = OptionButton.new()
	off_choice.custom_minimum_size = Vector2(170, 0)
	calls.add_child(off_choice)
	calls.add_child(_label("On", 14, DIM))
	on_choice = OptionButton.new()
	on_choice.custom_minimum_size = Vector2(170, 0)
	calls.add_child(on_choice)
	substitute_button = _button("Substitute", call_substitution, calls)
	_status = _label("", 14, HIGHLIGHT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)

func show_session(match_session: HeadToHeadSession) -> void:
	if session != null and session.events_arrived.is_connected(_on_events):
		session.events_arrived.disconnect(_on_events)
		session.changed.disconnect(refresh)
	session = match_session
	session.events_arrived.connect(_on_events)
	session.changed.connect(refresh)
	player.set_timeline(session.timeline())
	_readied_rally = -1
	refresh()

func say_ready() -> void:
	if session != null:
		session.say_ready()
		_readied_rally = _last_rally()
		_status.text = "Ready. The next rally starts when your opponent is too, or when the clock runs out."

func call_timeout() -> void:
	if session != null:
		session.send_command(MatchCommand.timeout(session.slot(), "manager").to_dict())

func call_substitution() -> void:
	if session == null or off_choice.selected < 0 or on_choice.selected < 0:
		return
	var out_key := str(off_choice.get_item_metadata(off_choice.selected))
	var in_key := str(on_choice.get_item_metadata(on_choice.selected))
	session.send_command(MatchCommand.substitution(session.slot(), out_key, in_key).to_dict())

## Jumps the court to the latest event (the manager has seen enough of this rally).
func catch_up() -> void:
	player.controller.pause()
	player.controller.seek_to_event(session.timeline().size() - 1)
	player.refresh()
	refresh()

## Whether the court has played everything the server has sent.
func caught_up() -> bool:
	var timeline := session.timeline()
	return timeline.size() == 0 or player.controller.current_index() >= timeline.size() - 1

func _process(_delta: float) -> void:
	poll()

## Skips the pauses between rallies while playing, and says ready under "Auto" once the
## latest rally has been watched. The court's own clock moves in TimelinePlayer2D._process.
func poll() -> void:
	if session == null:
		return
	var controller := player.controller
	var timeline := session.timeline()
	if controller.playing:
		var next := controller.current_index() + 1
		if next < timeline.size() and timeline.events[next].time - controller.time > SKIP_GAP:
			controller.seek(timeline.events[next].time - 0.25)
	if auto.button_pressed and session.phase == HeadToHeadSession.Phase.MATCH and caught_up() \
			and session.seconds_left() >= 0.0 and _readied_rally != _last_rally():
		say_ready()
	_show_clock()

func _on_events(from: int) -> void:
	var controller := player.controller
	var was_caught_up := not controller.playing
	player.timeline_grew()
	if was_caught_up:
		var timeline := session.timeline()
		var start := from
		for i in range(from, timeline.size()):
			if timeline.events[i].type == "rally_start":
				start = i
				break
		controller.seek_to_event(start - 1)
		controller.play()
	refresh()

func refresh() -> void:
	if session == null:
		return
	var timeline := session.timeline()
	var us := session.slot()
	var them := "b" if us == "a" else "a"
	var names := timeline.team_names
	# What has been played back so far, never ahead of it.
	var shown := player.controller.current_index()
	var score := [0, 0]
	var set_number := 1
	var sets_won := [0, 0]
	var set_scores: Array[String] = []
	for i in range(mini(shown + 1, timeline.size())):
		var event: TimelineEvent = timeline.events[i]
		set_number = event.set_number
		score = event.details.get("score_after", event.score) if event.type == "point" else event.score
		if event.type == "set_end":
			sets_won = (event.details.get("sets_won", sets_won) as Array).duplicate()
			var final: Array = event.score
			set_scores.append("%d-%d" % [int(final[_index(us)]), int(final[_index(them)])])
	_score.text = "%s %d – %d %s    sets %d–%d    set %d%s" % [names.get(us, us), int(score[_index(us)]),
		int(score[_index(them)]), names.get(them, them), int(sets_won[_index(us)]), int(sets_won[_index(them)]),
		set_number, ("   (" + ", ".join(set_scores) + ")") if not set_scores.is_empty() else ""]
	var on_court := _on_court(timeline, shown, us)
	var shown_names: Array[String] = []
	for key in on_court:
		shown_names.append(str(on_court[key]))
	_rotation.text = "You coach %s   |   on court: %s   |   timeouts called this set: %d" % [names.get(us, us),
		", ".join(shown_names), _timeouts_this_set(timeline, us)]
	_fill_substitutions(timeline, us)
	var live := session.phase == HeadToHeadSession.Phase.MATCH
	for button in [ready_button, timeout_button]:
		button.disabled = not live
	substitute_button.disabled = not live or off_choice.item_count == 0 or on_choice.item_count == 0
	_status.text = session.status
	_show_clock()

func _show_clock() -> void:
	match session.phase:
		HeadToHeadSession.Phase.RESULT:
			_clock.text = "Full time"
		HeadToHeadSession.Phase.MATCH:
			var left := session.seconds_left()
			_clock.text = "Next rally in %d s" % ceili(left) if left >= 0.0 else "Rally being played"
		_:
			_clock.text = "Waiting for the match"

## Our players on court after event `upto` ({athlete key: name}), from the latest event
## that shows the court.
static func _on_court(timeline: MatchTimeline, upto: int, team_slot: String) -> Dictionary:
	for i in range(mini(upto, timeline.size() - 1), -1, -1):
		var event: TimelineEvent = timeline.events[i]
		if event.players.is_empty():
			continue
		var found := {}
		for entry in event.players:
			if str(entry.get("team", "")) == team_slot:
				found[str(entry.get("athlete", ""))] = str(entry.get("name", ""))
		if not found.is_empty():
			return found
	return {}

## Fills the substitution choices from the latest state the server sent: who is on court
## now, and the rest of the squad from the latest lineup's names. The server decides whether
## a pairing is legal.
func _fill_substitutions(timeline: MatchTimeline, team_slot: String) -> void:
	var on_court := _on_court(timeline, timeline.size() - 1, team_slot)
	var squad := {}
	for i in range(timeline.size() - 1, -1, -1):
		var event: TimelineEvent = timeline.events[i]
		if event.type == "lineup" and event.team == team_slot:
			squad = event.details.get("names", {})
			break
	var bench := {}
	for key in squad:
		if not on_court.has(str(key)):
			bench[str(key)] = str(squad[key])
	_fill_choice(off_choice, on_court)
	_fill_choice(on_choice, bench)

static func _fill_choice(choice: OptionButton, people: Dictionary) -> void:
	var keep := str(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else ""
	var keys: Array = people.keys()
	keys.sort()
	var current: Array = []
	for i in range(choice.item_count):
		current.append(str(choice.get_item_metadata(i)))
	if current == keys:
		return
	choice.clear()
	for key in keys:
		choice.add_item(str(people[key]))
		choice.set_item_metadata(choice.item_count - 1, key)
		if key == keep:
			choice.select(choice.item_count - 1)

static func _timeouts_this_set(timeline: MatchTimeline, team_slot: String) -> int:
	if timeline.size() == 0:
		return 0
	var current_set: int = timeline.events.back().set_number
	var count := 0
	for event in timeline.events:
		if event.type == "timeout" and event.team == team_slot and event.set_number == current_set:
			count += 1
	return count

## The rally of the latest event the server sent.
func _last_rally() -> int:
	var timeline := session.timeline()
	return timeline.events.back().rally if timeline.size() > 0 else 0

static func _index(team_slot: String) -> int:
	return 0 if team_slot == "a" else 1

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
