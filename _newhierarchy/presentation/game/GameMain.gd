class_name GameMain
extends Control

## The game (G1): the title screen (new career, continue the latest save, load a save,
## the one-off game and the tournament mode (G0), head-to-head on a server (N4), settings,
## quit), the new-career screen, and the career hub once a career is running. The hub's
## Save button writes the career (CareerSaves) and Menu comes back here.

const TEXT := &"text.primary"
const DIM := &"text.secondary"
const HIGHLIGHT := &"accent"

## The screen showing now.
var screen: Control
var hub: CareerHub
## G0: the one-off game's and the tournament's screens, kept while one of their matches is
## shown live, so the player comes back to where they were.
var one_off: OneOffScreen
var tournament: TournamentScreen
## The match shown live outside a career, or null.
var live: LiveMatchView
## The game's settings (G0), loaded from user:// when the game starts.
var settings: GameSettings
## U0.1: holds the screen, scrolling it where the window is smaller than its content.
var frame := ScreenFrame.new()

func _init() -> void:
	frame.name = "Frame"
	add_child(frame)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_window().title = "FreeVolleyball"
	settings = GameSettings.load_or_default()
	settings.apply_display(get_window())
	show_title()

func show_title() -> void:
	var title := Control.new()
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := UiKit.background()
	title.add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.add_child(centre)
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	centre.add_child(column)
	column.add_child(UiKit.label("FreeVolleyball", &"display", HIGHLIGHT, HORIZONTAL_ALIGNMENT_CENTER))
	column.add_child(UiKit.label(tr("A volleyball management game"), &"body", DIM, HORIZONTAL_ALIGNMENT_CENTER))
	column.add_child(Control.new())
	var saves := CareerSaves.list()
	var latest: Dictionary = saves[0] if not saves.is_empty() else {}
	var resume := _button(tr("Continue") if latest.is_empty() else tr("Continue: %s, %s") % [latest["club_name"], latest["date"]],
		func() -> void: open_save(str(latest["name"])), column)
	resume.disabled = latest.is_empty()
	var new_career := _button(tr("New career"), show_new_career, column)
	# U1: the screen's primary action (docs/ui-design.md §8.1) in the accent.
	(new_career if latest.is_empty() else resume).theme_type_variation = &"ButtonPrimary"
	_button(tr("One-off game"), show_one_off, column)
	_button(tr("Tournament"), show_tournament, column)
	_button(tr("Head-to-head"), show_head_to_head, column)
	var load := _button(tr("Load career"), show_load, column)
	load.disabled = saves.is_empty()
	_button(tr("Settings"), show_settings, column)
	_button(tr("Quit"), func() -> void: get_tree().quit(), column)
	_show(title)

