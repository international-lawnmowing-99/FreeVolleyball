class_name ModeTile
extends Button

## A game mode's tile on the title screen (U10, docs/ui-design.md §6.1): an icon in the club's
## light, the mode's name in the Title role and a one-line description, on a card surface over
## the art with one corner cut on the slant (the theme's ButtonTile).

const HEIGHT := 112
const ICON := 30

var icon_rect: TextureRect
var name_label: Label
var description: Label

static func make(icon_name: StringName, mode_name: String, line: String, light: Color, on_press: Callable = Callable()) -> ModeTile:
	var tile := ModeTile.new()
	tile.icon_rect.texture = Icons.icon(icon_name)
	tile.icon_rect.modulate = light
	tile.name_label.text = mode_name
	tile.description.text = line
	tile.accessibility_name = mode_name
	tile.accessibility_description = line
	if on_press.is_valid():
		tile.pressed.connect(on_press)
	return tile

func _init() -> void:
	theme_type_variation = &"ButtonTile"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = false
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_top = 18
	row.offset_right = -18
	row.offset_bottom = -12
	row.add_theme_constant_override(&"separation", ThemeTokens.space(4))
	add_child(row)
	icon_rect = TextureRect.new()
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.custom_minimum_size = Vector2(ICON, ICON)
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon_rect)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", ThemeTokens.space(1))
	row.add_child(words)
	name_label = UiKit.display_label("", &"title", 26, 30)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_label)
	description = UiKit.label("", &"body", &"text.secondary")
	description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(description)
	custom_minimum_size = Vector2(240, HEIGHT)
