class_name MatchLogPanel
extends PanelContainer

## The match log beside the 2D court (R2c): a terminal that says, step by step as the clock
## passes them, what each player meant to do, how it came out and where everyone went. Rallies
## open and close (the one being played is open), and so does each step, for its rolls, the
## options weighed and all twelve players' moves. The menus mute messages by team, phase, type,
## player and result, and the search box narrows them to some text.
##
## The messages come from MatchLog, so this reads only the timeline (AGENTS.md rule 4).

const BACKGROUND := Color(0.035, 0.045, 0.05)
const TEXT := Color(0.8, 0.86, 0.82)
const DIM := Color(0.5, 0.57, 0.55)
const GROUP := Color(0.98, 0.83, 0.42)
const GOOD := Color(0.45, 0.88, 0.5)
const BAD := Color(1.0, 0.48, 0.42)
const PHASE_COLOURS := {
	"serve": Color(0.95, 0.75, 0.35), "receive": Color(0.45, 0.85, 0.8), "set": Color(0.75, 0.68, 1.0),
	"attack": Color(1.0, 0.6, 0.42), "block": Color(0.6, 0.78, 1.0), "dig": Color(0.5, 0.88, 0.62),
	"fault": Color(1.0, 0.45, 0.45), "point": Color(0.98, 0.83, 0.42),
}
const FONT_SIZE := 13
const MENU_TITLES := {"team": "Teams", "phase": "Phases", "type": "Types", "actor": "Players", "outcome": "Results"}
## Menu item ids of "Show all" and "Mute all"; the choices follow.
const SHOW_ALL := 0
const MUTE_ALL := 1
const FIRST_CHOICE := 2

var match_log := MatchLog.new()
var filter := MatchLog.Filter.new()
## The last event the clock has passed: nothing later is shown.
var current_index: int = -1
## The steps that start open: where everyone is and is going is worth seeing without a click.
var open_types: Array = ["movement"]
var output: RichTextLabel
var search_box: LineEdit
## Attribute -> its MenuButton.
var menus: Dictionary = {}
## Rally number or message id -> open or closed, where the viewer has said so.
var _toggled: Dictionary = {}
var _groups: Array[Dictionary] = []
## Event index -> its messages, so a redraw doesn't write them again.
var _messages: Dictionary = {}
var _status: Label
## A kept match without its notes plays again on a worker thread to get them back (R2c.1,
## MatchRecipe): the task, what it found, and what the status line says meanwhile.
var _rebuild_task: int = -1
var _rebuild_result: Dictionary = {}
var notes_status: String = ""
var _mono: SystemFont
var _follow: bool = true
var _stale: bool = false

func _init() -> void:
	_build()
	set_process(false)

func set_timeline(timeline: MatchTimeline) -> void:
	_wait_for_rebuild()
	notes_status = ""
	match_log.set_timeline(timeline)
	if MatchRecipe.can_add_notes(timeline):
		_start_rebuild(timeline)
	_messages.clear()
	_toggled.clear()
	filter.muted["actor"].clear()
	current_index = -1
	_follow = true
	timeline_grew()

## The timeline has new events (a live match's next rally).
func timeline_grew() -> void:
	match_log.learn()
	_groups = match_log.groups()
	_fill_menus()
	redraw()

## Shows everything up to event `index`.
func show_up_to(index: int) -> void:
	if index == current_index:
		return
	var rally := _current_rally()
	var is_open_before := is_open(rally)
	current_index = index
	# The next rally mustn't close the one being read.
	if not _follow and rally != _current_rally() and is_open_before:
		_toggled[rally] = true
	redraw()

func set_muted(attribute: String, value: String, on: bool) -> void:
	filter.set_muted(attribute, value, on)
	_tick_menu(attribute)
	redraw()

func set_search(text: String) -> void:
	filter.search = text
	redraw()

## Opens or closes every step, in whichever rallies are open.
func set_steps_open(on: bool) -> void:
	open_types = MatchLog.TYPES.keys() if on else []
	for id in _toggled.keys():
		if id is String:
			_toggled.erase(id)
	redraw()

func toggle(id: Variant) -> void:
	_toggled[id] = not is_open(id)
	# Opening something to read it: stay there.
	_follow = false
	redraw()

## `id` is a rally number (int) or a message's id (String).
func is_open(id: Variant) -> bool:
	if _toggled.has(id):
		return bool(_toggled[id])
	return str(id).get_slice(":", 2) in open_types if id is String else id == _current_rally()

## The log as it reads on screen.
func shown_text() -> String:
	return output.get_parsed_text()

## Redraws at the end of the frame, however many changes there were in it; nothing while hidden.
func redraw() -> void:
	if _stale:
		return
	_stale = true
	_redraw_now.call_deferred()

