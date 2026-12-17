class_name ThemeBuilder
extends RefCounted

## Builds the project theme from ThemeTokens (U1, docs/ui-design.md §11.1): base styles for
## the controls the screens use and the type variations of §11.1. U10 (decision 97) adds the
## display roles in Saira (display_font), the slanted primary button, the sunken bars and the
## mode tiles' cut corner. `tools/ui/build_theme.gd`
## saves it as `res://ui/theme/game_theme.tres` (the project's default theme); never edit that
## file by hand.

const PATH := "res://ui/theme/game_theme.tres"

## [theme type, type role, font-size item] for every font size the theme sets: the text size
## setting rescales exactly these (ThemeTokens.apply_text_scale).
static func font_size_roles() -> Array:
	var roles := [
		[&"Label", &"body", &"font_size"], [&"LabelDisplay", &"display", &"font_size"],
		[&"LabelDisplayXL", &"display_xl", &"font_size"], [&"LabelSection", &"section", &"font_size"],
		[&"ButtonPrimary", &"heading", &"font_size"],
		[&"LabelTitle", &"title", &"font_size"], [&"LabelHeading", &"heading", &"font_size"],
		[&"LabelField", &"label", &"font_size"], [&"LabelCaption", &"caption", &"font_size"],
		[&"LabelSecondary", &"body", &"font_size"], [&"LabelNumeric", &"body", &"font_size"],
		[&"TableHeader", &"label", &"font_size"], [&"ButtonCard", &"caption", &"font_size"],
		[&"ButtonCardChosen", &"caption", &"font_size"], [&"ButtonCardOut", &"caption", &"font_size"],
		[&"TooltipLabel", &"caption", &"font_size"], [&"LabelEstimate", &"body", &"font_size"],
		[&"TableHeaderButton", &"label", &"font_size"],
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
	var numeric := _font(ThemeTokens.FONT_REGULAR, {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1})
	t.default_font = regular
	var focus := _focus_ring()

	# Text (§7.3).
	_label(t, &"Label", &"", regular, &"body", _c(&"text.primary"))
	# U10: the display roles in Saira, in capitals (set by UiKit.set_role on the label).
	_label(t, &"LabelDisplayXL", &"Label", display_font(&"display_xl"), &"display_xl", _c(&"text.primary"))
	_label(t, &"LabelDisplay", &"Label", display_font(&"display"), &"display", _c(&"text.primary"))
	_label(t, &"LabelTitle", &"Label", display_font(&"title"), &"title", _c(&"text.primary"))
	_label(t, &"LabelSection", &"Label", display_font(&"section"), &"section", _c(&"text.secondary"))
	_label(t, &"LabelHeading", &"Label", semibold, &"heading", _c(&"text.primary"))
	_label(t, &"LabelField", &"Label", medium, &"label", _c(&"text.secondary"))
	_label(t, &"LabelCaption", &"Label", regular, &"caption", _c(&"text.secondary"))
	_label(t, &"LabelSecondary", &"Label", regular, &"body", _c(&"text.secondary"))
	_label(t, &"LabelNumeric", &"Label", numeric, &"body", _c(&"text.primary"))
	_label(t, &"TableHeader", &"Label", medium, &"label", _c(&"text.secondary"))
	# A scouted value (§9.4): tabular figures in `estimate`.
	_label(t, &"LabelEstimate", &"Label", numeric, &"body", _c(&"estimate"))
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
	# The primary button (§7.4, §8.1): the accent cut on the slant at both ends, square, its label
	# in Saira Bold (Button has no uppercase property, so it stays in sentence case).
	_button(t, &"ButtonPrimary", _c(&"accent"), _c(&"accent").lightened(0.15), _c(&"accent").darkened(0.15), _c(&"accent.text"),
		_display_variation(ThemeTokens.FONT_DISPLAY, 700, 0.0), focus)
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var slanted := t.get_stylebox(state, &"ButtonPrimary") as StyleBoxFlat
		slanted.skew = Vector2(ThemeTokens.SLANT, 0.0)
		slanted.set_corner_radius_all(0)
		slanted.content_margin_left = ThemeTokens.space(5)
		slanted.content_margin_right = ThemeTokens.space(5)
	var slanted_focus := focus.duplicate() as StyleBoxFlat
	slanted_focus.skew = Vector2(ThemeTokens.SLANT, 0.0)
	slanted_focus.set_corner_radius_all(0)
	t.set_stylebox(&"focus", &"ButtonPrimary", slanted_focus)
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
	# Secondary (§8.1): an outline; the plain Button stays the filled default the screens use.
	_button(t, &"ButtonSecondary", Color(0, 0, 0, 0), _c(&"surface.2"), _c(&"surface.3"), _c(&"text.primary"), medium, focus)
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var outline := t.get_stylebox(state, &"ButtonSecondary") as StyleBoxFlat
		outline.set_border_width_all(1)
		outline.border_color = _c(&"text.disabled")
	t.set_type_variation(&"ButtonSecondary", &"Button")
	# Segmented controls (§8.2): a toggle button whose pressed state carries an accent rule.
	_button(t, &"ButtonSegment", _c(&"surface.2"), _c(&"surface.3"), _c(&"surface.3"), _c(&"text.secondary"), medium, focus)
	for state in [&"pressed", &"hover_pressed"]:
		var chosen := t.get_stylebox(state, &"ButtonSegment") as StyleBoxFlat
		chosen.border_width_bottom = 2
		chosen.border_color = _c(&"accent")
	for item in [&"font_pressed_color", &"font_hover_pressed_color", &"font_hover_color"]:
		t.set_color(item, &"ButtonSegment", _c(&"text.primary"))
	t.set_type_variation(&"ButtonSegment", &"Button")
	# The office's navigation rail and bottom navigation (U3, §5.2): quiet until chosen, then an
	# accent rule on the leading edge with the label and icon in the primary text colour.
	_button(t, &"ButtonRail", Color(0, 0, 0, 0), _c(&"surface.2"), _c(&"surface.2"), _c(&"text.secondary"), medium, focus)
	for state in [&"pressed", &"hover_pressed"]:
		var current := t.get_stylebox(state, &"ButtonRail") as StyleBoxFlat
		current.border_width_left = 3
		current.border_color = _c(&"accent")
	for item in [&"font_pressed_color", &"font_hover_pressed_color", &"font_hover_color"]:
		t.set_color(item, &"ButtonRail", _c(&"text.primary"))
	for item in [&"icon_pressed_color", &"icon_hover_pressed_color"]:
		t.set_color(item, &"ButtonRail", _c(&"accent"))
	t.set_color(&"icon_hover_color", &"ButtonRail", _c(&"text.primary"))
	t.set_type_variation(&"ButtonRail", &"Button")
	# Mode tiles on the title screen (§6.1): a card surface over the art with one corner cut on
	# the slant (a one-step corner is a straight cut); the tile's labels are its children.
	t.set_type_variation(&"ButtonTile", &"Button")
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var fill := _c(&"surface.1")
		if state in [&"hover", &"hover_pressed"]:
			fill = _c(&"surface.2")
		elif state == &"pressed":
			fill = _c(&"surface.3")
		var tile := _flat(Color(fill, 0.86), 0, ThemeTokens.space(5), ThemeTokens.space(4), _c(&"line"))
		tile.corner_radius_top_right = ThemeTokens.CUT_CORNER
		tile.corner_detail = 1
		tile.anti_aliasing = true
		t.set_stylebox(state, &"ButtonTile", tile)
	var tile_focus := focus.duplicate() as StyleBoxFlat
	tile_focus.set_corner_radius_all(0)
	tile_focus.corner_radius_top_right = ThemeTokens.CUT_CORNER + ThemeTokens.FOCUS_OFFSET
	tile_focus.corner_detail = 1
	t.set_stylebox(&"focus", &"ButtonTile", tile_focus)
	# The hero tile (Continue, §6.1): its look is the club's backdrop behind it (UiKit), so the
	# button itself draws nothing but the focus ring.
	t.set_type_variation(&"ButtonHero", &"Button")
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var clear := _flat(Color(1, 1, 1, 0.06) if state in [&"hover", &"hover_pressed"] else Color(0, 0, 0, 0), ThemeTokens.RADIUS_CONTROL, 0, 0)
		t.set_stylebox(state, &"ButtonHero", clear)
	t.set_stylebox(&"focus", &"ButtonHero", focus)
	# Player cards (PlayerCard, §8.11): one surface whatever the legality, which the card says
	# with a badge and a word; chosen is an accent outline (selection), out a dimmer surface.
	for card in [[&"ButtonCard", _c(&"surface.3"), Color(0, 0, 0, 0)], [&"ButtonCardChosen", _c(&"surface.3"), _c(&"accent")],
			[&"ButtonCardOut", _c(&"surface.2"), Color(0, 0, 0, 0)]]:
		var name: StringName = card[0]
		var colour: Color = card[1]
		t.set_type_variation(name, &"Button")
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var box := _flat(colour.lightened(0.08) if state in [&"hover", &"hover_pressed"] else colour, ThemeTokens.RADIUS_CONTROL, ThemeTokens.space(2), ThemeTokens.space(1), card[2])
			if card[2].a > 0.0:
				box.set_border_width_all(2)
			t.set_stylebox(state, name, box)
		t.set_stylebox(&"focus", name, focus)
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
	# The office's bars (U3, §5.2): the card surface, square, edge to edge. U10: the rail and the
	# bottom bar sit on the sunken surface with a line on their inner edge (PanelSunken,
	# PanelSunkenTop), and the inbox pane on the window surface with a line on its left.
	t.set_type_variation(&"PanelBar", &"PanelContainer")
	t.set_stylebox(&"panel", &"PanelBar", _flat(_c(&"surface.1"), 0, ThemeTokens.space(4), ThemeTokens.space(2)))
	for sunken in [[&"PanelSunken", &"border_width_right"], [&"PanelSunkenTop", &"border_width_top"], [&"PanelPane", &"border_width_left"]]:
		var box := _flat(_c(&"surface.0") if sunken[0] == &"PanelPane" else _c(&"surface.sunken"), 0, ThemeTokens.space(4), ThemeTokens.space(3))
		box.border_color = _c(&"line")
		box.set(sunken[1], 1)
		t.set_type_variation(sunken[0], &"PanelContainer")
		t.set_stylebox(&"panel", sunken[0], box)
	# U10: the rows of a short table inside a card (Home's league snippet): no fill, a divider.
	for row in [[&"PanelRow", _c(&"line")], [&"PanelRowHeader", _c(&"line")]]:
		var divided := _flat(Color(0, 0, 0, 0), 0, ThemeTokens.space(2), 1)
		divided.border_width_bottom = 1
		divided.border_color = row[1]
		t.set_type_variation(row[0], &"PanelContainer")
		t.set_stylebox(&"panel", row[0], divided)
	t.set_type_variation(&"PanelBackground", &"Panel")
	t.set_stylebox(&"panel", &"PanelBackground", _flat(_c(&"surface.0"), 0, 0, 0))
	# Overlays (§8.6–8.7): the scrim behind a dialog or sheet, and a toast.
	t.set_type_variation(&"PanelScrim", &"Panel")
	t.set_stylebox(&"panel", &"PanelScrim", _flat(Color(_c(&"surface.0"), 0.72), 0, 0, 0))
	var toast := _flat(_c(&"surface.3"), ThemeTokens.RADIUS_CARD, ThemeTokens.PANEL_PADDING, ThemeTokens.space(3), _c(&"line"))
	toast.shadow_color = Color(0, 0, 0, 0.35)
	toast.shadow_size = 8
	t.set_type_variation(&"PanelToast", &"PanelContainer")
	t.set_stylebox(&"panel", &"PanelToast", toast)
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

	# Trees (the box score and the editors' lists; tables are DataTable, §8.4).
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

	# DataTable (§8.4): header cells, rows with dividers (hovered, selected), the accent edge of
	# the human's club's row and the focused row's ring, in two halves (frozen column, the rest).
	_button(t, &"TableHeaderButton", _c(&"surface.2"), _c(&"surface.3"), _c(&"surface.3"), _c(&"text.secondary"), medium, focus)
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var cell := t.get_stylebox(state, &"TableHeaderButton") as StyleBoxFlat
		cell.set_corner_radius_all(0)
		cell.content_margin_left = ThemeTokens.space(2)
		cell.content_margin_right = ThemeTokens.space(2)
	t.set_color(&"font_hover_color", &"TableHeaderButton", _c(&"text.primary"))
	t.set_type_variation(&"TableHeaderButton", &"Button")
	for row in [[&"TableRow", _c(&"surface.1")], [&"TableRowHover", _c(&"surface.2")], [&"TableRowSelected", _c(&"surface.3")]]:
		var box := _flat(row[1], 0, ThemeTokens.space(2), 0)
		box.border_width_bottom = 1
		box.border_color = _c(&"line")
		t.set_type_variation(row[0], &"Panel")
		t.set_stylebox(&"panel", row[0], box)
	t.set_type_variation(&"TableEdge", &"Panel")
	t.set_stylebox(&"panel", &"TableEdge", _flat(_c(&"accent"), 0, 0, 0))
	for half in [[&"TableFocusStart", true], [&"TableFocusEnd", false]]:
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = _c(&"focus")
		ring.border_width_top = ThemeTokens.FOCUS_WIDTH
		ring.border_width_bottom = ThemeTokens.FOCUS_WIDTH
		ring.border_width_left = ThemeTokens.FOCUS_WIDTH if half[1] else 0
		ring.border_width_right = 0 if half[1] else ThemeTokens.FOCUS_WIDTH
		t.set_type_variation(half[0], &"Panel")
		t.set_stylebox(&"panel", half[0], ring)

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
	# U10: a stack with no gaps of its own (the title's column spaces itself), and tiles 16 apart.
	for flush in [&"VBoxFlush", &"HBoxFlush"]:
		t.set_type_variation(flush, &"VBoxContainer" if flush == &"VBoxFlush" else &"HBoxContainer")
		t.set_constant(&"separation", flush, 0)
	t.set_type_variation(&"GridTiles", &"GridContainer")
	t.set_constant(&"h_separation", &"GridTiles", ThemeTokens.space(4))
	t.set_constant(&"v_separation", &"GridTiles", ThemeTokens.space(4))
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

## The FontVariation of a display role (§7.3, U10): Saira at width 75 and the role's weight
## (the italic file for Display XL), its letter spacing, and its line box trimmed to the role's
## line height around the capitals. `size` (default: the role's) and `line` (default: scaled
## from the role's) are for bigger sizes, whose trim and spacing scale with them.
static func display_font(role: StringName, size: int = 0, line: int = 0) -> FontVariation:
	var spec: Dictionary = ThemeTokens.TYPE[role]
	var at := size if size > 0 else int(spec["size"])
	var tall := line if line > 0 else roundi(at * float(spec["line"]) / float(spec["size"]))
	return saira(int(spec["weight"]), at, tall, float(spec.get("tracking", 0.0)) * at, bool(spec.get("italic", false)))

## Saira at width 75, `weight`, trimmed to `line` at `size`, with `tracking` px between letters
## (the wordmark's *Free* is spaced wider than any role). Cached, so labels share one.
static func saira(weight: int, size: int, line: int, tracking: float = 0.0, italic: bool = false) -> FontVariation:
	var key := "%d/%d/%d/%d/%s" % [weight, size, line, roundi(tracking), italic]
	if _display_cache.has(key):
		return _display_cache[key]
	var font := _display_variation(ThemeTokens.FONT_DISPLAY_ITALIC if italic else ThemeTokens.FONT_DISPLAY, weight, tracking)
	var trim := ThemeTokens.display_trim(size, line)
	font.spacing_top = trim.x
	font.spacing_bottom = trim.y
	_display_cache[key] = font
	return font

static var _display_cache := {}

static func _display_variation(path: String, weight: int, tracking: float) -> FontVariation:
	var tags := TextServerManager.get_primary_interface()
	var font := _font(path)
	font.variation_opentype = {tags.name_to_tag("wght"): float(weight), tags.name_to_tag("wdth"): ThemeTokens.DISPLAY_WIDTH}
	font.spacing_glyph = roundi(tracking)
	return font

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
	# Inter's ascent plus descent is about 1.21 em; the rest of the role's line is spacing. The
	# display roles' fonts are already trimmed to their line (display_font).
	var spacing := 0 if ThemeTokens.is_display_role(role) else int(spec["line"]) - roundi(int(spec["size"]) * 1.21)
	t.set_constant(&"line_spacing", type, maxi(0, spacing))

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
