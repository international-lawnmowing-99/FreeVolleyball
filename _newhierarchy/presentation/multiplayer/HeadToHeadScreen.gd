class_name HeadToHeadScreen
extends Control

## Head-to-head (N4): the title screen's way to a match against another manager on a server.
## One page at a time, following the session's phase:
## - **Connect:** the server's address (ws:// or wss://).
## - **Lobby:** an optional account (log in or register; the server keeps it), then make a
##   match (with its decision clock) or join one with the code the opponent gave you.
## - **Waiting:** the room's code, until the opponent joins.
## - **Match:** HeadToHeadMatchView, the court playing the streamed timeline.
## - **Result:** the sets, who won and the box score the server sent (BoxScoreView).
## The screen only reads the session and calls it; the session talks to the server.

signal cancelled

const BACKGROUND := Color(0.07, 0.08, 0.1)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
const DEFAULT_URL := "ws://127.0.0.1:8910"

var session := HeadToHeadSession.new()
var match_view: HeadToHeadMatchView
var box_score: BoxScoreView
## The fields people fill in, kept across pages.
var url_edit: LineEdit
var name_edit: LineEdit
var password_edit: LineEdit
var code_edit: LineEdit
var clock_spin: SpinBox
## The page showing, and the phase it was built for.
var page: Control
var shown_phase: int = -1
var _status: Label

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	url_edit = _edit(DEFAULT_URL, "ws://host:port")
	name_edit = _edit("", "account name")
	password_edit = _edit("", "password")
	password_edit.secret = true
	code_edit = _edit("", "room code")
	clock_spin = SpinBox.new()
	clock_spin.min_value = 5
	clock_spin.max_value = RoomManager.MAX_DECISION_CLOCK
	clock_spin.step = 1
	clock_spin.value = HeadToHeadSession.DEFAULT_DECISION_CLOCK
	clock_spin.suffix = "s"
	match_view = HeadToHeadMatchView.new()
	box_score = BoxScoreView.new()
	session.changed.connect(_on_changed)
	_show_phase()

func _process(_delta: float) -> void:
	poll()

## Polls the connection (the screen does it every frame; tests call it).
func poll() -> void:
	session.poll()
	if session.phase == HeadToHeadSession.Phase.MATCH:
		match_view.poll()
	if session.phase != shown_phase:
		_show_phase()

func connect_pressed() -> void:
	session.connect_to(url_edit.text.strip_edges())

func login_pressed() -> void:
	session.login(name_edit.text.strip_edges(), password_edit.text)

func register_pressed() -> void:
	session.register(name_edit.text.strip_edges(), password_edit.text)

func create_pressed() -> void:
	session.create_match(clock_spin.value)

func join_pressed() -> void:
	session.join_match(code_edit.text)

func lobby_pressed() -> void:
	session.back_to_lobby()
	_show_phase()

func leave() -> void:
	session.disconnect_from_server()
	cancelled.emit()

func _on_changed() -> void:
	if session.phase != shown_phase:
		_show_phase()
	elif _status != null:
		_status.text = session.status

## Builds the page for the session's phase.
func _show_phase() -> void:
	shown_phase = session.phase
	if page != null:
		# The kept controls outlive the page they were on.
		for kept in [url_edit, name_edit, password_edit, code_edit, clock_spin, match_view, box_score]:
			if kept.get_parent() != null:
				kept.get_parent().remove_child(kept)
		remove_child(page)
		page.queue_free()
	page = MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		page.add_theme_constant_override("margin_" + side, 24)
	add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	page.add_child(column)
	column.add_child(_label("Head-to-head", 28, HIGHLIGHT))
	match session.phase:
		HeadToHeadSession.Phase.OFFLINE, HeadToHeadSession.Phase.CONNECTING:
			_connect_page(column)
		HeadToHeadSession.Phase.LOBBY:
			_lobby_page(column)
		HeadToHeadSession.Phase.WAITING:
			_waiting_page(column)
		HeadToHeadSession.Phase.MATCH:
			column.add_child(match_view)
			match_view.show_session(session)
			_row(column, [_button("Leave", leave)])
		HeadToHeadSession.Phase.RESULT:
			_result_page(column)
	_status = null
	if session.phase != HeadToHeadSession.Phase.MATCH:
		# The match view shows its own.
		_status = _label(session.status, 14, HIGHLIGHT)
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(_status)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# The kept controls off the current page would otherwise outlive the screen.
		for kept in [url_edit, name_edit, password_edit, code_edit, clock_spin, match_view, box_score]:
			if is_instance_valid(kept) and kept.get_parent() == null:
				kept.free()

