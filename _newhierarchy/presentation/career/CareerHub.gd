class_name CareerHub
extends Control

## The office (G2, U3: docs/ui-design.md §5.2–5.3, §6.3–6.4): a top bar (the club, the date,
## the saving mark and the settings menu), a navigation rail of the destinations (Home, Inbox,
## Squad, Tactics, Transfers, Competitions, Club, and Match while there is one; icons only at
## Medium, a bottom navigation bar at Compact), the destination's content, the inbox as a right
## pane at Wide, and a bottom bar with the status line and the primary action. The primary
## action says what pressing it does (OfficeAgenda: "Continue to Saturday 24 October", "Go to
## the match" with "Let the assistant play it" beside it, "2 items need you" when something
## must be answered first); Ctrl+Enter presses it. The office reads the loop and never changes
## the world itself: it asks the loop to continue or play, and everything else is a command
## (AGENTS.md rule 4). Save writes the career (CareerSaves, G1); the menu's "Back to title"
## asks the game to go back to the title screen.
##
## U4: match day is a full-screen mode, not a page (§6.11): going to the match hides the whole
## office (top bar, rail, bottom bar) behind the LiveMatchView, and "Back to the club" at full
## time returns to Home. Match in the rail goes back into it (or to G5's replay).

signal menu_requested

## Destinations (§5.1) in the rail's order: id, label, icon. Training and Manager come with
## their own chunks (A2's screen, U3.2).
const DESTINATIONS := [[&"home", "Home"], [&"inbox", "Inbox"], [&"squad", "Squad"], [&"tactics", "Tactics"],
	[&"transfers", "Transfers"], [&"competitions", "Competitions"], [&"club", "Club"], [&"match", "Match"]]
## Compact's bottom navigation (§5.2): four destinations and More.
const BOTTOM_DESTINATIONS := [&"home", &"inbox", &"squad", &"match"]
## The right pane's width at Wide, in base px.
const PANE_WIDTH := 380.0
## How long the saving mark stays after a save, in seconds.
const SAVED_MARK_SECONDS := 3.0

