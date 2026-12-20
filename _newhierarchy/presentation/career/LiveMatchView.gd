class_name LiveMatchView
extends VBoxContainer

## The match day screen (R6; U4: docs/ui-design.md §6.11): the human club's match played a
## rally at a time, as a full-screen mode with four states in one frame. Pre-match: the
## opponent report (what the club has scouted), both sixes and the plan, "Start the match".
## Live: each rally is simulated, then played back on the 2D court; between rallies the
## decision rail (Timeout, Substitution, Tactics, Lineup, Stats) lights up, while a rally plays
## it is disabled ("Between rallies", decision 10). Set break: the set's summary and the next
## set's six on the Lineup panel, "Start set N". Full time: the result, the box score with its
## set filter and what it means (the table, injuries, gate takings, the board), and the way
## back (`left`).
##
## One score source: the scorebug (Scorebug), the ticker (MatchLog.ticker_line) and the court
## all show the moment being played back, never the sim's state ahead of it, and the stage,
## injuries and set's end are told only once the manager has watched them. Engine detail (the
## event line with coordinates, the R2c match log) is a developer overlay under "Show debug
## info" (UiKit.show_debug).
##
## The transport: Replay last rally, Pause/Play, the primary action (Start the match, Next
## rally, Start set N, Back to the club), speeds 1×, 2×, 4×, Skip to the next decision, Auto,
## Finish (the assistant plays the rest, after a confirmation). Keys: Space next rally (or
## pause while a rally plays), T timeout, S substitutions, [ and ] speed, R replay last rally.
## Compact and Medium: the rail is a bottom sheet over the court that rises between rallies;
## the scorebug is one line; in portrait a prompt asks to turn the device.
##
## It never changes the match itself: it asks the career loop to play and to pass on the
## manager's calls as plain MatchCommand data (AGENTS.md rules 4 and 5). The panels (R6.1:
## LiveLineupPanel, LiveSubstitutionPanel, LiveTacticsPanel; R6.2: the next set's six, double
## substitutions) only read the match and hand their calls to `_send`. Calls waiting for the
## next rally show as chips on the rail (withdrawing one is U4.1: the queue has no withdrawal).
##
## U12, the broadcast package (§8.14) so far: the court drawn from the broadcast camera
## (TimelineCourt2D.broadcast), the set-point or match-point tag on the court under the scorebug
## (SlantTag), the point-by-point chart with the rally and run chips on the rail
## (PointByPointChart), and the point graphic between rallies (PointGraphic), its words in the
## ticker too. All from BroadcastFacts at the moment played back.
##
## G0: `watch()` shows a match outside a career (the one-off game, a tournament): the calls go
## to the match as MatchCommands for the player's side, or, watching neutral, there are none.

signal finished(sim: MatchSimulation)
## The way back was taken: "Back to the club" at full time, or Leave (when `leave_text` is set).
signal left

enum Stage { PRE_MATCH, LIVE, SET_BREAK, FULL_TIME }

const TEXT := &"text.primary"
const DIM := &"text.secondary"
const HIGHLIGHT := &"accent"
## The decision rail's width beside the court.
const RAIL_WIDTH := 520.0
## The live speeds offered, as TimelinePlayer2D.SPEEDS indices (1×, 2×, 4×).
const SPEED_INDICES := [2, 3, 4]
const SPEED_NAMES := ["1×", "2×", "4×"]
## The rail's caption while a rally plays (decision 10).
const BETWEEN_RALLIES := "Between rallies"
## The bottom sheet's share of the body's height (Compact and Medium).
const SHEET_SHARE := 0.62

var loop: CareerLoop
var sim: MatchSimulation
## G0: whether the player coaches a side (false: watching a match outside a career).
var coaching: bool = true
## The human club's side in the match ("a" or "b").
var slot: String = ""
var stage: Stage = Stage.LIVE
var player: TimelinePlayer2D
var scorebug: Scorebug
var ticker: Label
var box_score: BoxScoreView
var auto: CheckBox
## R6.1: the panels, chosen by the rail's buttons.
var panels: PageStack
var lineup: LiveLineupPanel
var substitutions: LiveSubstitutionPanel
var tactics: LiveTacticsPanel
## The primary action's label at full time, and the Leave button's ("" for none).
var back_text := "Back to the club"
var leave_text := "":
	set(value):
		leave_text = value
		if _leave != null:
			_leave.text = value
			_leave.visible = value != ""
## Saves the career mid-match (the hub's save), or empty for no Save button.
var save_action: Callable:
	set(value):
		save_action = value
		if _save != null:
			_save.visible = value.is_valid()