func _redraw_now() -> void:
	if not _stale:
		return
	if is_inside_tree() and not is_visible_in_tree():
		return  # still stale: drawn when it is shown again
	_stale = false
	var bar := output.get_v_scroll_bar()
	var scroll := bar.value
	output.scroll_following = _follow
	output.clear()
	var muted := 0
	for group in _groups:
		if int(group["first"]) > current_index:
			break
		var rally := int(group["rally"])
		var open := is_open(rally)
		_line_start(rally, open)
		_coloured(match_log.group_title(group, current_index), GROUP)
		output.pop()
		output.newline()
		if not open:
			continue
		for index in range(int(group["first"]), mini(int(group["last"]), current_index) + 1):
			for message in _messages_for(index):
				if filter.shows(message):
					_write(message)
				else:
					muted += 1
	var status := PackedStringArray()
	if muted > 0:
		status.append("%d step%s hidden" % [muted, "" if muted == 1 else "s"])
	if not _follow:
		status.append("scrolling paused")
		# Asking for the height lays the text out now, so the scroll bar can take its old place.
		output.get_content_height()
		bar.value = scroll
	if notes_status != "":
		status.append(notes_status)
	_status.text = ", ".join(status)

func _messages_for(index: int) -> Array:
	if not _messages.has(index):
		_messages[index] = match_log.messages_for(index)
	return _messages[index]

func _write(message: Dictionary) -> void:
	var rows := filter.visible_rows(message)
	var open := not rows.is_empty() and is_open(str(message["id"]))
	output.push_indent(1)
	if rows.is_empty():
		_coloured("  ", DIM)
	else:
		_line_start(str(message["id"]), open)
	var phase := str(message["phase"])
	_coloured("%s " % str(MatchLog.PHASES.get(phase, phase)).to_upper(), PHASE_COLOURS.get(phase, DIM))
	_coloured("%s  " % str(MatchLog.TYPES.get(message["type"], message["type"])).to_lower(), DIM)
	var team := str(message["team"])
	if team != "" and message["type"] != "match" and message["type"] != "movement":
		_coloured("%s " % match_log.team_name(team), _team_colour(team))
	if str(message["actor"]) != "" and message["type"] != "match":
		_coloured("%s: " % match_log.name_of(str(message["actor"])), _team_colour(team))
	var colour: Color = {"good": GOOD, "bad": BAD}.get(str(message["outcome"]), TEXT)
	if message["type"] == "movement":
		colour = _team_colour(team)
	_coloured(str(message["text"]), colour)
	if not rows.is_empty():
		output.pop()
	output.newline()
	output.pop()
	if open:
		output.push_indent(3)
		for row in rows:
			_coloured(str(row["text"]), DIM if str(row["team"]) == "" else _team_colour(str(row["team"])).lerp(DIM, 0.4))
			output.newline()
		output.pop()

## The clickable start of a line that opens; the caller pops the link when the line ends.
func _line_start(id: Variant, open: bool) -> void:
	output.push_meta(id, RichTextLabel.META_UNDERLINE_NEVER)
	_coloured("▾ " if open else "▸ ", DIM)

## Added as plain text, not BBCode: names may hold square brackets.
func _coloured(text: String, colour: Color) -> void:
	output.push_color(colour)
	output.add_text(text)
	output.pop()

static func _team_colour(slot: String) -> Color:
	return (TimelineCourt2D.TEAM_COLOURS[slot] as Color).lightened(0.3) if TimelineCourt2D.TEAM_COLOURS.has(slot) else TEXT

func _current_rally() -> int:
	var events := match_log.timeline.events
	return events[current_index].rally if current_index >= 0 and current_index < events.size() else -1

func _start_rebuild(timeline: MatchTimeline) -> void:
	notes_status = "playing the match again for its choices and rolls"
	_rebuild_result = {}
	_rebuild_task = WorkerThreadPool.add_task(func() -> void: _rebuild_result = MatchRecipe.rebuild(timeline),
		false, "match log notes")
	set_process(true)

## Waits for the notes being rebuilt and shows them (tests, and a panel being replaced).
func finish_rebuild() -> void:
	if _rebuild_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_rebuild_task)
	_rebuild_task = -1
	set_process(false)
	if _rebuild_result.has("timeline"):
		MatchRecipe.copy_notes(_rebuild_result["timeline"], match_log.timeline)
		_messages.clear()
		notes_status = ""
	else:
		notes_status = "no choices or rolls: %s" % str(_rebuild_result.get("problem", "the match couldn't be played again"))
	_rebuild_result = {}
	redraw()

func _wait_for_rebuild() -> void:
	if _rebuild_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_rebuild_task)
		_rebuild_task = -1
		_rebuild_result = {}

func _process(_delta: float) -> void:
	if _rebuild_task >= 0 and WorkerThreadPool.is_task_completed(_rebuild_task):
		finish_rebuild()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_for_rebuild()
	if what == NOTIFICATION_VISIBILITY_CHANGED and _stale and is_visible_in_tree():
		_redraw_now.call_deferred()

# --- menus -------------------------------------------------------------------