var loop: CareerLoop
var club_id: String = ""
var _date: Label
var _club: Label
## U10: the top bar as the club's band (ClubBand), and the rail's mark.
var _band: ClubBand
var _rail_mark: Wordmark
var _save_mark: HBoxContainer
var _settings: MenuButton
## The primary action (§5.3), its secondary ("Let the assistant play it") and G5's replay.
var _continue: Button
var _assistant: Button
var _watch: Button
## What the primary action does now (an OfficeAgenda action).
var _primary_action: StringName = OfficeAgenda.CONTINUE
## The status line (§8.7).
var _match_day: Label
var _progress: ProgressBar
## The destinations' pages, one tab each; the rail switches them (its tab bar is hidden).
var _tabs: PageStack
var _rail: VBoxContainer
var _rail_buttons: Dictionary = {}
var _bottom_nav: HBoxContainer
var _bottom_buttons: Dictionary = {}
var _more: MenuButton
var _pane: PanelContainer
var _layout_class: int = UiLayout.LayoutClass.EXPANDED
var _home: HomeView
var _inbox: InboxView
var _inbox_pane: InboxView
var _club_view: ClubView
var _squad: SquadView
var _competitions: CompetitionsView
var _transfers: TransfersView
var _tactics: TacticsView
var _replay: TimelinePlayer2D
var _box_score: BoxScoreView
## The live match day screen (R6), made when first used, and the full-screen layer that
## holds it over the office (U4).
var live: LiveMatchView
var match_screen: Control
## The office: everything the match day hides.
var _office: Control
## The last match played from the match day screen, for watching.
var last_match: MatchSimulation
## Read and unread for both inbox views (InboxView.state).
var _inbox_state := {"read": {}, "seen_from": 0}

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background())
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme_type_variation = &"VBox"
	add_child(root)
	_office = root
	# U10 (the style frame's Home): the rail runs the window's height on the sunken surface with
	# the game's mark at its top; beside it the club's band, the content and the bottom bar.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.theme_type_variation = &"HBoxFlush"
	root.add_child(body)
	_rail = VBoxContainer.new()
	var rail_panel := PanelContainer.new()
	rail_panel.theme_type_variation = &"PanelSunken"
	var rail_column := VBoxContainer.new()
	rail_panel.add_child(rail_column)
	_rail_mark = Wordmark.make(1.0, true)
	_rail_mark.custom_minimum_size.y = ClubBand.HEIGHT - ThemeTokens.space(6)
	_rail_mark.alignment = BoxContainer.ALIGNMENT_CENTER
	rail_column.add_child(_rail_mark)
	rail_column.add_child(_rail)
	body.add_child(rail_panel)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.theme_type_variation = &"VBoxFlush"
	body.add_child(right)
	right.add_child(_build_top_bar())
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.theme_type_variation = &"HBoxFlush"
	right.add_child(middle)
	var content := MarginContainer.new()
	content.theme_type_variation = &"MarginPanel"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(content)
	_tabs = PageStack.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_tabs)
	_pane = PanelContainer.new()
	_pane.theme_type_variation = &"PanelPane"
	_pane.custom_minimum_size.x = PANE_WIDTH
	middle.add_child(_pane)
	_inbox_pane = InboxView.new(true)
	_inbox_pane.state = _inbox_state
	_pane.add_child(_inbox_pane)
	# Page order keeps G2's tab indices (tools' --tab=N); the rail has its own order.
	_home = HomeView.new()
	_home.name = "Home"
	_tabs.add_child(_home)
	_squad = SquadView.new()
	_squad.name = "Squad"
	_tabs.add_child(_squad)
	_tactics = TacticsView.new()
	_tactics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# U0: taller than a 720 px window, so it scrolls rather than push the footer off.
	var tactics_scroll := ScrollContainer.new()
	tactics_scroll.name = "Tactics"
	tactics_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tactics_scroll.add_child(_tactics)
	_tabs.add_child(tactics_scroll)
	_competitions = CompetitionsView.new()
	_competitions.name = "Competitions"
	_tabs.add_child(_competitions)
	_transfers = TransfersView.new()
	_transfers.name = "Transfers"
	_tabs.add_child(_transfers)
	_inbox = InboxView.new()
	_inbox.name = "Inbox"
	_inbox.state = _inbox_state
	_tabs.add_child(_inbox)
	_club_view = ClubView.new()
	_club_view.name = "Club"
	_tabs.add_child(_club_view)
	for view in [_inbox, _inbox_pane]:
		view.changed.connect(refresh)
		view.open_link.connect(open_link)
		view.take_job_requested.connect(func(offer: String) -> void: take_job(offer))
	_inbox_pane.item_opened.connect(open_inbox_item)
	_home.navigate.connect(_navigate)
	_home.open_link.connect(open_link)
	_tabs.tab_changed.connect(func(_tab: int) -> void: refresh())
	_build_rail()
	right.add_child(_build_bottom_bar())
	_bottom_nav = HBoxContainer.new()
	_bottom_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_bottom_nav)
	_build_bottom_nav()
	apply_layout(UiLayout.LayoutClass.EXPANDED)

func _ready() -> void:
	UiLayout.watch(self).layout_class_changed.connect(apply_layout)
	apply_layout(UiLayout.layout_class(self))

func _build_top_bar() -> Control:
	_band = ClubBand.new()
	_club = _band.name_label
	_date = _band.date_label
	_save_mark = HBoxContainer.new()
	var save_icon := TextureRect.new()
	save_icon.texture = Icons.icon(&"save")
	save_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	save_icon.modulate = ThemeTokens.color(&"positive")
	_save_mark.add_child(save_icon)
	_save_mark.add_child(UiKit.label(tr("Saved"), &"caption"))
	_save_mark.visible = false
	_band.tools.add_child(_save_mark)
	_band.tools.move_child(_save_mark, 0)
	var row := _band.tools
	_settings = MenuButton.new()
	_settings.icon = Icons.icon(&"settings")
	_settings.tooltip_text = tr("Settings")
	_settings.accessibility_name = tr("Settings")
	_settings.flat = false
	_settings.theme_type_variation = &"ButtonQuiet"
	var popup := _settings.get_popup()
	popup.add_item(tr("Save"), 0)
	popup.add_item(tr("Back to title"), 1)
	popup.set_item_tooltip(1, "Back to the title screen (save first)")
	popup.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			save_career()
		else:
			menu_requested.emit())
	row.add_child(_settings)
	return _band