var rail_buttons: Dictionary = {}
var chips: HFlowContainer
var _rail: PanelContainer
var _rail_caption: Label
var _rail_holder: Control
var _sheet_layer: Control
var _body: HBoxContainer
var _status: Label
var _next: Button
var _timeout: Button
var _finish: Button
var _stats: Button
var _pause: Button
var _replay: Button
var _skip: Button
var _leave: Button
var _save: Button
var _speed_buttons: Array[Button] = []
## The transport's controls for watching (hidden at full time).
var _watching_controls: Array[Control] = []
var _speed := 0
var _pre: VBoxContainer
var _break: VBoxContainer
var _full: VBoxContainer
var _rotate: CenterContainer
var _layout_class: int = UiLayout.LayoutClass.EXPANDED
## The calls hidden when only watching.
var _calls_rows: Array[Control] = []
## Told once the rally that caused it has been watched (an injury, a set's end).
var _after_rally := ""
var _finished_early := false
var _was_between := true
## Career only: the two clubs and the human club's ledger length when the match began.
var _club_id := ""
var _opponent_id := ""
var _ledger_from := 0
## The ticker's source (R2c's messages; its own, as the log panel reads its copy on a thread).
var _log := MatchLog.new()
## U7: the world to find a match's clubs in outside a career (the one-off game, a tournament);
## a career's own world otherwise. Null: the default team colours.
var world: SimulationWorldState
## U7: the two sides' crest recipes and names for the scorebug, [a, b].
var _crests: Array = [{}, {}]
## U12: the broadcast package (see the top).
var momentum: PointByPointChart
var point_tag: SlantTag
var point_graphic: PointGraphic
## The point event whose graphic has been shown (-1: none yet), and point stories by event index.
var _graphic_point := -1
var _stories := {}
var _names := {}

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_type_variation = &"VBox"
	scorebug = Scorebug.new()
	add_child(scorebug)
	var body_holder := Control.new()
	body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_holder.clip_contents = true
	add_child(body_holder)
	_body = HBoxContainer.new()
	_body.theme_type_variation = &"HBox"
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body_holder.add_child(_body)
	_sheet_layer = Control.new()
	_sheet_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_holder.add_child(_sheet_layer)
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(centre)
	player = TimelinePlayer2D.new()
	player.size_flags_vertical = Control.SIZE_EXPAND_FILL
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player.set_live(true)
	player.refreshed.connect(_on_playback)
	centre.add_child(player)
	_build_broadcast_layer()
	_pre = _stage_card(centre, true)
	_break = _stage_card(centre, false)
	_full = _stage_card(centre, false)
	box_score = BoxScoreView.new()
	box_score.visible = false
	centre.add_child(box_score)
	_build_rail()
	_body.add_child(_rail)
	ticker = UiKit.label("", &"body", TEXT)
	ticker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(ticker)
	add_child(_build_transport())
	_rotate = CenterContainer.new()
	_rotate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rotate.top_level = true
	_rotate.visible = false
	var turn := PanelContainer.new()
	turn.theme_type_variation = &"PanelSheet"
	turn.add_child(UiKit.label(tr("Turn your device sideways to watch the match."), &"heading", TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	_rotate.add_child(turn)
	add_child(_rotate)
	resized.connect(_check_orientation)
	show_panels(true)

## A stage's card in the court's place: scrolling and filling the height (pre-match), or
## as tall as its text with the box score under it (set break, full time).
static func _stage_card(parent: Control, scrolls: bool) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not scrolls:
		column.visible = false
		var holder := MarginContainer.new()
		holder.visible = false
		holder.add_child(column)
		column.visible = true
		parent.add_child(holder)
		return column
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.visible = false
	parent.add_child(scroll)
	scroll.add_child(column)
	return column

func _build_rail() -> void:
	_rail = PanelContainer.new()
	_rail.theme_type_variation = &"PanelBar"
	_rail.custom_minimum_size = Vector2(RAIL_WIDTH, 0)
	var column := VBoxContainer.new()
	_rail.add_child(column)
	_rail_caption = UiKit.label("", &"label")
	column.add_child(_rail_caption)
	var buttons := HFlowContainer.new()
	column.add_child(buttons)
	for spec in [[&"timeout", "Timeout", "Call a timeout before the next rally (T)"],
			[&"substitution", "Substitution", "Who comes off and who comes on (S)"],
			[&"tactics", "Tactics", "The system and every in-match tactic, by phase"],
			[&"lineup", "Lineup", "The six in their rotation, the liberos and the bench; between sets, the next set's six"],
			[&"stats", "Stats", "The box score so far"]]:
		var button := UiButton.secondary(tr(spec[1]))
		button.tooltip_text = tr(spec[2])
		buttons.add_child(button)
		rail_buttons[spec[0]] = button
		if spec[0] != &"stats":
			_calls_rows.append(button)
	_timeout = rail_buttons[&"timeout"]
	_timeout.pressed.connect(call_timeout)
	rail_buttons[&"substitution"].pressed.connect(open_panel.bind("Substitutions"))
	rail_buttons[&"tactics"].pressed.connect(open_panel.bind("Tactics"))
	rail_buttons[&"lineup"].pressed.connect(open_panel.bind("Lineup"))
	_stats = rail_buttons[&"stats"]
	_stats.toggle_mode = true
	_stats.toggled.connect(func(_on: bool) -> void: refresh())
	chips = HFlowContainer.new()
	column.add_child(chips)
	momentum = PointByPointChart.new()
	column.add_child(momentum)
	_status = UiKit.label("", &"body", &"info")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	panels = PageStack.new()
	panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(panels)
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

## U12: the graphics over the court: the set-point tag top left (under the scorebug) and the
## point graphic's lower third.
func _build_broadcast_layer() -> void:
	var court := player.court
	point_tag = SlantTag.new()
	point_tag.visible = false
	point_tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	point_tag.position = Vector2(ThemeTokens.space(3), ThemeTokens.space(3))
	court.add_child(point_tag)
	point_graphic = PointGraphic.new()
	point_graphic.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	point_graphic.grow_vertical = Control.GROW_DIRECTION_BEGIN
	point_graphic.offset_left = ThemeTokens.space(4)
	point_graphic.offset_right = -ThemeTokens.space(8)
	point_graphic.offset_bottom = -ThemeTokens.space(4)
	court.add_child(point_graphic)

func _build_transport() -> Control:
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBox"
	_replay = UiButton.quiet(tr("Replay last rally"), replay_last_rally)
	_replay.tooltip_text = tr("Watch the last rally again (R)")
	row.add_child(_replay)
	_pause = UiButton.secondary(tr("Pause"), toggle_pause)
	_pause.custom_minimum_size.x = 90
	row.add_child(_pause)
	_next = UiButton.primary(tr("Next rally"), primary_action)
	_next.tooltip_text = tr("Play the next rally (Space)")
	row.add_child(_next)
	var speeds := HBoxContainer.new()
	var group := ButtonGroup.new()
	for i in range(SPEED_NAMES.size()):
		var button := UiButton.make(SPEED_NAMES[i], UiButton.Kind.SECONDARY, set_speed.bind(i))
		button.theme_type_variation = &"ButtonSegment"
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = tr("Playback speed ([ and ])")
		speeds.add_child(button)
		_speed_buttons.append(button)
	row.add_child(speeds)
	_skip = UiButton.quiet(tr("Skip to next decision"), skip_to_decision)
	_skip.tooltip_text = tr("Jump to the end of the rally being played")
	row.add_child(_skip)
	auto = CheckBox.new()
	auto.text = tr("Auto")
	auto.tooltip_text = tr("Play rally after rally until you pause; it stops at each set's end")
	row.add_child(auto)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_save = UiButton.quiet(tr("Save"), func() -> void: save_action.call())
	_save.visible = false
	row.add_child(_save)
	_leave = UiButton.quiet("", func() -> void: left.emit())
	_leave.visible = false
	row.add_child(_leave)
	_watching_controls.assign([_replay, _pause, speeds, _skip, auto])
	_finish = UiButton.secondary(tr("Finish"), ask_finish)
	_finish.tooltip_text = tr("Let your assistant coach the rest; you see the result")
	row.add_child(_finish)
	set_speed(0)
	return row

func _ready() -> void:
	UiLayout.watch(self).layout_class_changed.connect(apply_layout)
	apply_layout(UiLayout.layout_class(self))

## Compact and Medium: the rail becomes a bottom sheet over the court and the scorebug one line.
func apply_layout(layout_class: int) -> void:
	_layout_class = layout_class
	var narrow := layout_class < UiLayout.LayoutClass.EXPANDED
	scorebug.compact = narrow
	var parent: Node = _sheet_layer if narrow else _body
	if _rail.get_parent() != parent:
		_rail.get_parent().remove_child(_rail)
		parent.add_child(_rail)
	if narrow:
		_rail.theme_type_variation = &"PanelSheet"
		_rail.custom_minimum_size = Vector2.ZERO
		_rail.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rail.anchor_top = 1.0 - SHEET_SHARE
		_rail.offset_left = 0.0
		_rail.offset_right = 0.0
		_rail.offset_top = 0.0
		_rail.offset_bottom = 0.0
	else:
		_rail.theme_type_variation = &"PanelBar"
		_rail.custom_minimum_size = Vector2(RAIL_WIDTH, 0)
	_check_orientation()
	_update_controls()

func _check_orientation() -> void:
	_rotate.visible = _layout_class == UiLayout.LayoutClass.COMPACT and size.y > size.x
	if _rotate.visible:
		_rotate.size = get_viewport_rect().size if is_inside_tree() else size

## Shows or hides the panels on the rail (only while coaching). The match log, a developer
## view, shows only under "Show debug info".
func show_panels(on: bool) -> void:
	panels.visible = on and coaching
	player.show_debug(UiKit.show_debug)
	if panels.visible and sim != null:
		for panel in [lineup, substitutions, tactics]:
			panel.refresh()

## Opens a panel by name ("Lineup", "Substitutions", "Tactics").
func open_panel(panel_name: String) -> void:
	point_graphic.dismiss()
	show_panels(true)
	for child in panels.get_children():
		if child.name == panel_name:
			panels.current_tab = child.get_index()

## Starts watching the career's waiting match day. Returns false if there is none.
func start(career: CareerLoop) -> bool:
	loop = career
	_learn_clubs()
	return _show_match(loop.begin_match_day(), "")

## P1: picks up the match a loaded save held half-played, at the rally it had reached.
## Returns false if the save held none.
func resume(career: CareerLoop) -> bool:
	loop = career
	_learn_clubs()
	if not _show_match(loop.resume_match_day(), "Your match, resumed."):
		return false
	player.controller.seek(player.controller.end_time())
	player.refresh()
	return true

func _learn_clubs() -> void:
	var data := loop.match_day()
	if data.is_empty():
		return
	_club_id = str(data["home"]) if loop.human_clubs.has(data["home"]) else str(data["away"])
	_opponent_id = str(data["away"] if _club_id == str(data["home"]) else data["home"])
	var club := loop._club(_club_id)
	_ledger_from = club.ledger.size() if club != null else 0

## G0: shows a match outside a career. `human_slot` ("a", "b") is the side the player coaches;
## "" only watches (the scoreline reads from the home side, and there are no calls).
func watch(match_sim: MatchSimulation, human_slot: String, message: String = "") -> bool:
	loop = null
	coaching = human_slot != ""
	for control in _calls_rows:
		control.visible = coaching
	show_panels(coaching)
	return _show_match(match_sim, message, human_slot if coaching else "a")

func _show_match(match_sim: MatchSimulation, message: String, human_slot: String = "") -> bool:
	sim = match_sim
	if sim == null:
		return false
	slot = loop.human_slot(sim) if loop != null else human_slot
	_apply_identity()
	player.set_timeline(sim.timeline)
	player.court.net_height = sim.rules.net_height
	_log.set_timeline(sim.timeline)
	_graphic_point = -1
	_stories.clear()
	_names = BroadcastFacts.names_of(sim.timeline)
	point_graphic.dismiss()
	_stats.set_pressed_no_signal(false)
	_finished_early = false
	_after_rally = ""
	_status.text = message
	lineup.absent = SquadView.suspended_names(loop, sim.match_data_for_slot(slot).team) if slot != "" else ([] as Array[String])
	for panel in [lineup, substitutions, tactics]:
		panel.show_match(sim, slot)
	if coaching:
		open_panel("Lineup")
	stage = Stage.LIVE
	refresh()
	return true

## The primary action, as its label says: start the match, play the next rally, start the
## next set, or (full time) go back.
func primary_action() -> void:
	if stage == Stage.FULL_TIME:
		left.emit()
	else:
		next_rally()

## Plays the next rally and starts its playback from where the last one ended.
func next_rally() -> void:
	if sim == null or sim.match_over:
		return
	var from := player.controller.end_time()
	var set_before := sim.current_set_number()
	sim.play_point()
	_log.learn()
	_names = BroadcastFacts.names_of(sim.timeline)
	player.timeline_grew()
	player.controller.seek(from)
	player.controller.play()
	_after_rally = _injury_text()
	if sim.match_over:
		_end()
	elif sim.command_queue.at_set_break and coaching:
		# R6.2: a set has just ended. "Auto" stops here, so the manager can choose the next
		# set's six (and libero) before it starts; it is told once the rally has been seen.
		auto.button_pressed = false
		_after_rally = ("%s\n" % _after_rally if _after_rally != "" else "") + \
			"Set %d over. Choose the next set's six below, or play on with last set's." % set_before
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
	point_graphic.dismiss()
	_send(MatchCommand.timeout(slot, "manager").to_dict(), "Timeout called for the next break.")

## Finish, after a confirmation that says what it does (§6.11).
func ask_finish() -> void:
	ConfirmDialog.ask(self, tr("Let your assistant finish the match?"),
		tr("Your assistant plays the rest of the match and makes the calls; you see the result."),
		tr("Let the assistant finish"), finish, false, _finish)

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
		_log.learn()
		player.timeline_grew()
		_end(false)
	_finished_early = true
	auto.button_pressed = false
	player.controller.seek(player.controller.end_time())
	player.refresh()
	refresh()

func toggle_pause() -> void:
	var controller := player.controller
	if controller.playing:
		controller.pause()
	elif not between_rallies():
		controller.play()
	player.refresh()
	_update_controls()

## Jumps to the end of the rally being played: the next decision.
func skip_to_decision() -> void:
	player.controller.seek(player.controller.end_time())
	player.controller.pause()
	player.refresh()
	refresh()

func replay_last_rally() -> void:
	player.replay_last_rally()
	refresh()

## Speed `index` of SPEED_NAMES.
func set_speed(index: int) -> void:
	_speed = clampi(index, 0, SPEED_INDICES.size() - 1)
	_speed_buttons[_speed].set_pressed_no_signal(true)
	player.set_speed_index(SPEED_INDICES[_speed])

## Whether the playback has caught up with the match: nothing is left to watch, so the
## manager's calls are open (decision 10).
func between_rallies() -> bool:
	return player.controller.time >= player.controller.end_time() - 0.0001

func _process(_delta: float) -> void:
	if sim == null:
		return
	if not sim.match_over and auto.button_pressed and not player.controller.playing:
		next_rally()
	var between := between_rallies()
	if between != _was_between:
		_was_between = between
		refresh()

## U7: the two sides' club colours (told apart when close, ClubTokens.match_colours) for the
## court, the scorebug and the log, and their crests for the scorebug.
func _apply_identity() -> void:
	var in_world := loop.world if loop != null else world
	var teams := [sim.match_data_for_slot("a").team, sim.match_data_for_slot("b").team]
	var tokens := [ClubTokens.for_team(in_world, teams[0]), ClubTokens.for_team(in_world, teams[1])]
	var colours := ClubTokens.match_colours(tokens[0], tokens[1])
	var known: bool = tokens[0] != ClubTokens.neutral() or tokens[1] != ClubTokens.neutral()
	TimelineCourt2D.match_colours = {"a": colours[0], "b": colours[1]} if known else {}
	for i in range(2):
		var club := ClubTokens.club_of(in_world, teams[i])
		_crests[i] = club.identity.crest if club != null and club.identity != null else {}

func _exit_tree() -> void:
	TimelineCourt2D.match_colours = {}

## The moment shown moved: the scorebug and the ticker follow it.
func _on_playback() -> void:
	if sim == null:
		return
	var state := player.last_state
	var index := player.controller.current_index()
	var shown := Scorebug.state_at(sim.timeline, index, state.get("score", [0, 0]), int(state.get("set", 1)), sim.rules)
	shown["crests"] = _crests
	scorebug.show_state(shown)
	ticker.text = _ticker_text(index)
	_show_broadcast(index, state)

## U12: the tag, the chart and the point graphic for the moment at event `index` (`state` as
## played back), never ahead of it.
func _show_broadcast(index: int, state: Dictionary) -> void:
	var set_number := int(state.get("set", 1))
	var between := between_rallies()
	var colours := {"a": TimelineCourt2D.team_colour("a"), "b": TimelineCourt2D.team_colour("b")}
	var codes_list: Array = scorebug.state.get("codes", ["a", "b"])
	var codes := {"a": str(codes_list[0]), "b": str(codes_list[1])}
	var points := BroadcastFacts.set_points(sim.timeline, index, set_number)
	var rally := BroadcastFacts.last_rally(sim.timeline, index) if between else {}
	if not rally.is_empty() and BroadcastFacts.set_at(sim.timeline, int(rally["point"])) != set_number:
		rally = {}
	momentum.show_points(set_number, points, slot if coaching and slot != "" else "a", colours, codes, rally,
		BroadcastFacts.current_run(points))
	var tag := BroadcastFacts.point_tag(sim.rules, set_number, state.get("score", [0, 0]),
		BroadcastFacts.sets_before(sim.timeline, index, set_number))
	point_tag.visible = not tag.is_empty() and stage == Stage.LIVE
	if point_tag.visible:
		var side := str(tag["slot"])
		var words := {"set": tr("Set point"), "match": tr("Match point"), "set_won": tr("Set %d to %s") % [set_number, codes[side]],
			"match_won": tr("Match to %s") % codes[side]}
		point_tag.set_text(str(words[str(tag["kind"])]))
		point_tag.set_fill(colours[side])
	if not between or stage != Stage.LIVE:
		point_graphic.dismiss()
		return
	if rally.is_empty() or int(rally["point"]) == _graphic_point:
		return
	_graphic_point = int(rally["point"])
	var story := _story(_graphic_point)
	if str(story["tag"]) == "":
		return
	var actor := str(story["actor"])
	var numbers := BroadcastFacts.featured_numbers(str(story["tag"]), BroadcastFacts.player_numbers(sim.timeline, index, actor))
	point_graphic.show_point(story, str(_names.get(actor, actor)), int(player.court.numbers.get(actor, 0)), numbers,
		colours.get(str(story["team"]), Color.GRAY))

## How the point at event `point_index` was won (cached: the timeline before it never changes).
func _story(point_index: int) -> Dictionary:
	if not _stories.has(point_index):
		_stories[point_index] = BroadcastFacts.point_story(sim.timeline, point_index, _names)
	return _stories[point_index]

## The point graphic's words for the ticker: "Kill: Rossi, hit hard from zone 4 · 68 km/h", or
## the error's line, or "" for a point without a story.
func point_words(point_index: int) -> String:
	var story := _story(point_index)
	var tag := str(story["tag"])
	if tag == "":
		return ""
	if tag == BroadcastFacts.ERROR:
		return str(story["how"])
	var who := str(_names.get(str(story["actor"]), ""))
	var surname := who.split(" ", false)[-1] if who != "" else ""
	return "%s: %s, %s" % [tr(tag), surname, str(story["how"]).left(1).to_lower() + str(story["how"]).substr(1)]

## The latest line the ticker has for events up to `index`.
func _ticker_text(index: int) -> String:
	for i in range(mini(index, sim.timeline.events.size() - 1), -1, -1):
		var line := _log.ticker_line(i)
		if line != "":
			if sim.timeline.events[i].type == "point":
				var words := point_words(i)
				if words != "":
					return "%s — %s" % [words, line]
			return line
	return tr("Before the match")

func _stage_now() -> Stage:
	if sim == null:
		return Stage.LIVE
	var caught_up := between_rallies()
	if sim.match_over and (caught_up or _finished_early):
		return Stage.FULL_TIME
	if sim.rally_number == 0:
		return Stage.PRE_MATCH
	if sim.command_queue.at_set_break and caught_up and not sim.match_over:
		return Stage.SET_BREAK
	return Stage.LIVE

func refresh() -> void:
	if sim == null:
		return
	var was := stage
	stage = _stage_now()
	if between_rallies() and _after_rally != "":
		_status.text = _after_rally
		_after_rally = ""
	if stage != was:
		_enter_stage()
	player.visible = stage == Stage.LIVE
	_pre.get_parent().visible = stage == Stage.PRE_MATCH
	_break.get_parent().visible = stage == Stage.SET_BREAK
	_full.get_parent().visible = stage == Stage.FULL_TIME
	var show_box := (stage == Stage.LIVE and _stats.button_pressed) or stage in [Stage.SET_BREAK, Stage.FULL_TIME]
	if show_box:
		box_score.show_match(sim)
		if stage == Stage.SET_BREAK:
			box_score.select_set(sim.score.previous_set_scores.size())
	box_score.visible = show_box
	if panels.visible:
		for panel in [lineup, substitutions, tactics]:
			panel.refresh()
	_on_playback()
	_update_controls()

func _enter_stage() -> void:
	match stage:
		Stage.PRE_MATCH:
			_fill_pre_match()
		Stage.SET_BREAK:
			_fill_set_break()
			if coaching:
				open_panel("Lineup")
		Stage.FULL_TIME:
			_fill_full_time()
			box_score.select_set(0)

## The rail, the chips and the transport for the stage and whether a rally plays.
func _update_controls() -> void:
	if sim == null or _next == null:
		return
	var between := between_rallies()
	var open := between and not sim.match_over
	var narrow := _layout_class < UiLayout.LayoutClass.EXPANDED
	_rail.visible = stage != Stage.FULL_TIME and (not narrow or open)
	_rail_caption.text = (tr("Your calls before the next rally") if coaching else tr("Watching")) if open else tr(BETWEEN_RALLIES)
	for id in rail_buttons:
		var button: Button = rail_buttons[id]
		if id == &"stats" or open:
			UiButton.disable_with_reason(button, "")
		else:
			UiButton.disable_with_reason(button, tr(BETWEEN_RALLIES) if not sim.match_over else tr("The match is over"))
	(rail_buttons[&"lineup"] as Button).text = tr("Next set's six") if sim.command_queue.at_set_break and open else tr("Lineup")
	panels.modulate.a = 1.0 if open else 0.5
	_fill_chips()
	match stage:
		Stage.PRE_MATCH:
			_next.text = tr("Start the match")
		Stage.SET_BREAK:
			_next.text = tr("Start set %d") % sim.current_set_number()
		Stage.FULL_TIME:
			_next.text = tr(back_text)
		_:
			_next.text = tr("Next rally")
	UiButton.set_kind(_next, UiButton.Kind.PRIMARY if between or stage == Stage.FULL_TIME else UiButton.Kind.SECONDARY)
	_next.disabled = sim.match_over and stage != Stage.FULL_TIME
	var playing := player.controller.playing and not between
	_pause.text = tr("Pause") if playing else tr("Play")
	_pause.disabled = between
	_replay.disabled = not between or sim.rally_number == 0 or stage == Stage.FULL_TIME
	_skip.disabled = between
	_finish.visible = stage != Stage.FULL_TIME
	for control in _watching_controls:
		control.visible = stage != Stage.FULL_TIME and (control not in [_replay, _skip] or not narrow or _layout_class == UiLayout.LayoutClass.MEDIUM)
	_finish.disabled = sim.match_over
	auto.disabled = sim.match_over
	if open and stage == Stage.LIVE and is_inside_tree():
		# Nothing may have the focus (the engine refuses a null here since 4.8).
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused == null or not _rail.is_ancestor_of(focused):
			_next.grab_focus.call_deferred()

## The calls waiting for the next rally, as chips (§9.2). Withdrawing one needs the command
## queue to take it back, which it can't yet (U4.1).
func _fill_chips() -> void:
	for child in chips.get_children():
		chips.remove_child(child)
		child.queue_free()
	if sim == null or slot == "" or not coaching:
		return
	for command in sim.command_queue.pending:
		if command.team_slot != slot:
			continue
		var chip := PanelContainer.new()
		chip.theme_type_variation = &"PanelInset"
		chip.add_child(UiKit.label(call_text(command), &"label", HIGHLIGHT))
		chip.tooltip_text = tr("Called: it applies before the next rally")
		chips.add_child(chip)

## A call as its chip says it: "Timeout", "Rossi for Balak", "Tactics: block", "Next set's six".
func call_text(command: MatchCommand) -> String:
	var data := sim.match_data_for_slot(command.team_slot)
	match command.type:
		MatchCommand.Type.TIMEOUT:
			return tr("Timeout")
		MatchCommand.Type.SUBSTITUTION:
			var swaps: Array[String] = []
			for i in range(mini(command.players_in.size(), command.players_out.size())):
				swaps.append("%s for %s" % [_surname(data, command.players_in[i]), _surname(data, command.players_out[i])])
			return ", ".join(swaps)
		MatchCommand.Type.TACTIC_CHANGE:
			return "%s: %s" % [tr("Tactics"), RallyTrace.plain(command.tactic_key)]
		MatchCommand.Type.LIBERO_CHANGE:
			return "%s: %s" % [tr("Libero"), _surname(data, command.libero)]
		MatchCommand.Type.SET_LINEUP:
			return tr("Next set's six")
	return RallyTrace.plain(str(MatchCommand.Type.keys()[command.type])).capitalize()

static func _surname(data: TeamMatchData, key: String) -> String:
	var athlete := data.find_athlete(key) if data != null else null
	return athlete.last_name if athlete != null else key

## Pre-match: the opponent report, both sixes, the plan for this opponent.
func _fill_pre_match() -> void:
	_clear(_pre)
	var ours := sim.match_data_for_slot(slot)
	var theirs := sim.match_data_for_slot(MatchSimulation.other_slot(slot))
	_pre.add_child(UiKit.label("%s v %s" % [sim.timeline.team_names.get("a", ""), sim.timeline.team_names.get("b", "")], &"title", TEXT))
	if loop != null:
		var data := loop.match_day()
		if not data.is_empty():
			_pre.add_child(UiKit.label("%s · %s" % [Fmt.date_long(loop.current_day()), HomeView.competition_title(loop, str(data["competition"]))], &"body", DIM))
		_pre.add_child(UiKit.label(tr("The opponent"), &"heading", TEXT))
		_pre.add_child(_wrapped(opponent_report()))
	var sixes := HBoxContainer.new()
	sixes.theme_type_variation = &"HBoxLoose"
	_pre.add_child(sixes)
	for data in ([ours, theirs] if coaching else [sim.match_data_for_slot("a"), sim.match_data_for_slot("b")]):
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(UiKit.label(data.team.team_name, &"heading", TEXT))
		for i in range(data.court_players.size()):
			var athlete: AthleteData = data.court_players[i]
			var report := ""
			if loop != null and data == theirs:
				report = Scouting.summary(loop.scouting.report_for(athlete.athlete_id))
			column.add_child(_wrapped("P%d  %s, %s%s" % [i + 1, LiveLineupPanel.short_name(athlete), LiveLineupPanel.role_name(data, athlete),
				("\n     " + report) if report != "" else ""]))
		if data.acting_libero != null:
			column.add_child(_wrapped("%s  %s" % [tr("Libero"), LiveLineupPanel.short_name(data.acting_libero)]))
		sixes.add_child(column)
	if coaching:
		_pre.add_child(UiKit.label(tr("The plan"), &"heading", TEXT))
		var system := RoleResolver.system_for(ours)
		_pre.add_child(_wrapped("%s: %s. %s serves first.%s" % [tr("System"), system.display_name if system != null else "?",
			LiveLineupPanel.short_name(ours.court_players[0]) if not ours.court_players.is_empty() else "?",
			" " + tr("Change the six and the rotation on the Lineup panel before the start.")]))

## What the club knows of the opponent: its league place and form, and whether the scouts
## follow it (the players' scouted figures are beside their names).
func opponent_report() -> String:
	if loop == null or _opponent_id == "":
		return ""
	var lines: Array[String] = []
	var row := OfficeAgenda.table_row(loop, _opponent_id)
	if not row.is_empty():
		lines.append("%s in the league: played %d, won %d, lost %d." % [Fmt.ordinal(int(row["rank"])), int(row["played"]), int(row["wins"]), int(row["losses"])])
	var form := OfficeAgenda.form(loop, _opponent_id)
	if not form.is_empty():
		lines.append("Form: %s." % HomeView.form_text(form))
	lines.append("Your scouts follow them." if loop.scouting.assignments.has(_opponent_id) else
		"Your scouts don't follow them: what you know is from matches your staff watched.")
	return " ".join(lines)

## Set break: the set's score, how it went, and (on the rail) the next set's six.
func _fill_set_break() -> void:
	_clear(_break)
	var number := sim.score.previous_set_scores.size()
	var scores: Dictionary = sim.score.previous_set_scores[number - 1]
	var a := int(scores[sim.team_a])
	var b := int(scores[sim.team_b])
	var names := sim.timeline.team_names
	_break.add_child(UiKit.label("Set %d to %s, %d–%d" % [number, names["a"] if a > b else names["b"], maxi(a, b), mini(a, b)], &"title", TEXT))
	_break.add_child(_wrapped(set_story(number)))
	_break.add_child(UiKit.label(tr("The set's box score is below; choose the next set's six on the rail."), &"body", DIM))

## How set `number` went, from the timeline: the score at 8 and 16 and the longest run.
func set_story(number: int) -> String:
	var marks: Array[String] = []
	var run := 0
	var run_team := ""
	var best := 0
	var best_team := ""
	var next_mark := 8
	for event in sim.timeline.events:
		if event.type != "point" or event.set_number != number:
			continue
		var after: Array = event.details.get("score_after", event.score)
		if maxi(int(after[0]), int(after[1])) >= next_mark and next_mark <= 16:
			marks.append("%d–%d at %d" % [int(after[0]), int(after[1]), next_mark])
			next_mark += 8
		run = run + 1 if event.team == run_team else 1
		run_team = event.team
		if run > best:
			best = run
			best_team = run_team
	var text := "%s: %s." % [tr("On the way"), ", ".join(marks)] if not marks.is_empty() else ""
	if best > 1:
		text += " %s %d points in a row for %s." % [tr("Longest run:"), best, sim.timeline.team_names.get(best_team, best_team)]
	return text.strip_edges()

## Full time: the result, and in a career what it means.
func _fill_full_time() -> void:
	_clear(_full)
	var names := sim.timeline.team_names
	var sets_a := int(sim.score.sets_won[sim.team_a])
	var sets_b := int(sim.score.sets_won[sim.team_b])
	_full.add_child(UiKit.label("%s %d–%d %s" % [names["a"], sets_a, sets_b, names["b"]], &"title", TEXT))
	var set_scores: Array[String] = []
	for scores in sim.score.previous_set_scores:
		set_scores.append("%d–%d" % [int(scores[sim.team_a]), int(scores[sim.team_b])])
	_full.add_child(UiKit.label(", ".join(set_scores), &"body", DIM))
	if coaching:
		var won := (sets_a > sets_b) == (slot == "a")
		_full.add_child(UiKit.label(tr("A win.") if won else tr("A defeat."), &"heading", &"positive" if won else &"negative"))
	var meaning := what_it_means()
	if not meaning.is_empty():
		_full.add_child(UiKit.label(tr("What it means"), &"heading", TEXT))
		for line in meaning:
			_full.add_child(_wrapped(line))

## Full time's "what it means": the table after the match, injuries and niggles, the gate
## takings and the board's view, from what the career has (empty outside one).
func what_it_means() -> Array[String]:
	var lines: Array[String] = []
	if sim == null or not coaching:
		return lines
	var data := sim.match_data_for_slot(slot)
	var hurt := {}
	for injury in sim.injuries:
		if str(injury["team"]) == slot:
			var key := str(injury["athlete"])
			if not hurt.has(key) or int(injury["days"]) > int(hurt[key]["days"]):
				hurt[key] = injury
	for key in hurt:
		var days := int(hurt[key]["days"])
		lines.append("%s is injured (%s): out for %d day%s." % [_surname(data, key), str(hurt[key]["injury"]).replace("_", " "), days, "" if days == 1 else "s"])
	for key in sim.niggle_worsened:
		if data.find_athlete(str(key)) != null:
			lines.append("%s's niggle got worse." % _surname(data, str(key)))
	if hurt.is_empty() and lines.is_empty():
		lines.append(tr("Nobody was hurt."))
	if loop == null or _club_id == "":
		return lines
	var row := OfficeAgenda.table_row(loop, _club_id)
	if not row.is_empty():
		lines.push_front("%s in the league: played %d, won %d, lost %d, %d points." % [Fmt.ordinal(int(row["rank"])),
			int(row["played"]), int(row["wins"]), int(row["losses"]), int(row["match_points"])])
	var club := loop._club(_club_id)
	if club != null:
		for i in range(mini(_ledger_from, club.ledger.size()), club.ledger.size()):
			var entry: Dictionary = club.ledger[i]
			if str(entry["reason"]) == Ledger.GATE:
				lines.append("Gate takings: %s (%s)." % [Fmt.money(float(entry["amount"])), str(entry.get("note", ""))])
		lines.append(ClubView.board_text(loop, club) + ".")
	return lines

static func _wrapped(text: String) -> Label:
	var label := UiKit.label(text, &"body", TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

## Space next rally (or pause while one plays), T timeout, S substitutions, [ ] speed, R replay.
func _unhandled_key_input(input: InputEvent) -> void:
	var key := input as InputEventKey
	if key == null or not key.pressed or key.echo or sim == null or (is_inside_tree() and not is_visible_in_tree()):
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var open := between_rallies() and not sim.match_over
	match key.keycode:
		KEY_SPACE:
			if between_rallies() or stage == Stage.FULL_TIME:
				primary_action()
			else:
				toggle_pause()
		KEY_T:
			if open and coaching:
				call_timeout()
		KEY_S:
			if open and coaching:
				open_panel("Substitutions")
		KEY_BRACKETLEFT:
			set_speed(_speed - 1)
		KEY_BRACKETRIGHT:
			set_speed(_speed + 1)
		KEY_R:
			if between_rallies():
				replay_last_rally()
		_:
			return
	if is_inside_tree():
		get_viewport().set_input_as_handled()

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
	_fill_chips()
	return problem

func _end(record: bool = true) -> void:
	if record and loop != null:
		loop.finish_match_day(sim)
	auto.button_pressed = false
	finished.emit(sim)
