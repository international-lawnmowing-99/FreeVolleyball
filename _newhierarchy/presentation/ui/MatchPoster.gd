class_name MatchPoster
extends Control

## The next match as a poster (U10, docs/ui-design.md §6.3, §7.4): the card split on the slant,
## each half in its club's gradient with the mesh over both and a white line along the split;
## each club's crest large, its name in the Title role (a link), its position and form pips
## beneath, and *VS* in Display XL between them; the competition, round, venue and time across
## the top, under a *Today* tag on match days; the actions (*Prepare*, *Opponent plan*) at its
## foot. Square-cornered, as anything cut on the slant (§7.4). The hero portraits at its outer
## edges come with U11; until then each edge carries its club's glow.
##
## A side is a Dictionary: name, colours (UiKit.club_colours), line ("3rd · 18 pts"), form
## (["W", "L", …]). With no opponent the right half is plain and `message` says why.

## The split's top and bottom, as fractions of the width (the frames: 56 % and 46 %).
const SPLIT_TOP := 0.56
const SPLIT_BOTTOM := 0.46
const HEIGHT := 360
const HEIGHT_SMALL := 300

var sides: Array[Dictionary] = [{}, {}]
## The parts a screen fills or connects: the two names (links), the line above, the actions.
var names: Array[Button] = []
var name_labels: Array[Label] = []
var lines: Array[Label] = []
var pips: Array[FormPips] = []
var crests: Array[CrestPlaceholder] = []
var tag: Control
var details: Label
var versus: Label
var message: Label
var actions: HBoxContainer
var mesh: IdentityLayer
var _glows: Array[IdentityLayer] = []
var _columns: Array[VBoxContainer] = []
var _small := false

func _init() -> void:
	clip_contents = true
	custom_minimum_size.y = HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	for index in range(2):
		var glow := UiKit.mesh_layer({"opacity": 0.0, "glow_centre": Vector2(0.04 if index == 0 else 0.96, 0.85), "glow_radius": 0.22})
		_glows.append(glow)
		add_child(glow)
	mesh = UiKit.mesh_layer({"opacity": ThemeTokens.MESH_OPACITY})
	add_child(mesh)
	var shade := TextureRect.new()
	shade.texture = UiKit.gradient([[0.0, Color(ThemeTokens.color(&"surface.sunken"), 0.55)], [0.34, Color(ThemeTokens.color(&"surface.sunken"), 0.0)]], 180.0)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_top = 22
	page.offset_bottom = -20
	page.offset_left = ThemeTokens.space(5)
	page.offset_right = -ThemeTokens.space(5)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override(&"separation", 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(top)
	tag = UiKit.tag(TranslationServer.translate("Today"), ThemeTokens.color(&"text.primary"), ThemeTokens.color(&"surface.0"))
	top.add_child(tag)
	details = UiKit.label("", &"body")
	details.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(details)
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(middle)
	for index in range(2):
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override(&"separation", ThemeTokens.space(2))
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_columns.append(column)
		var crest := CrestPlaceholder.new()
		crests.append(crest)
		column.add_child(crest)
		# The name in the Title role (capitals come from a label, which a Button can't do), on a
		# quiet button so it is a link (§5.2).
		var name := Button.new()
		name.theme_type_variation = &"ButtonQuiet"
		name.size_flags_horizontal = Control.SIZE_FILL
		var words := UiKit.display_label("", &"title", 34, 38, HORIZONTAL_ALIGNMENT_CENTER)
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		words.offset_left = ThemeTokens.space(2)
		words.offset_right = -ThemeTokens.space(2)
		name.add_child(words)
		name.custom_minimum_size = Vector2(0, 44)
		names.append(name)
		name_labels.append(words)
		column.add_child(name)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override(&"separation", ThemeTokens.space(2))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		var line := UiKit.label("", &"label", &"text.primary")
		lines.append(line)
		row.add_child(line)
		var form := FormPips.new()
		pips.append(form)
		row.add_child(form)
		if index == 1:
			versus = UiKit.display_label("vs", &"display_xl", 76, 76, HORIZONTAL_ALIGNMENT_CENTER)
			versus.custom_minimum_size.x = 120
			versus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			versus.mouse_filter = Control.MOUSE_FILTER_IGNORE
			middle.add_child(versus)
		middle.add_child(column)
	message = UiKit.label("", &"body", &"", HORIZONTAL_ALIGNMENT_CENTER)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	message.visible = false
	middle.add_child(message)
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override(&"separation", ThemeTokens.space(3))
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(actions)

## Shows `home_side` (left: the manager's club) against `away_side` (right), or no opponent
## (an empty `away_side`, with `why` in its place). `today` shows the *Today* tag.
func show_match(home_side: Dictionary, away_side: Dictionary, top_line: String, today: bool, why: String = "") -> void:
	sides = [home_side, away_side]
	details.text = top_line
	details.visible = top_line != ""
	tag.visible = today
	var against := not away_side.is_empty()
	versus.visible = against
	_columns[1].visible = against
	message.visible = not against
	message.text = why
	for index in range(2):
		var side: Dictionary = sides[index]
		if side.is_empty():
			continue
		crests[index].setup(side["colours"], str(side["name"]), 96 if _small else 118)
		name_labels[index].text = str(side["name"])
		names[index].accessibility_name = str(side["name"])
		lines[index].text = str(side.get("line", ""))
		pips[index].show_form(side.get("form", []))
		_glows[index].configure({"glow_colour": Color(side["colours"]["glow"], 0.22)})
	_glows[1].visible = against
	queue_redraw()

## Smaller on narrow layouts (Medium and Compact): a lower card and smaller crests.
func set_small(small: bool) -> void:
	_small = small
	custom_minimum_size.y = HEIGHT_SMALL if small else HEIGHT
	# Narrow, the top line takes the row and is cut rather than widening the card.
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL if small else Control.SIZE_SHRINK_CENTER
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if small else TextServer.OVERRUN_NO_TRIMMING
	versus.add_theme_font_override(&"font", ThemeBuilder.display_font(&"display_xl", 56 if small else 76, 56 if small else 76))
	versus.add_theme_font_size_override(&"font_size", 56 if small else 76)
	for index in range(2):
		if not sides[index].is_empty():
			crests[index].setup(sides[index]["colours"], str(sides[index]["name"]), 96 if small else 118)

## The halves: each club's gradient (deep at its outer edge, mid toward the split), the split
## line in white, and a plain half when there is no opponent.
func _draw() -> void:
	if sides[0].is_empty():
		return
	var w := size.x
	var h := size.y
	var top := w * SPLIT_TOP
	var bottom := w * SPLIT_BOTTOM
	var home: Dictionary = sides[0]["colours"]
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(top, 0), Vector2(bottom, h), Vector2(0, h)]),
		PackedColorArray([home["deep"], home["mid"], home["mid"], home["deep"]]))
	var right := PackedVector2Array([Vector2(top, 0), Vector2(w, 0), Vector2(w, h), Vector2(bottom, h)])
	if sides[1].is_empty():
		draw_colored_polygon(right, ThemeTokens.color(&"surface.1"))
	else:
		var away: Dictionary = sides[1]["colours"]
		draw_polygon(right, PackedColorArray([away["mid"], away["deep"], away["deep"], away["mid"]]))
	draw_line(Vector2(top, 0), Vector2(bottom, h), Color(ThemeTokens.color(&"text.primary"), 0.85), 3.0, true)