func _build_rail() -> void:
	var group := ButtonGroup.new()
	for entry in DESTINATIONS:
		var button := Button.new()
		button.theme_type_variation = &"ButtonRail"
		button.toggle_mode = true
		button.button_group = group
		button.icon = Icons.icon(entry[0])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_meta(&"label", tr(entry[1]))
		button.accessibility_name = tr(entry[1])
		button.pressed.connect(show_destination.bind(entry[0]))
		_rail.add_child(button)
		_rail_buttons[entry[0]] = button

func _build_bottom_nav() -> void:
	var group := ButtonGroup.new()
	for id in BOTTOM_DESTINATIONS:
		var label := ""
		for entry in DESTINATIONS:
			if entry[0] == id:
				label = tr(entry[1])
		var button := Button.new()
		button.theme_type_variation = &"ButtonRail"
		button.toggle_mode = true
		button.button_group = group
		button.icon = Icons.icon(id)
		button.text = label
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(show_destination.bind(id))
		_bottom_nav.add_child(button)
		_bottom_buttons[id] = button
	_more = MenuButton.new()
	_more.text = tr("More")
	_more.icon = Icons.icon(&"menu")
	_more.theme_type_variation = &"ButtonRail"
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var others: Array = DESTINATIONS.filter(func(entry: Array) -> bool: return not BOTTOM_DESTINATIONS.has(entry[0]))
	for index in range(others.size()):
		_more.get_popup().add_icon_item(Icons.icon(others[index][0]), tr(others[index][1]), index)
	_more.get_popup().id_pressed.connect(func(index: int) -> void: show_destination(others[index][0]))
	_bottom_nav.add_child(_more)

func _build_bottom_bar() -> Control:
	var bar := PanelContainer.new()
	bar.theme_type_variation = &"PanelSunkenTop"
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.theme_type_variation = &"HBoxLoose"
	bar.add_child(footer)
	_match_day = UiKit.label("", &"body")
	_match_day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_day.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_day.custom_minimum_size.x = 160
	footer.add_child(_match_day)
	_progress = ProgressBar.new()
	_progress.indeterminate = true
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(120, 8)
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.visible = false
	footer.add_child(_progress)
	_watch = UiButton.quiet(tr("Play and watch"), play_and_watch)
	_watch.tooltip_text = "Play the whole match now and watch the replay"
	footer.add_child(_watch)
	_assistant = UiButton.secondary(tr("Let the assistant play it"), continue_career)
	_assistant.tooltip_text = "The assistant plays the match; you get the result"
	footer.add_child(_assistant)
	_continue = UiButton.primary(tr("Continue"), primary_action)
	_continue.custom_minimum_size = Vector2(200, 44)
	_continue.tooltip_text = "Ctrl+Enter"
	footer.add_child(_continue)
	return bar

## The layout class's shell (§4.3, §5.2): rail with labels from Expanded, icons only at Medium,
## the bottom navigation at Compact; the inbox pane at Wide.
func apply_layout(layout_class: int) -> void:
	_layout_class = layout_class
	_rail.get_parent().get_parent().visible = layout_class != UiLayout.LayoutClass.COMPACT
	_band.set_small(layout_class <= UiLayout.LayoutClass.MEDIUM)
	_bottom_nav.visible = layout_class == UiLayout.LayoutClass.COMPACT
	for id in _rail_buttons:
		var button: Button = _rail_buttons[id]
		var label := str(button.get_meta(&"label"))
		button.text = "" if layout_class == UiLayout.LayoutClass.MEDIUM else label
		button.tooltip_text = label if layout_class == UiLayout.LayoutClass.MEDIUM else ""
	_home.apply_layout(layout_class)
	_inbox.apply_layout(layout_class)
	_update_pane()
	if _pane.visible and loop != null:
		_inbox_pane.refresh()

func _update_pane() -> void:
	var here := current_destination()
	_pane.visible = _layout_class == UiLayout.LayoutClass.WIDE and here not in [&"inbox", &"match"]

## The destination shown now.
func current_destination() -> StringName:
	var page := _tabs.get_current_tab_control()
	if page == null:
		return &"home"
	var name := str(page.name)
	if in_match_day() or name in ["Live", "Match"]:
		return &"match"
	return StringName(name.to_lower())

## Shows a destination (§5.1). Match is the live match, else the last one played; with
## neither it falls back to Home, where the next match is.
func show_destination(id: StringName) -> void:
	var page: Control = null
	match id:
		&"match":
			if _live_in_progress() or (live != null and _replay == null):
				enter_match_day()
				return
			elif _replay != null:
				page = _replay.get_parent()
			else:
				page = _home
		_:
			page = _tabs.get_node_or_null(NodePath(str(id).capitalize()))
	if page != null:
		_show_tab(page)