## G0's settings: autosave and its interval, written to user:// as they change.
func show_settings() -> void:
	if settings == null:
		settings = GameSettings.load_or_default()
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := UiKit.background()
	page.add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(centre)
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	centre.add_child(column)
	column.add_child(UiKit.label(tr("Settings"), &"title", TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var autosave := CheckBox.new()
	autosave.name = "Autosave"
	autosave.text = tr("Autosave the career")
	autosave.button_pressed = settings.autosave
	column.add_child(autosave)
	var row := HBoxContainer.new()
	column.add_child(row)
	row.add_child(UiKit.label(tr("How often"), &"body", DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var interval := OptionButton.new()
	interval.name = "Interval"
	for days in GameSettings.AUTOSAVE_INTERVALS:
		interval.add_item(GameSettings.AUTOSAVE_INTERVALS[days])
		interval.set_item_metadata(interval.item_count - 1, days)
		if days == settings.autosave_days:
			interval.select(interval.item_count - 1)
	interval.disabled = not settings.autosave
	row.add_child(interval)
	autosave.toggled.connect(func(on: bool) -> void:
		settings.autosave = on
		interval.disabled = not on
		settings.save())
	interval.item_selected.connect(func(index: int) -> void:
		settings.autosave_days = int(interval.get_item_metadata(index))
		settings.save())
	column.add_child(UiKit.label("An autosave keeps one save per club, named after it, and is made after \"continue\".", &"body", DIM, HORIZONTAL_ALIGNMENT_CENTER))
	# U0: the UI scale and text size (docs/ui-design.md §4.2), applied as they change.
	_percent_choice(column, "UIScale", "UI scale", GameSettings.UI_SCALES, settings.ui_scale, func(value: int) -> void:
		settings.ui_scale = value)
	_percent_choice(column, "TextSize", "Text size", GameSettings.TEXT_SIZES, settings.text_size, func(value: int) -> void:
		settings.text_size = value)
	var heights := CheckBox.new()
	heights.name = "Heights"
	heights.text = tr("Heights in feet and inches")
	heights.button_pressed = settings.imperial_heights
	heights.toggled.connect(func(on: bool) -> void:
		settings.imperial_heights = on
		Fmt.imperial = on
		settings.save())
	column.add_child(heights)
	# U4: reduced motion (§7.9) and the developer overlay (§3, principle 10).
	for spec in [["ReducedMotion", "Reduce motion", "reduced_motion"], ["ShowDebug", "Show debug info", "show_debug"]]:
		var box := CheckBox.new()
		box.name = spec[0]
		box.text = tr(spec[1])
		box.button_pressed = bool(settings.get(spec[2]))
		box.toggled.connect(func(on: bool) -> void:
			settings.set(spec[2], on)
			UiKit.reduced_motion = settings.reduced_motion
			UiKit.show_debug = settings.show_debug
			settings.save())
		column.add_child(box)
	_button(tr("Back"), show_title, column)
	_show(page)

## A labelled row choosing one of `steps` (per cent); `chosen` stores it, then the settings
## are applied to the window and saved.
func _percent_choice(column: Control, node_name: String, text: String, steps: Array, current: int, chosen: Callable) -> void:
	var row := HBoxContainer.new()
	column.add_child(row)
	row.add_child(UiKit.label(text, &"body", DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var choice := OptionButton.new()
	choice.name = node_name
	for step in steps:
		choice.add_item(Fmt.percent(step / 100.0))
		choice.set_item_metadata(choice.item_count - 1, step)
		if step == current:
			choice.select(choice.item_count - 1)
	row.add_child(choice)
	choice.item_selected.connect(func(index: int) -> void:
		chosen.call(int(choice.get_item_metadata(index)))
		if is_inside_tree():
			settings.apply_display(get_window())
		settings.save())

## G0: the one-off game's screen (kept across its matches).
func show_one_off() -> void:
	if one_off == null:
		one_off = OneOffScreen.new()
		one_off.threaded = true
		one_off.play.connect(func(sim: MatchSimulation, human_slot: String) -> void:
			show_live(sim, human_slot, func() -> void:
				OneOffGame.release(sim)
				show_one_off(), one_off.world))
		one_off.cancelled.connect(func() -> void:
			_drop_mode_screens()
			show_title())
	_show(one_off)

## G0: the tournament's screen (kept across its matches).
func show_tournament() -> void:
	if tournament == null:
		tournament = TournamentScreen.new()
		tournament.threaded = true
		tournament.watch.connect(func(sim: MatchSimulation, human_slot: String) -> void:
			show_live(sim, human_slot, func() -> void:
				tournament.match_finished()
				show_tournament(), tournament.world))
		tournament.cancelled.connect(func() -> void:
			_drop_mode_screens()
			show_title())
	_show(tournament)

## N4: a match against another manager on a server.
func show_head_to_head() -> void:
	var head_to_head := HeadToHeadScreen.new()
	head_to_head.cancelled.connect(show_title)
	_show(head_to_head)

## G0: a match outside a career, live, with a way back (`back`; a match left before the end
## is finished by the assistant where a tournament needs its result).
func show_live(sim: MatchSimulation, human_slot: String, back: Callable, match_world: SimulationWorldState = null) -> void:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := UiKit.background()
	page.add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme_type_variation = &"MarginPanel"
	page.add_child(margin)
	# U4: the match day's frame (§6.12): full time's primary action goes back, and Leave goes
	# back mid-match.
	live = LiveMatchView.new()
	live.back_text = "Back"
	live.leave_text = tr("Leave")
	live.left.connect(func() -> void:
		live = null
		back.call())
	margin.add_child(live)
	_show(page)
	# U7: the clubs' colours and crests come from the mode's world.
	live.world = match_world
	live.watch(sim, human_slot)

func _drop_mode_screens() -> void:
	for kept in [one_off, tournament]:
		if kept != null and kept != screen:
			kept.queue_free()
	one_off = null
	tournament = null

func show_new_career() -> void:
	var start := NewCareerScreen.new()
	start.threaded = true
	start.started.connect(show_career_start)
	start.cancelled.connect(show_title)
	_show(start)

func show_load() -> void:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := UiKit.background()
	page.add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme_type_variation = &"MarginPage"
	page.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_child(UiKit.label(tr("Load career"), &"title", TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	for save in CareerSaves.list():
		var row := HBoxContainer.new()
		row.theme_type_variation = &"HBoxLoose"
		column.add_child(row)
		var open := _button("%s: %s, %s" % [save["name"], save["club_name"], save["date"]], func() -> void: open_save(str(save["name"])), row)
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button(tr("Delete"), func() -> void:
			CareerSaves.delete(str(save["name"]))
			show_load(), row)
	_button(tr("Back"), show_title, column)
	_show(page)

## Opens a saved career in the hub.
func open_save(name: String) -> bool:
	var loaded := CareerSaves.load_save(name)
	if loaded.is_empty():
		return false
	open_career(loaded["loop"], str(loaded["club"]))
	return true

## G1 (d): a new career's club, stadium, money and board goal, before the hub.
func show_career_start(loop: CareerLoop, club_id: String) -> void:
	var page := CareerStartView.new()
	page.continued.connect(func() -> void: open_career(loop, club_id))
	_show(page)
	page.show_start(loop, club_id)

## Shows the hub on a career.
func open_career(loop: CareerLoop, club_id: String) -> void:
	hub = CareerHub.new()
	hub.threaded = true
	hub.settings = settings
	hub.menu_requested.connect(func() -> void:
		if not hub.busy():
			show_title())
	_show(hub)
	hub.show_career(loop, club_id)

func _show(next: Control) -> void:
	if screen != null and screen != next:
		# The one-off and tournament screens are kept for when the player comes back.
		if screen == one_off or screen == tournament:
			frame.remove_child(screen)
		else:
			screen.queue_free()
	screen = next
	frame.hold(next)

static func _button(text: String, action: Callable, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _exit_tree() -> void:
	# A kept screen that isn't showing is out of the tree, so it is freed here.
	for kept in [one_off, tournament]:
		if kept != null and kept.get_parent() == null:
			kept.free()
