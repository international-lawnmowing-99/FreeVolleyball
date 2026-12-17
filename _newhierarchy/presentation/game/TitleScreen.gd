class_name TitleScreen
extends Control

## The title screen (U10, docs/ui-design.md §6.1, decision 97's style frame): start or resume in
## one press. The art fills the right (lit by the last save's club: its glow and two beams of
## arena light in front of the net's mesh; the key art's athletes come with U11's key-art
## camera, so until then the art is light and mesh only, never a person), the wordmark top left
## with its line, *Continue* as the hero tile (or *New career* on first launch), the other modes
## as tiles cut on the slant, *Load career*, *Settings* and *Quit* as quiet buttons, and the
## controller prompts and the version along the bottom. The light drifts slowly (ambient
## motion), still under reduced motion and while the window is out of focus.

signal continue_requested(save_name: String)
signal new_career_requested
signal one_off_requested
signal tournament_requested
signal head_to_head_requested
signal load_requested
signal settings_requested
signal quit_requested

## The column's width and the screen's margins at 1920×1080, in base px.
const COLUMN_WIDTH := 660
const MARGIN := 120
const TOP := 112

var latest: Dictionary = {}
var colours: Dictionary = {}
var hero: HeroTile
var tiles: Array[ModeTile] = []
var quiet: Array[Button] = []
var wordmark: Wordmark
var light: IdentityLayer
var _column: VBoxContainer
var _page: VBoxContainer
var _top: Control
var _left: Control
var _right: Control
var _bottom: Control
var _grid: GridContainer
var _tagline: Label
var _numeral: Label
var _scale := 1.0

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Builds the screen for the saves there are (`saves`, newest first, as CareerSaves.list).
func build(saves: Array) -> void:
	latest = saves[0] if not saves.is_empty() else {}
	colours = UiKit.club_colours()
	_build_art()
	# The page fills the screen; its margins are spacers, so its minimum size (which the game's
	# frame scrolls to on a short window) includes them.
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.theme_type_variation = &"VBoxFlush"
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	_top = _spacer()
	_page.add_child(_top)
	var across := HBoxContainer.new()
	across.theme_type_variation = &"HBoxFlush"
	across.size_flags_vertical = Control.SIZE_EXPAND_FILL
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(across)
	_left = _spacer()
	across.add_child(_left)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(page)
	_right = _spacer()
	across.add_child(_right)
	_bottom = _spacer()
	_page.add_child(_bottom)
	_column = VBoxContainer.new()
	_column.custom_minimum_size.x = COLUMN_WIDTH
	_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.theme_type_variation = &"VBoxFlush"
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_column)
	wordmark = Wordmark.make()
	_column.add_child(wordmark)
	_column.add_child(_gap(14))
	_tagline = UiKit.label(tr("Run the club. Make the call between rallies."), &"body", &"text.secondary")
	_tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(_tagline)
	_column.add_child(_gap(52))
	if latest.is_empty():
		hero = HeroTile.make(colours, "", tr("New career"), tr("Pick a nation and a club, and build it"), "", "",
			func() -> void: new_career_requested.emit())
	else:
		var save_name := str(latest["name"])
		var first := str(latest["club_name"])
		if latest.has("season"):
			var year := int(latest["season"])
			first += " · %s" % tr("Season %d/%02d") % [year, (year + 1) % 100]
		first += " · %s" % _short_date(latest)
		hero = HeroTile.make(colours, str(latest["club_name"]), tr("Continue"), first, str(latest.get("next", "")),
			since(int(latest.get("modified", 0))), func() -> void: continue_requested.emit(save_name))
	hero.name = "Continue"
	_column.add_child(hero)
	_column.add_child(_gap(20))
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.theme_type_variation = &"GridTiles"
	_column.add_child(_grid)
	var modes := []
	if not latest.is_empty():
		modes.append([&"club", tr("New career"), tr("Pick a nation and a club, and build it"), func() -> void: new_career_requested.emit()])
	modes.append([&"match", tr("One-off match"), tr("Two teams, one match, you on the bench"), func() -> void: one_off_requested.emit()])
	modes.append([&"competitions", tr("Tournament"), tr("Pools and a bracket, a title in an evening"), func() -> void: tournament_requested.emit()])
	modes.append([&"squad", tr("Head-to-head"), tr("Online, against another manager"), func() -> void: head_to_head_requested.emit()])
	for mode in modes:
		var tile := ModeTile.make(mode[0], mode[1], mode[2], colours["glow"], mode[3])
		tile.name = str(mode[1]).replace(" ", "")
		tiles.append(tile)
		_grid.add_child(tile)
	_column.add_child(_gap(26))
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBoxGroups"
	_column.add_child(row)
	var load := UiButton.quiet(tr("Load career"), func() -> void: load_requested.emit())
	UiButton.disable_with_reason(load, "" if not saves.is_empty() else "No saved careers yet")
	quiet.append(load)
	quiet.append(UiButton.quiet(tr("Settings"), func() -> void: settings_requested.emit()))
	quiet.append(UiButton.quiet(tr("Quit"), func() -> void: quit_requested.emit()))
	for button in quiet:
		row.add_child(button)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(spacer)
	page.add_child(_prompts())
	resized.connect(_fit)
	_fit()