## Home's links: a destination, or &"watch" (the waiting match, live).
func _navigate(id: StringName) -> void:
	if id == &"watch":
		watch_live()
	else:
		show_destination(id)

## Names are links (§5.2): a player opens in Squad (one of the club's) or Transfers, a club in
## Competitions (its fixtures and its league).
func open_link(kind: StringName, id: String) -> void:
	if loop == null:
		return
	if kind == &"athlete":
		var athlete := loop.find_athlete(id)
		var club := _club_data()
		if athlete == null:
			return
		if club != null and club.team.match_players.has(athlete):
			show_destination(&"squad")
			_squad.table.select_id(id)
		else:
			show_destination(&"transfers")
			_transfers.select(athlete)
	elif kind == &"club":
		var club := loop._club(id)
		if club != null:
			show_destination(&"competitions")
			_competitions.browse(club.nation_id, id)

## The right pane's item opens in the Inbox (or the Inbox itself, for -1).
func open_inbox_item(index: int) -> void:
	show_destination(&"inbox")
	if index >= 0:
		_inbox.select_item(index)

func show_career(career: CareerLoop, human_club: String) -> void:
	if loop != career:
		_inbox_state["read"] = {}
		_inbox_state["seen_from"] = career.inbox.size()
	loop = career
	club_id = human_club
	_autosave_day = career.current_day()
	if human_club != "":
		_tactics.show_career(career, human_club)
		_transfers.show_career(career, human_club)
	_squad.loop = career
	_squad.club_id = human_club
	for view in [_home, _inbox, _inbox_pane]:
		view.loop = career
		view.club_id = human_club
	refresh()
	if career.has_saved_match():
		# P1: the save held a match day half-played: back into the match where it was.
		_open_live().resume(career)
		enter_match_day()

## Saves the career under the club's name (G1). A live match still going is saved where
## it is (P1: its seed and the manager's commands), and a loaded save picks it up there.
func save_career() -> Error:
	if loop == null or busy():
		return ERR_BUSY if busy() else ERR_UNCONFIGURED
	var club := _club_data()
	var error := CareerSaves.save(loop, club_id, CareerSaves.name_for(club.name if club != null else club_id))
	refresh()
	if error == OK:
		_show_saved()
	else:
		_match_day.text = "Couldn't save (error %d)." % error
	return error

## The saving mark in the top bar (§5.3, §9.7): never a dialog.
func _show_saved() -> void:
	_save_mark.visible = true
	if is_inside_tree():
		get_tree().create_timer(SAVED_MARK_SECONDS).timeout.connect(func() -> void:
			if is_instance_valid(_save_mark):
				_save_mark.visible = false)

## G5: plays the waiting match in full and opens it in the Match tab to watch.
func play_and_watch() -> void:
	if loop == null or not loop.has_match_day():
		return
	last_match = loop.play_match_day()
	if last_match != null:
		if _replay == null:
			var match_tab := VSplitContainer.new()
			match_tab.name = "Match"
			_replay = TimelinePlayer2D.new()
			_replay.size_flags_vertical = Control.SIZE_EXPAND_FILL
			match_tab.add_child(_replay)
			_box_score = BoxScoreView.new()
			match_tab.add_child(_box_score)
			_tabs.add_child(match_tab)
		_replay.set_timeline(last_match.timeline)
		_box_score.show_match(last_match)
		_show_tab(_replay.get_parent())
	refresh()

## R6: opens the waiting match in the Live tab, to play a rally at a time.
func watch_live() -> void:
	if loop == null or not loop.has_match_day():
		return
	if _open_live().start(loop):
		enter_match_day()
	refresh()

## Brings `page` to the front.
func _show_tab(page: Control) -> void:
	_tabs.current_tab = page.get_index()

## The match day screen, made the first time it is needed: a full-screen layer over the office.
func _open_live() -> LiveMatchView:
	if live == null:
		match_screen = Control.new()
		match_screen.name = "MatchDay"
		match_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		match_screen.visible = false
		match_screen.add_child(UiKit.background())
		var margin := MarginContainer.new()
		margin.theme_type_variation = &"MarginPanel"
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		match_screen.add_child(margin)
		live = LiveMatchView.new()
		live.name = "Live"
		live.finished.connect(func(_sim: MatchSimulation) -> void: refresh())
		live.left.connect(leave_match_day)
		live.save_action = func() -> void:
			var problem := save_career()
			live._status.text = tr("Saved.") if problem == OK else "%s: %s" % [tr("Not saved"), error_string(problem)]
		margin.add_child(live)
		add_child(match_screen)
	return live

