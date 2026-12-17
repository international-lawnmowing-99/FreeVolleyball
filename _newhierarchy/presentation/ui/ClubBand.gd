class_name ClubBand
extends PanelContainer

## The office's top bar as the club's band (U10, docs/ui-design.md §6.3, §7.11): a gradient from
## the club's deep colour to its primary, fading into `surface.0` by two-thirds of the width,
## the mesh over its left half and a line of `club.glow` along its foot. In it: the crest, the
## club's name in the Title role at the band's size (38 / 40), its league, position and points;
## on the right the date in the display face with the day's kind under it ("Match day"). A
## screen puts its own controls (the saving mark, the settings menu) in `tools`.

const HEIGHT := 112
const HEIGHT_SMALL := 72

var colours: Dictionary = {}
var backdrop: Control
var crest: CrestPlaceholder
var name_label: Label
var sub_label: Label
var date_label: Label
var kind_label: Label
## Where a screen adds its controls, between the club and the date.
var tools: HBoxContainer
var _foot: TextureRect
var _row: HBoxContainer
var _small := false

func _init() -> void:
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	custom_minimum_size.y = HEIGHT
	clip_contents = true
	var layers := Control.new()
	layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layers)
	backdrop = Control.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layers.add_child(backdrop)
	_foot = TextureRect.new()
	_foot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_foot.stretch_mode = TextureRect.STRETCH_SCALE
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_foot.offset_top = -3
	layers.add_child(_foot)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", ThemeTokens.space(6))
	margin.add_theme_constant_override(&"margin_right", ThemeTokens.space(6))
	margin.add_theme_constant_override(&"margin_top", ThemeTokens.space(2))
	margin.add_theme_constant_override(&"margin_bottom", ThemeTokens.space(2))
	add_child(margin)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", 22)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_row)
	crest = CrestPlaceholder.new()
	_row.add_child(crest)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(words)
	name_label = UiKit.display_label("", &"title", ThemeTokens.TITLE_BAND_SIZE, ThemeTokens.TITLE_BAND_LINE)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_label)
	sub_label = UiKit.label("", &"body")
	sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(sub_label)
	tools = HBoxContainer.new()
	tools.add_theme_constant_override(&"separation", 28)
	tools.alignment = BoxContainer.ALIGNMENT_END
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(tools)
	var when := VBoxContainer.new()
	when.alignment = BoxContainer.ALIGNMENT_CENTER
	when.add_theme_constant_override(&"separation", 0)
	when.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(when)
	date_label = UiKit.display_label("", &"title", 28, 30, HORIZONTAL_ALIGNMENT_RIGHT)
	when.add_child(date_label)
	kind_label = UiKit.label("", &"label", &"", HORIZONTAL_ALIGNMENT_RIGHT)
	when.add_child(kind_label)
	show_club(UiKit.club_colours(), "")

## Lights the band in `club_colours` for the club called `club_name` ("" draws no crest).
func show_club(club_colours: Dictionary, club_name: String) -> void:
	colours = club_colours
	for child in backdrop.get_children():
		child.queue_free()
	var surface := ThemeTokens.color(&"surface.0")
	backdrop.add_child(UiKit.backdrop(UiKit.gradient([[0.0, colours["deep"]], [0.38, colours["mid"]], [0.72, surface]], 100.0), null,
		{"opacity": ThemeTokens.MESH_OPACITY, "fade": Vector4(0.0, 0.0, 0.3, 0.75)}))
	_foot.texture = UiKit.gradient([[0.0, colours["glow"]], [0.7, Color(colours["glow"], 0.0)]], 90.0)
	crest.setup(colours, club_name, 54 if _small else 64)
	crest.visible = club_name != ""
	UiKit.paint(kind_label, colours["glow"])

## Lower, with a smaller crest and name, on Medium and Compact.
func set_small(small: bool) -> void:
	_small = small
	custom_minimum_size.y = HEIGHT_SMALL if small else HEIGHT
	UiKit.set_display_size(name_label, &"title", 26 if small else ThemeTokens.TITLE_BAND_SIZE, 28 if small else ThemeTokens.TITLE_BAND_LINE)
	UiKit.set_display_size(date_label, &"title", 20 if small else 28, 22 if small else 30)
	sub_label.visible = not small
	if crest.visible:
		crest.setup(colours, crest.tooltip_text, 40 if small else 64)