## The art: the club's light from the right over the sunken surface, the net's mesh as a band
## with its tape, two beams from above, the glow where the athletes will stand (U11), the
## date's numeral in outline, and the dark from the left that keeps the column legible.
func _build_art() -> void:
	var art := Control.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.clip_contents = true
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(art)
	var sunken := ThemeTokens.color(&"surface.sunken")
	var base := ColorRect.new()
	base.color = sunken
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.add_child(base)
	var wash := TextureRect.new()
	var wash_texture := UiKit.gradient([[0.0, colours["mid"].darkened(0.35)], [0.4, colours["deep"].darkened(0.2)], [0.78, sunken]])
	wash_texture.fill = GradientTexture2D.FILL_RADIAL
	wash_texture.fill_from = Vector2(0.72, 0.42)
	wash_texture.fill_to = Vector2(1.19, 0.42)
	wash.texture = wash_texture
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.add_child(wash)
	light = UiKit.mesh_layer({"opacity": 0.07, "band": Vector2(0.315, 0.593), "tape": 0.55,
		"fade": Vector4(0.33, 0.55, 0.92, 1.06), "glow_colour": Color(colours["glow"], 0.3),
		"glow_centre": Vector2(0.745, 0.435), "glow_radius": 0.13, "beam_opacity": ThemeTokens.BEAM_OPACITY * 1.4,
		"beams": Vector4(0.55, 18.0, 0.76, -14.0)})
	light.name = "Light"
	light.ambient = true
	art.add_child(light)
	if not latest.is_empty():
		var day_of_month := int(GameDate.to_ymd(int(latest["day"]))["day"]) if latest.has("day") else 0
		_numeral = UiKit.outline_numeral(str(day_of_month) if day_of_month > 0 else "", 420, Color(colours["glow"], 0.12))
		_numeral.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_numeral.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_numeral.offset_right = 40
		_numeral.offset_top = 40
		_numeral.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.add_child(_numeral)
	var left := TextureRect.new()
	left.texture = UiKit.gradient([[0.0, sunken], [0.3, Color(sunken, 0.92)], [0.52, Color(sunken, 0.0)]], 90.0)
	var bottom := TextureRect.new()
	bottom.texture = UiKit.gradient([[0.76, Color(sunken, 0.0)], [1.0, sunken]], 180.0)
	for veil in [left, bottom]:
		veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		veil.stretch_mode = TextureRect.STRETCH_SCALE
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.add_child(veil)

## The controller prompts (§4.4; the glyphs follow the last device with U5) and the version.
func _prompts() -> Control:
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBoxGroups"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for prompt in [["A", &"positive", tr("Select")], ["Y", &"accent", tr("Settings")]]:
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var glyph := UiKit.styled_panel(_disc(ThemeTokens.color(prompt[1])))
		glyph.custom_minimum_size = Vector2(28, 28)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var letter := UiKit.label(prompt[0], &"label", &"", HORIZONTAL_ALIGNMENT_CENTER)
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UiKit.paint(letter, ThemeTokens.color(&"surface.sunken"))
		glyph.add_child(letter)
		pair.add_child(glyph)
		pair.add_child(UiKit.label(prompt[1 + 1], &"body", &"text.secondary"))
		row.add_child(pair)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	row.add_child(UiKit.label(version if version != "" else tr("Development build"), &"body", &"text.secondary"))
	return row

static func _disc(colour: Color) -> StyleBoxFlat:
	var disc := StyleBoxFlat.new()
	disc.bg_color = colour
	disc.set_corner_radius_all(14)
	disc.anti_aliasing = true
	return disc

func _spacer() -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap

func _gap(height: int) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.set_meta(&"gap", height)
	return gap

## Fits the column to the window: the frames' 1920×1080 spacing, tightened on shorter windows
## (a Deck's 800) and narrowed to the window on Compact and Medium.
func _fit() -> void:
	if size.x <= 0.0:
		return
	var tight := clampf(size.y / 1080.0, 0.6, 1.0)
	var narrow := size.x < MARGIN * 2 + COLUMN_WIDTH + 40
	var side := ThemeTokens.space(5) if narrow else MARGIN
	_left.custom_minimum_size.x = side
	_right.custom_minimum_size.x = side
	_top.custom_minimum_size.y = roundi(TOP * tight * tight)
	_bottom.custom_minimum_size.y = roundi(44 * tight)
	_column.custom_minimum_size.x = minf(COLUMN_WIDTH, size.x - side * 2)
	_grid.columns = 1 if _column.custom_minimum_size.x < 520 else 2
	var scale := clampf(minf(tight, _column.custom_minimum_size.x / COLUMN_WIDTH), 0.55, 1.0)
	if not is_equal_approx(scale, _scale):
		_scale = scale
		wordmark.build(scale, false)
	for child in _column.get_children():
		if child.has_meta(&"gap"):
			(child as Control).custom_minimum_size.y = roundi(int(child.get_meta(&"gap")) * tight * tight)

func _ready() -> void:
	if hero != null:
		hero.grab_focus.call_deferred()

## "Sat 24 Oct" from a save's day (or its long date for an old save).
static func _short_date(save: Dictionary) -> String:
	return Fmt.date_short(int(save["day"])) if save.has("day") else str(save.get("date", ""))

## How long ago a save was written, from its file time ("2 h ago").
static func since(unix_time: int) -> String:
	if unix_time <= 0:
		return ""
	var seconds := int(Time.get_unix_time_from_system()) - unix_time
	if seconds < 120:
		return "Just now"
	if seconds < 3600:
		return "%d min ago" % (seconds / 60)
	if seconds < 86400 * 2:
		return "%d h ago" % (seconds / 3600)
	return "%d days ago" % (seconds / 86400)