## U4: the match day's full-screen mode: the office (top bar, rail, bottom bar) hides.
func enter_match_day() -> void:
	if live == null:
		return
	match_screen.visible = true
	_office.visible = false
	_update_nav()

## Back from the match day to the office, at Home.
func leave_match_day() -> void:
	if match_screen == null:
		return
	match_screen.visible = false
	_office.visible = true
	show_destination(&"home")
	refresh()

func in_match_day() -> bool:
	return match_screen != null and match_screen.visible

## The primary action (§5.3), as its label says: continue, go to the match, take the manager
## to what must be answered first, or let the assistant finish the match being watched.
func primary_action() -> void:
	if loop == null or busy():
		return
	match _primary_action:
		OfficeAgenda.MATCH:
			watch_live()
		OfficeAgenda.NEEDS:
			var first := OfficeAgenda.blocking(loop, club_id)
			show_destination(first[0]["destination"] if not first.is_empty() else &"inbox")
		_:
			continue_career()

## Ctrl+Enter presses the primary action (§4.4).
func _shortcut_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.ctrl_pressed or not (key.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		return
	if not _continue.disabled:
		primary_action()
	if is_inside_tree():
		get_viewport().set_input_as_handled()

## On to the next stop, then redraw. A live match still going is finished by the assistant
## first, so it isn't played twice.
func continue_career() -> void:
	if loop == null or busy():
		return
	if _live_in_progress():
		live.finish()
	if not threaded:
		loop.continue_to_next_stop()
		_autosave_if_due()
		refresh()
		return
	# The round (and every other match in the world that day) is played on a thread, so the
	# window stays responsive; nothing on screen reads the career until it is done.
	_set_busy("Playing on to the next stop…")
	_worker = Thread.new()
	_worker.start(func() -> void: loop.continue_to_next_stop())

## Whether "continue" runs on a thread (the game) or right away (tests and tools).
var threaded: bool = false
## The game's settings (G0), for autosave; null (no autosave) in tests and tools.
var settings: GameSettings
## The game day of the last autosave (or of opening the career).
var _autosave_day := 0
var _worker: Thread

func busy() -> bool:
	return _worker != null

func _process(_delta: float) -> void:
	if _worker != null and not _worker.is_alive():
		_worker.wait_to_finish()
		_worker = null
		_set_busy("")
		_autosave_if_due()
		refresh()

## G0's autosave: after "continue", once the settings' interval has passed, the career is
## saved under the club's autosave name (one per club, overwritten each time).
func _autosave_if_due() -> void:
	if settings == null or loop == null or not settings.autosave_due(loop.current_day(), _autosave_day):
		return
	_autosave_day = loop.current_day()
	var error := CareerSaves.save(loop, club_id, GameSettings.autosave_name(_club_name(club_id)))
	if error != OK:
		push_warning("Autosave failed (error %d)." % error)
	else:
		_show_saved()

## The progress state (§5.3 item 4): the primary action loading, a bar beside it, the status
## line saying what is happening. The pages ignore the mouse meanwhile: the career is being
## changed on the thread.
func _set_busy(message: String) -> void:
	var on := message != ""
	if on:
		_continue.text = tr("Playing on")
	UiButton.set_loading(_continue, on)
	for button in [_watch, _assistant]:
		button.disabled = on
	_progress.visible = on
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
	if on:
		_match_day.text = message

func _exit_tree() -> void:
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
	if loop != null:
		loop.stop_presimulation()

func _live_in_progress() -> bool:
	return live != null and live.sim != null and not live.sim.match_over

func refresh() -> void:
	if loop == null:
		return
	if not loop.human_clubs.has(club_id):
		# E6: sacked, or moved to a new club.
		var now: String = str(loop.human_clubs[0]) if not loop.human_clubs.is_empty() else ""
		if now != "":
			show_career(loop, now)
			return
		club_id = ""
		for view in [_home, _inbox, _inbox_pane]:
			view.club_id = ""
	var club := _club_data()
	_club.text = club.name if club != null else "Out of work"
	_date.text = Fmt.date_long(loop.current_day())
	_show_band(club)
	_club_view.show_career(loop, club)
	if club != null:
		_squad.show_team(club.team, loop.current_day())
		_competitions.show_career(loop, club.nation_id, club_id)
		if _tabs.get_current_tab_control() == _transfers:
			_transfers.refresh()
	var here := current_destination()
	if here == &"home":
		_home.refresh()
	if here == &"inbox":
		_inbox.refresh()
	_update_pane()
	if _pane.visible:
		_inbox_pane.refresh()
	_update_time_loop()
	_update_nav()
	# P2 (decision 63): while the manager reads, the coming matches are played ahead.
	if threaded and not busy() and not _live_in_progress():
		loop.presimulate()

## U10: the band in the club's colours with its league, position and points, and the day's
## kind under the date; the rail's current destination in the club's light.
func _show_band(club: ClubData) -> void:
	var colours := UiKit.club_colours(club)
	_band.show_club(colours, club.name if club != null else "")
	var row := OfficeAgenda.table_row(loop, club_id) if club != null else {}
	var league := OfficeAgenda.league_id(loop, club_id) if club != null else ""
	var parts: Array[String] = []
	if league != "":
		parts.append(HomeView.competition_title(loop, league))
	if not row.is_empty() and int(row["played"]) > 0:
		parts.append("%s of %d" % [Fmt.ordinal(int(row["rank"])), loop.season.table(league).size()])
		parts.append("%d points" % int(row["match_points"]))
	_band.sub_label.text = " · ".join(parts)
	_band.kind_label.text = tr("Match day") if loop.has_match_day() else ""
	UiKit.tint_rail(_rail_buttons.values() + _bottom_buttons.values(), colours)

## The bottom bar (§5.3): the primary action's label and the status line, from the career.
func _update_time_loop() -> void:
	if busy():
		return
	var plan := OfficeAgenda.primary(loop, club_id, _live_in_progress())
	_primary_action = plan["action"]
	UiButton.set_loading(_continue, false)
	_continue.text = str(plan["label"])
	_continue.disabled = false
	_assistant.visible = bool(plan["assistant"])
	_assistant.disabled = false
	_watch.visible = loop.has_match_day() and not _live_in_progress()
	_watch.disabled = false
	_match_day.text = str(plan["status"])

## The rail and bottom navigation follow the page shown; Match appears while there is one;
## Inbox counts what needs the manager.
func _update_nav() -> void:
	var here := current_destination()
	var has_match := live != null or _replay != null
	(_rail_buttons[&"match"] as Button).visible = has_match
	for buttons in [_rail_buttons, _bottom_buttons]:
		for id in buttons:
			(buttons[id] as Button).set_pressed_no_signal(id == here)
	var needs := OfficeAgenda.needs_you(loop, club_id).filter(func(item: Dictionary) -> bool: return item["destination"] == &"inbox").size()
	var inbox: Button = _rail_buttons[&"inbox"]
	var label := tr("Inbox") if needs == 0 else "%s · %d" % [tr("Inbox"), needs]
	inbox.set_meta(&"label", label)
	inbox.accessibility_description = "" if needs == 0 else "%d need you" % needs
	if _layout_class != UiLayout.LayoutClass.MEDIUM:
		inbox.text = label
	else:
		inbox.tooltip_text = label

## Accepts a job offer (a career command) and moves the office to the new club.
func take_job(offer: String) -> String:
	var problem := loop.submit({"type": "take_job", "club": offer})
	if problem == "":
		show_career(loop, offer)
	return problem

func _club_data() -> ClubData:
	return loop._club(club_id) if club_id != "" else null

func _club_name(id: String) -> String:
	return loop._name(id)

## E3: "This season: In: …; Out: …" and the stadium and sponsor, read from the club.
static func ledger_text(club: ClubData) -> String:
	var sides := Ledger.describe(club)
	var text := "This season · %s   ·   %s" % [sides[0], sides[1]]
	if club.stadium_capacity > 0:
		text += "\nStadium %d seats   ·   sponsor %s, %s a season, %s more if they %s" % [club.stadium_capacity,
			str(club.sponsor.get("name", Sponsors.FALLBACK_NAME)), Fmt.money(Sponsors.base(club)), Fmt.money(Sponsors.bonus(club)),
			Sponsors.describe_clause(club)]
	return text

