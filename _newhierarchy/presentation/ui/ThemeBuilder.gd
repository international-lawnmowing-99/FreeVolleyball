class_name ThemeBuilder
extends RefCounted

## Builds the project theme from ThemeTokens (U1, docs/ui-design.md §11.1): base styles for
## the controls the screens use and the type variations of §11.1. `tools/ui/build_theme.gd`
## saves it as `res://ui/theme/game_theme.tres` (the project's default theme); never edit that
## file by hand.

const PATH := "res://ui/theme/game_theme.tres"

## [theme type, type role, font-size item] for every font size the theme sets: the text size
## setting rescales exactly these (ThemeTokens.apply_text_scale).
static func font_size_roles() -> Array:
	var roles := [
		[&"Label", &"body", &"font_size"], [&"LabelDisplay", &"display", &"font_size"],
		[&"LabelTitle", &"title", &"font_size"], [&"LabelHeading", &"heading", &"font_size"],
		[&"LabelField", &"label", &"font_size"], [&"LabelCaption", &"caption", &"font_size"],
		[&"LabelSecondary", &"body", &"font_size"], [&"LabelNumeric", &"body", &"font_size"],
		[&"TableHeader", &"label", &"font_size"], [&"ButtonCard", &"caption", &"font_size"],
		[&"ButtonCardChosen", &"caption", &"font_size"], [&"ButtonCardLegal", &"caption", &"font_size"],
		[&"ButtonCardRefused", &"caption", &"font_size"], [&"ButtonCardOut", &"caption", &"font_size"], [&"TooltipLabel", &"caption", &"font_size"],
		[&"Tree", &"body", &"font_size"], [&"Tree", &"label", &"title_button_font_size"],
		[&"RichTextLabel", &"body", &"normal_font_size"], [&"RichTextLabel", &"body", &"bold_font_size"],
		[&"RichTextLabel", &"body", &"italics_font_size"], [&"RichTextLabel", &"body", &"bold_italics_font_size"],
		[&"RichTextLabel", &"body", &"mono_font_size"], [&"RichTextLog", &"label", &"normal_font_size"],
	]
	for type in [&"Button", &"OptionButton", &"CheckBox", &"CheckButton", &"MenuButton", &"LineEdit",
			&"TabContainer", &"TabBar", &"PopupMenu", &"ItemList"]:
		roles.append([type, &"body", &"font_size"])
	return roles

