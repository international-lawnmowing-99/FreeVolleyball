class_name HeroTile
extends Button

## The title screen's Continue (U10, docs/ui-design.md §6.1): the primary action as a hero
## tile in the club's gradient with the mesh and the one large shadow, an amber edge, the
## club's crest, *Continue* in the display face, the club, season and date, the next event in
## the club's light, the time since last played and an amber play mark. It takes the initial
## focus. Without a save it reads *New career* with the line that describes it.

const HEIGHT := 156

var backdrop: Control
var crest: CrestPlaceholder
var headline: Label
var line_one: Label
var line_two: Label
var since: Label
var play_mark: Panel

static func make(colours: Dictionary, club_name: String, title: String, first: String, second: String,
		when: String, on_press: Callable = Callable()) -> HeroTile:
	var tile := HeroTile.new()
	tile.setup(colours, club_name, title, first, second, when)
	if on_press.is_valid():
		tile.pressed.connect(on_press)
	return tile

func _init() -> void:
	theme_type_variation = &"ButtonHero"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(320, HEIGHT)

func setup(colours: Dictionary, club_name: String, title: String, first: String, second: String, when: String) -> void:
	for child in get_children():
		child.free()
	accessibility_name = title
	accessibility_description = "%s. %s" % [first, second]
	var shape := UiKit.rounded_box(ThemeTokens.RADIUS_CONTROL)
	backdrop = UiKit.backdrop(UiKit.gradient([[0.0, colours["deep"]], [0.7, colours["mid"]], [1.0, colours["mid"].lightened(0.08)]], 100.0),
		shape, {"opacity": ThemeTokens.MESH_OPACITY}, true)
	add_child(backdrop)
	var edge := Panel.new()
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var amber := StyleBoxFlat.new()
	amber.bg_color = ThemeTokens.color(&"accent")
	amber.corner_radius_top_left = ThemeTokens.RADIUS_CONTROL
	amber.corner_radius_bottom_left = ThemeTokens.RADIUS_CONTROL
	edge.add_theme_stylebox_override(&"panel", amber)
	edge.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	edge.offset_right = 10
	add_child(edge)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 36
	row.offset_right = -28
	row.add_theme_constant_override(&"separation", ThemeTokens.space(5))
	add_child(row)
	crest = CrestPlaceholder.make(colours, club_name, 84)
	crest.visible = club_name != ""
	row.add_child(crest)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", ThemeTokens.space(1))
	row.add_child(words)
	headline = UiKit.display_label(title, &"display", 40, 42)
	headline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(headline)
	line_one = UiKit.label(first, &"body")
	line_one.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_one.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(line_one)
	line_two = UiKit.label(second, &"body")
	line_two.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_two.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiKit.paint(line_two, colours["glow"])
	line_two.visible = second != ""
	words.add_child(line_two)
	var mark := VBoxContainer.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mark)
	play_mark = Panel.new()
	play_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_mark.custom_minimum_size = Vector2(60, 60)
	play_mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var disc := StyleBoxFlat.new()
	disc.bg_color = ThemeTokens.color(&"accent")
	disc.set_corner_radius_all(30)
	disc.anti_aliasing = true
	play_mark.add_theme_stylebox_override(&"panel", disc)
	var arrow := TextureRect.new()
	arrow.texture = Icons.icon(&"play")
	arrow.modulate = ThemeTokens.color(&"accent.text")
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arrow.offset_left = 18
	arrow.offset_top = 16
	arrow.offset_right = -14
	arrow.offset_bottom = -16
	play_mark.add_child(arrow)
	mark.add_child(play_mark)
	since = UiKit.label(when, &"caption", &"text.primary", HORIZONTAL_ALIGNMENT_CENTER)
	since.mouse_filter = Control.MOUSE_FILTER_IGNORE
	since.visible = when != ""
	mark.add_child(since)
