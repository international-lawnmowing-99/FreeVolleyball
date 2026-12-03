class_name GameMain
extends Control

## The game (G1): the title screen (new career, continue the latest save, load a save,
## quit), the new-career screen, and the career hub once a career is running. The hub's
## Save button writes the career (CareerSaves) and Menu comes back here.

const BACKGROUND := Color(0.07, 0.08, 0.1)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)

## The screen showing now.
var screen: Control
var hub: CareerHub

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_window().title = "FreeVolleyball"
	show_title()

func show_title() -> void:
	var title := Control.new()
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	centre.add_child(column)
	column.add_child(_label("FreeVolleyball", 44, HIGHLIGHT))
	column.add_child(_label("A volleyball management game", 16, DIM))
	column.add_child(Control.new())
	var saves := CareerSaves.list()
	var latest: Dictionary = saves[0] if not saves.is_empty() else {}
	var resume := _button("Continue" if latest.is_empty() else "Continue: %s, %s" % [latest["club_name"], latest["date"]],
		func() -> void: open_save(str(latest["name"])), column)
	resume.disabled = latest.is_empty()
	_button("New career", show_new_career, column)
	var load := _button("Load career", show_load, column)
	load.disabled = saves.is_empty()
	_button("Quit", func() -> void: get_tree().quit(), column)
	_show(title)

func show_new_career() -> void:
	var start := NewCareerScreen.new()
	start.threaded = true
	start.started.connect(open_career)
	start.cancelled.connect(show_title)
	_show(start)

func show_load() -> void:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	page.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(_label("Load career", 28, TEXT))
	for save in CareerSaves.list():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		column.add_child(row)
		var open := _button("%s: %s, %s" % [save["name"], save["club_name"], save["date"]], func() -> void: open_save(str(save["name"])), row)
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button("Delete", func() -> void:
			CareerSaves.delete(str(save["name"]))
			show_load(), row)
	_button("Back", show_title, column)
	_show(page)

## Opens a saved career in the hub.
func open_save(name: String) -> bool:
	var loaded := CareerSaves.load_save(name)
	if loaded.is_empty():
		return false
	open_career(loaded["loop"], str(loaded["club"]))
	return true

## Shows the hub on a career.
func open_career(loop: CareerLoop, club_id: String) -> void:
	hub = CareerHub.new()
	hub.threaded = true
	hub.menu_requested.connect(func() -> void:
		if not hub.busy():
			show_title())
	_show(hub)
	hub.show_career(loop, club_id)

func _show(next: Control) -> void:
	if screen != null:
		screen.queue_free()
	screen = next
	add_child(next)

static func _button(text: String, action: Callable, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