## The theme for the current tokens, at text size `text_scale`.
static func build(text_scale: float = 1.0) -> Theme:
	var t := Theme.new()
	var regular := _font(ThemeTokens.FONT_REGULAR)
	var medium := _font(ThemeTokens.FONT_MEDIUM)
	var semibold := _font(ThemeTokens.FONT_SEMIBOLD)
	var display := _font(ThemeTokens.FONT_DISPLAY)
	var numeric := _font(ThemeTokens.FONT_REGULAR, {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1})
	t.default_font = regular
	var focus := _focus_ring()

	# Text (§7.3).
	_label(t, &"Label", &"", regular, &"body", _c(&"text.primary"))
	_label(t, &"LabelDisplay", &"Label", display, &"display", _c(&"text.primary"))
	_label(t, &"LabelTitle", &"Label", semibold, &"title", _c(&"text.primary"))
	_label(t, &"LabelHeading", &"Label", semibold, &"heading", _c(&"text.primary"))
	_label(t, &"LabelField", &"Label", medium, &"label", _c(&"text.secondary"))
	_label(t, &"LabelCaption", &"Label", regular, &"caption", _c(&"text.secondary"))
	_label(t, &"LabelSecondary", &"Label", regular, &"body", _c(&"text.secondary"))
	_label(t, &"LabelNumeric", &"Label", numeric, &"body", _c(&"text.primary"))
	_label(t, &"TableHeader", &"Label", medium, &"label", _c(&"text.secondary"))
	t.set_color(&"font_color", &"RichTextLabel", _c(&"text.primary"))
	t.set_color(&"default_color", &"RichTextLabel", _c(&"text.primary"))
	t.set_font(&"normal_font", &"RichTextLabel", regular)
	t.set_font(&"bold_font", &"RichTextLabel", semibold)
	# The match log (MatchLogPanel): monospaced, from the system (not bundled).
	var mono := SystemFont.new()
	mono.font_names = ThemeTokens.MONO_SYSTEM_FONTS
	t.set_type_variation(&"RichTextLog", &"RichTextLabel")
	t.set_font(&"normal_font", &"RichTextLog", mono)
	t.set_font(&"font", &"TooltipLabel", regular)
	t.set_color(&"font_color", &"TooltipLabel", _c(&"text.primary"))
	t.set_stylebox(&"panel", &"TooltipPanel", _flat(_c(&"surface.2"), ThemeTokens.RADIUS_CONTROL, 8, 4, _c(&"line")))

	# Buttons (§8.1, states §7.6).
	var button_types := [&"Button", &"OptionButton", &"MenuButton"]
	for type in button_types:
		_button(t, type, _c(&"surface.3"), _c(&"line"), _c(&"surface.2"), _c(&"text.primary"), medium, focus)
	_button(t, &"ButtonPrimary", _c(&"accent"), _c(&"accent").lightened(0.15), _c(&"accent").darkened(0.15), _c(&"accent.text"), medium, focus)
	t.set_type_variation(&"ButtonPrimary", &"Button")
	_button(t, &"ButtonQuiet", Color(0, 0, 0, 0), _c(&"surface.2"), _c(&"surface.3"), _c(&"text.secondary"), medium, focus)
	t.set_color(&"font_hover_color", &"ButtonQuiet", _c(&"text.primary"))
	t.set_type_variation(&"ButtonQuiet", &"Button")
	# Danger: `negative` text on the card surface (4.5:1); hovered, the text turns primary.
	_button(t, &"ButtonDanger", _c(&"surface.1"), _c(&"surface.2"), _c(&"surface.0"), _c(&"negative"), medium, focus)
	t.set_color(&"font_hover_color", &"ButtonDanger", _c(&"text.primary"))
	for state in [&"normal", &"hover", &"pressed"]:
		var box := t.get_stylebox(state, &"ButtonDanger") as StyleBoxFlat
		box.set_border_width_all(1)
		box.border_color = _c(&"negative")
	t.set_type_variation(&"ButtonDanger", &"Button")
	# The live panels' name cards (LiveLineupPanel; U2 makes them PlayerChip): one colour per
	# state, kept when hovered or pressed; three lines of caption-size text.
	var surface := _c(&"surface.1")
	for card in [[&"ButtonCard", _c(&"surface.3")], [&"ButtonCardChosen", surface.lerp(_c(&"accent"), 0.45)],
			[&"ButtonCardLegal", surface.lerp(_c(&"positive"), 0.4)], [&"ButtonCardRefused", surface.lerp(_c(&"negative"), 0.4)],
			[&"ButtonCardOut", _c(&"surface.2")]]:
		var name: StringName = card[0]
		var colour: Color = card[1]
		t.set_type_variation(name, &"Button")
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var box := _flat(colour.lightened(0.08) if state in [&"hover", &"hover_pressed"] else colour, ThemeTokens.RADIUS_CONTROL, ThemeTokens.space(2), ThemeTokens.space(1))
			t.set_stylebox(state, name, box)
		for item in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
			t.set_color(item, name, _c(&"text.primary"))
		t.set_color(&"font_disabled_color", name, _c(&"text.secondary"))
		t.set_font(&"font", name, regular)
	for type in [&"CheckBox", &"CheckButton"]:
		_button(t, type, Color(0, 0, 0, 0), _c(&"surface.2"), _c(&"surface.3"), _c(&"text.primary"), regular, focus)
		t.set_constant(&"h_separation", type, ThemeTokens.space(2))

	# Inputs (§8.5).
	var input := _flat(_c(&"surface.3"), ThemeTokens.RADIUS_CONTROL, ThemeTokens.space(3), ThemeTokens.space(2), _c(&"line"))
	t.set_stylebox(&"normal", &"LineEdit", input)
	t.set_stylebox(&"focus", &"LineEdit", focus)
	t.set_stylebox(&"read_only", &"LineEdit", _flat(_c(&"surface.2"), ThemeTokens.RADIUS_CONTROL, ThemeTokens.space(3), ThemeTokens.space(2)))
	t.set_font(&"font", &"LineEdit", regular)
	t.set_color(&"font_color", &"LineEdit", _c(&"text.primary"))
	t.set_color(&"font_placeholder_color", &"LineEdit", _c(&"text.disabled"))
	t.set_color(&"caret_color", &"LineEdit", _c(&"text.primary"))
	t.set_color(&"selection_color", &"LineEdit", Color(_c(&"accent"), 0.35))
	t.set_stylebox(&"slider", &"HSlider", _flat(_c(&"surface.3"), 2, 0, 2))
	t.set_stylebox(&"grabber_area", &"HSlider", _flat(_c(&"accent"), 2, 0, 2))
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", _flat(_c(&"accent").lightened(0.15), 2, 0, 2))

	# Surfaces (§7.4, §8.3).
	var card := _flat(_c(&"surface.1"), ThemeTokens.RADIUS_CARD, ThemeTokens.PANEL_PADDING, ThemeTokens.PANEL_PADDING)
	t.set_stylebox(&"panel", &"PanelContainer", card)
	t.set_stylebox(&"panel", &"Panel", card)
	t.set_type_variation(&"PanelCard", &"PanelContainer")
	t.set_stylebox(&"panel", &"PanelCard", card)
	var sheet := _flat(_c(&"surface.2"), ThemeTokens.RADIUS_CARD, ThemeTokens.PANEL_PADDING, ThemeTokens.PANEL_PADDING)
	sheet.shadow_color = Color(0, 0, 0, 0.35)
	sheet.shadow_size = 12
	t.set_type_variation(&"PanelSheet", &"PanelContainer")
	t.set_stylebox(&"panel", &"PanelSheet", sheet)
	t.set_type_variation(&"PanelInset", &"PanelContainer")
	t.set_stylebox(&"panel", &"PanelInset", _flat(_c(&"surface.0"), ThemeTokens.RADIUS_CONTROL, ThemeTokens.space(2), ThemeTokens.space(2), _c(&"line")))
	t.set_type_variation(&"PanelBackground", &"Panel")
	t.set_stylebox(&"panel", &"PanelBackground", _flat(_c(&"surface.0"), 0, 0, 0))
	t.set_stylebox(&"panel", &"PopupMenu", _flat(_c(&"surface.2"), ThemeTokens.RADIUS_CONTROL, 4, 4, _c(&"line")))
	t.set_stylebox(&"hover", &"PopupMenu", _flat(_c(&"surface.3"), 4, 8, 4))
	t.set_color(&"font_color", &"PopupMenu", _c(&"text.primary"))
	t.set_color(&"font_hover_color", &"PopupMenu", _c(&"text.primary"))
	t.set_color(&"font_disabled_color", &"PopupMenu", _c(&"text.disabled"))
	t.set_font(&"font", &"PopupMenu", regular)
	for type in [&"HSeparator", &"VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = _c(&"line")
		line.thickness = 1
		line.vertical = type == &"VSeparator"
		t.set_stylebox(&"separator", type, line)
		t.set_constant(&"separation", type, ThemeTokens.space(2))
	for type in [&"VScrollBar", &"HScrollBar"]:
		t.set_stylebox(&"scroll", type, _flat(Color(0, 0, 0, 0), 4, 4, 4))
		t.set_stylebox(&"grabber", type, _flat(_c(&"surface.3"), 4, 4, 4))
		t.set_stylebox(&"grabber_highlight", type, _flat(_c(&"line"), 4, 4, 4))
		t.set_stylebox(&"grabber_pressed", type, _flat(_c(&"text.disabled"), 4, 4, 4))

	# Tabs (§8.2): the selected tab is the panel's surface with an accent rule (selection).
	var tab_selected := _flat(_c(&"surface.1"), 0, ThemeTokens.space(4), ThemeTokens.space(2))
	tab_selected.border_width_top = 2
	tab_selected.border_color = _c(&"accent")
	var tab_unselected := _flat(Color(0, 0, 0, 0), 0, ThemeTokens.space(4), ThemeTokens.space(2))
	var tab_hovered := _flat(_c(&"surface.2"), 0, ThemeTokens.space(4), ThemeTokens.space(2))
	for type in [&"TabContainer", &"TabBar"]:
		t.set_stylebox(&"tab_selected", type, tab_selected)
		t.set_stylebox(&"tab_unselected", type, tab_unselected)
		t.set_stylebox(&"tab_hovered", type, tab_hovered)
		t.set_stylebox(&"tab_focus", type, focus)
		t.set_font(&"font", type, medium)
		t.set_color(&"font_selected_color", type, _c(&"text.primary"))
		t.set_color(&"font_unselected_color", type, _c(&"text.secondary"))
		t.set_color(&"font_hovered_color", type, _c(&"text.primary"))
		t.set_color(&"font_disabled_color", type, _c(&"text.disabled"))
	t.set_stylebox(&"panel", &"TabContainer", _flat(_c(&"surface.1"), 0, ThemeTokens.PANEL_PADDING, ThemeTokens.PANEL_PADDING))
	t.set_stylebox(&"tabbar_background", &"TabContainer", StyleBoxEmpty.new())

	# Tables (§8.4): Tree today, DataTable in U2.
	t.set_stylebox(&"panel", &"Tree", _flat(_c(&"surface.1"), ThemeTokens.RADIUS_CONTROL, 4, 4))
	t.set_stylebox(&"focus", &"Tree", focus)
	t.set_stylebox(&"selected", &"Tree", _flat(_c(&"surface.3"), 0, 0, 0))
	t.set_stylebox(&"selected_focus", &"Tree", _flat(_c(&"surface.3"), 0, 0, 0))
	t.set_stylebox(&"title_button_normal", &"Tree", _flat(_c(&"surface.2"), 0, 8, 4))
	t.set_stylebox(&"title_button_hover", &"Tree", _flat(_c(&"surface.3"), 0, 8, 4))
	t.set_stylebox(&"title_button_pressed", &"Tree", _flat(_c(&"surface.3"), 0, 8, 4))
	t.set_font(&"font", &"Tree", regular)
	t.set_font(&"title_button_font", &"Tree", medium)
	t.set_color(&"font_color", &"Tree", _c(&"text.primary"))
	t.set_color(&"font_selected_color", &"Tree", _c(&"text.primary"))
	t.set_color(&"title_button_color", &"Tree", _c(&"text.secondary"))
	t.set_color(&"guide_color", &"Tree", _c(&"line"))
	t.set_constant(&"v_separation", &"Tree", ThemeTokens.space(1))
	t.set_constant(&"h_separation", &"Tree", ThemeTokens.space(2))

	# Spacing (§7.4): related items 8 apart by default; variations for tighter and looser.
	for type in [&"BoxContainer", &"HBoxContainer", &"VBoxContainer"]:
		t.set_constant(&"separation", type, ThemeTokens.ITEM_GAP)
	for axis in [&"HBox", &"VBox"]:
		var base := StringName("%sContainer" % axis)
		for variation in [[&"Tight", 1], [&"Loose", 4], [&"Groups", 5]]:
			var name := StringName("%s%s" % [axis, variation[0]])
			t.set_type_variation(name, base)
			t.set_constant(&"separation", name, ThemeTokens.space(variation[1]))
	for type in [&"GridContainer", &"HFlowContainer", &"VFlowContainer"]:
		t.set_constant(&"h_separation", type, ThemeTokens.ITEM_GAP)
		t.set_constant(&"v_separation", type, ThemeTokens.ITEM_GAP)
	for variation in [[&"GridLoose", 4], [&"GridGroups", 5]]:
		t.set_type_variation(variation[0], &"GridContainer")
		t.set_constant(&"h_separation", variation[0], ThemeTokens.space(variation[1]))
		t.set_constant(&"v_separation", variation[0], ThemeTokens.ITEM_GAP)
	for variation in [[&"MarginPage", 6], [&"MarginPanel", 4]]:
		t.set_type_variation(variation[0], &"MarginContainer")
		for side in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
			t.set_constant(side, variation[0], ThemeTokens.space(variation[1]))

	ThemeTokens.apply_text_scale(t, text_scale)
	return t

static func _font(path: String, features: Dictionary = {}) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	font.opentype_features = features
	var fallback := SystemFont.new()
	fallback.font_names = ThemeTokens.FALLBACK_SYSTEM_FONTS
	font.fallbacks = [fallback]
	return font

static func _label(t: Theme, type: StringName, base: StringName, font: Font, role: StringName, colour: Color) -> void:
	if base != &"":
		t.set_type_variation(type, base)
	t.set_font(&"font", type, font)
	t.set_color(&"font_color", type, colour)
	var spec: Dictionary = ThemeTokens.TYPE[role]
	# Inter's ascent plus descent is about 1.21 em; the rest of the role's line is spacing.
	t.set_constant(&"line_spacing", type, maxi(0, int(spec["line"]) - roundi(int(spec["size"]) * 1.21)))

static func _button(t: Theme, type: StringName, normal: Color, hover: Color, pressed: Color, text: Color, font: Font, focus: StyleBox) -> void:
	var h := ThemeTokens.space(3)
	var v := ThemeTokens.space(2)
	t.set_stylebox(&"normal", type, _flat(normal, ThemeTokens.RADIUS_CONTROL, h, v))
	t.set_stylebox(&"hover", type, _flat(hover, ThemeTokens.RADIUS_CONTROL, h, v))
	t.set_stylebox(&"pressed", type, _flat(pressed, ThemeTokens.RADIUS_CONTROL, h, v))
	t.set_stylebox(&"hover_pressed", type, _flat(pressed, ThemeTokens.RADIUS_CONTROL, h, v))
	t.set_stylebox(&"disabled", type, _flat(Color(_c(&"surface.2"), normal.a), ThemeTokens.RADIUS_CONTROL, h, v))
	t.set_stylebox(&"focus", type, focus)
	t.set_font(&"font", type, font)
	for item in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		t.set_color(item, type, text)
	t.set_color(&"font_disabled_color", type, _c(&"text.disabled"))
	t.set_color(&"icon_normal_color", type, text)
	t.set_color(&"icon_disabled_color", type, _c(&"text.disabled"))

static func _flat(colour: Color, radius: int, margin_h: int, margin_v: int, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	box.anti_aliasing = radius > 0
	return box

## §7.6: 2 px `focus` with a 1 px dark outer ring, 2 px out from the control.
static func _focus_ring() -> StyleBoxFlat:
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.set_border_width_all(ThemeTokens.FOCUS_WIDTH)
	ring.border_color = ThemeTokens.color(&"focus")
	ring.set_corner_radius_all(ThemeTokens.RADIUS_CONTROL + ThemeTokens.FOCUS_OFFSET)
	ring.set_expand_margin_all(ThemeTokens.FOCUS_OFFSET)
	ring.shadow_color = ThemeTokens.color(&"surface.0")
	ring.shadow_size = 1
	return ring

static func _c(token: StringName) -> Color:
	return ThemeTokens.color(token)
