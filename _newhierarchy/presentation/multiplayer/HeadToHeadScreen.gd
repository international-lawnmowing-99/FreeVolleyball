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

const TEXT := &"text.primary"
const DIM := &"text.secondary"
const HIGHLIGHT := &"accent"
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
	var background := UiKit.background()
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
	page.theme_type_variation = &"MarginPanel"
	add_child(page)
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	page.add_child(column)
	column.add_child(UiKit.label(tr("Head-to-head"), &"title", TEXT))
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
			_row(column, [_button(tr("Leave"), leave)])
		HeadToHeadSession.Phase.RESULT:
			_result_page(column)
	_status = null
	if session.phase != HeadToHeadSession.Phase.MATCH:
		# The match view shows its own.
		_status = UiKit.label(session.status, &"body", &"info")
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(_status)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# The kept controls off the current page would otherwise outlive the screen.
		for kept in [url_edit, name_edit, password_edit, code_edit, clock_spin, match_view, box_score]:
			if is_instance_valid(kept) and kept.get_parent() == null:
				kept.free()

func _connect_page(column: VBoxContainer) -> void:
	column.add_child(UiKit.label(tr("Play a match against another manager on a server."), &"body", DIM))
	_row(column, [UiKit.label(tr("Server"), &"body", TEXT), url_edit])
	var connect := _button(tr("Connect"), connect_pressed)
	connect.disabled = session.phase == HeadToHeadSession.Phase.CONNECTING
	_row(column, [connect, _button(tr("Back"), leave)])

func _lobby_page(column: VBoxContainer) -> void:
	column.add_child(UiKit.label("Connected to %s" % url_edit.text, &"body", DIM))
	column.add_child(UiKit.label(tr("Account"), &"heading", TEXT))
	if session.account != "":
		column.add_child(UiKit.label("Logged in as %s." % session.account, &"body", TEXT))
	else:
		column.add_child(UiKit.label(tr("Optional: the server keeps your account for ranked play later."), &"body", DIM))
		_row(column, [name_edit, password_edit, _button(tr("Log in"), login_pressed), _button(tr("Register"), register_pressed)])
	column.add_child(HSeparator.new())
	column.add_child(UiKit.label(tr("New match"), &"heading", TEXT))
	column.add_child(UiKit.label(tr("Make a match and give its code to your opponent. Between rallies each of you has the decision clock to make calls."), &"body", DIM))
	_row(column, [UiKit.label(tr("Decision clock"), &"body", TEXT), clock_spin, _button(tr("Create match"), create_pressed)])
	column.add_child(HSeparator.new())
	column.add_child(UiKit.label(tr("Join a match"), &"heading", TEXT))
	_row(column, [code_edit, _button(tr("Join"), join_pressed)])
	column.add_child(HSeparator.new())
	_row(column, [_button(tr("Disconnect"), leave)])

func _waiting_page(column: VBoxContainer) -> void:
	column.add_child(UiKit.label(tr("Your match's code"), &"heading", TEXT))
	var code := UiKit.label(session.room_code, &"display", TEXT)
	code.name = "RoomCode"
	column.add_child(code)
	column.add_child(UiKit.label(tr("Give it to your opponent. The match starts when they join."), &"body", DIM))
	_row(column, [_button(tr("Back to the lobby"), lobby_pressed)])

func _result_page(column: VBoxContainer) -> void:
	var names := session.timeline().team_names
	var us := session.slot()
	var them := "b" if us == "a" else "a"
	var ours := int(session.sets[0 if us == "a" else 1])
	var theirs := int(session.sets[1 if us == "a" else 0])
	column.add_child(UiKit.label("%s %d – %d %s" % [names.get(us, us), ours, theirs, names.get(them, them)], &"title", TEXT))
	column.add_child(UiKit.label("You won." if ours > theirs else "You lost.", &"heading", TEXT))
	if session.result != null:
		var scores: Array[String] = []
		for set_score in session.result.set_scores:
			scores.append("%d-%d" % [set_score.x, set_score.y] if us == "a" else "%d-%d" % [set_score.y, set_score.x])
		column.add_child(UiKit.label("Sets: " + ", ".join(scores), &"body", DIM))
		column.add_child(box_score)
		box_score.show_result(session.result)
	_row(column, [_button(tr("Back to the lobby"), lobby_pressed), _button(tr("Leave"), leave)])

func _row(column: VBoxContainer, controls: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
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