## Each attribute's values and their names, as the menus list them.
func choices(attribute: String) -> Dictionary:
	match attribute:
		"team":
			return {"a": match_log.team_name("a"), "b": match_log.team_name("b"), "": "Neither team"}
		"phase":
			return MatchLog.PHASES
		"type":
			return MatchLog.TYPES
		"outcome":
			return MatchLog.OUTCOMES
	var players := {}
	for player in match_log.players():
		players[player["key"]] = "%s (%s)" % [player["name"], match_log.team_name(str(player["team"]))]
	players[""] = "No one player"
	return players

func _fill_menus() -> void:
	for attribute in menus:
		var popup: PopupMenu = (menus[attribute] as MenuButton).get_popup()
		var wanted := choices(attribute)
		if popup.item_count == wanted.size() + FIRST_CHOICE + 1 and popup.get_meta("choices", {}) == wanted:
			continue
		popup.clear()
		popup.add_item("Show all", SHOW_ALL)
		popup.add_item("Mute all", MUTE_ALL)
		popup.add_separator()
		for value in wanted:
			popup.add_check_item(str(wanted[value]))
			popup.set_item_metadata(popup.item_count - 1, value)
		popup.set_meta("choices", wanted.duplicate())
		_tick_menu(attribute)

func _tick_menu(attribute: String) -> void:
	var button: MenuButton = menus[attribute]
	var popup := button.get_popup()
	var count := 0
	for i in range(FIRST_CHOICE + 1, popup.item_count):
		var muted := filter.is_muted(attribute, str(popup.get_item_metadata(i)))
		popup.set_item_checked(i, not muted)
		count += 1 if muted else 0
	button.text = "%s%s" % [MENU_TITLES[attribute], " (%d muted)" % count if count > 0 else ""]

func _on_menu_pressed(index: int, attribute: String) -> void:
	var popup: PopupMenu = (menus[attribute] as MenuButton).get_popup()
	if index == SHOW_ALL or index == MUTE_ALL:
		for value in choices(attribute):
			filter.set_muted(attribute, str(value), index == MUTE_ALL)
	else:
		filter.set_muted(attribute, str(popup.get_item_metadata(index)), popup.is_item_checked(index))
	_tick_menu(attribute)
	redraw()

func _build() -> void:
	custom_minimum_size = Vector2(380, 200)
	var style := StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.border_color = Color(0.2, 0.26, 0.25)
	style.set_border_width_all(1)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	add_child(column)
	var bar := HFlowContainer.new()
	column.add_child(bar)
	for attribute in MatchLog.Filter.ATTRIBUTES:
		var menu := MenuButton.new()
		menu.flat = false
		menu.focus_mode = Control.FOCUS_NONE
		menu.text = MENU_TITLES[attribute]
		menu.tooltip_text = "Mute or unmute messages by this"
		var popup := menu.get_popup()
		popup.hide_on_checkable_item_selection = false
		popup.hide_on_item_selection = false
		popup.index_pressed.connect(_on_menu_pressed.bind(attribute))
		menus[attribute] = menu
		bar.add_child(menu)
	for spec in [["Open steps", set_steps_open.bind(true), "Show the detail under every step of the open rallies"],
			["Close steps", set_steps_open.bind(false), "Hide the detail under every step"],
			["Latest", follow, "Go to the newest line and keep up with the match"],
			["Copy", func() -> void: DisplayServer.clipboard_set(shown_text()), "Copy the log as it is shown"]]:
		var button := Button.new()
		button.text = spec[0]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(spec[1])
		button.tooltip_text = spec[2]
		bar.add_child(button)
	var search_row := HBoxContainer.new()
	column.add_child(search_row)
	search_box = LineEdit.new()
	search_box.placeholder_text = "Search"
	search_box.clear_button_enabled = true
	search_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_box.text_changed.connect(set_search)
	search_box.text_submitted.connect(func(_text: String) -> void: search_box.release_focus())
	search_row.add_child(search_box)
	_status = Label.new()
	_status.add_theme_color_override("font_color", DIM)
	search_row.add_child(_status)
	_mono = SystemFont.new()
	_mono.font_names = PackedStringArray(["JetBrains Mono", "DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
	output = RichTextLabel.new()
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.selection_enabled = true
	output.context_menu_enabled = true
	output.tab_size = 2
	output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output.add_theme_font_override("normal_font", _mono)
	output.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	output.tooltip_text = "Click a line to open or close it. Positions are (x, z) in metres: x along the court from the net, z across it."
	output.meta_clicked.connect(toggle)
	output.gui_input.connect(func(input: InputEvent) -> void:
		# A click opens a line; only the wheel and touchpad scroll.
		if input is InputEventPanGesture or input is InputEventMouseButton and input.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_check_follow.call_deferred())
	output.get_v_scroll_bar().scrolling.connect(func() -> void: _check_follow.call_deferred())
	column.add_child(output)

## Back to the newest line.
func follow() -> void:
	_follow = true
	redraw()

## Scrolling away from the end stops the log following the match; scrolling back resumes it.
func _check_follow() -> void:
	var bar := output.get_v_scroll_bar()
	var at_end := bar.value + bar.page >= bar.max_value - 2.0
	if at_end != _follow:
		_follow = at_end
		redraw()