func _connect_page(column: VBoxContainer) -> void:
	column.add_child(_label("Play a match against another manager on a server.", 16, DIM))
	_row(column, [_label("Server", 16, TEXT), url_edit])
	var connect := _button("Connect", connect_pressed)
	connect.disabled = session.phase == HeadToHeadSession.Phase.CONNECTING
	_row(column, [connect, _button("Back", leave)])

func _lobby_page(column: VBoxContainer) -> void:
	column.add_child(_label("Connected to %s" % url_edit.text, 16, DIM))
	column.add_child(_label("Account", 20, TEXT))
	if session.account != "":
		column.add_child(_label("Logged in as %s." % session.account, 16, TEXT))
	else:
		column.add_child(_label("Optional: the server keeps your account for ranked play later.", 14, DIM))
		_row(column, [name_edit, password_edit, _button("Log in", login_pressed), _button("Register", register_pressed)])
	column.add_child(HSeparator.new())
	column.add_child(_label("New match", 20, TEXT))
	column.add_child(_label("Make a match and give its code to your opponent. Between rallies each of you has the decision clock to make calls.", 14, DIM))
	_row(column, [_label("Decision clock", 16, TEXT), clock_spin, _button("Create match", create_pressed)])
	column.add_child(HSeparator.new())
	column.add_child(_label("Join a match", 20, TEXT))
	_row(column, [code_edit, _button("Join", join_pressed)])
	column.add_child(HSeparator.new())
	_row(column, [_button("Disconnect", leave)])

func _waiting_page(column: VBoxContainer) -> void:
	column.add_child(_label("Your match's code", 20, TEXT))
	var code := _label(session.room_code, 44, HIGHLIGHT)
	code.name = "RoomCode"
	column.add_child(code)
	column.add_child(_label("Give it to your opponent. The match starts when they join.", 16, DIM))
	_row(column, [_button("Back to the lobby", lobby_pressed)])

func _result_page(column: VBoxContainer) -> void:
	var names := session.timeline().team_names
	var us := session.slot()
	var them := "b" if us == "a" else "a"
	var ours := int(session.sets[0 if us == "a" else 1])
	var theirs := int(session.sets[1 if us == "a" else 0])
	column.add_child(_label("%s %d – %d %s" % [names.get(us, us), ours, theirs, names.get(them, them)], 32, TEXT))
	column.add_child(_label("You won." if ours > theirs else "You lost.", 20, HIGHLIGHT))
	if session.result != null:
		var scores: Array[String] = []
		for set_score in session.result.set_scores:
			scores.append("%d-%d" % [set_score.x, set_score.y] if us == "a" else "%d-%d" % [set_score.y, set_score.x])
		column.add_child(_label("Sets: " + ", ".join(scores), 16, DIM))
		column.add_child(box_score)
		box_score.show_result(session.result)
	_row(column, [_button("Back to the lobby", lobby_pressed), _button("Leave", leave)])

func _row(column: VBoxContainer, controls: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for control in controls:
		row.add_child(control)
	column.add_child(row)
	return row

static func _edit(text: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(220, 0)
	return edit

static func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(120, 36)
	button.pressed.connect(action)
	return button

static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
