class_name FigureLink
extends Button

## A big number that is a link (U10, docs/ui-design.md §6.3's money line, §7.3): a caption over
## a figure in the display face, the whole a quiet button that goes where the number comes
## from. Its accessible name and tooltip carry the full sentence the figure stands for.

var caption: Label
var figure: Label

static func make(caption_text: String, on_press: Callable) -> FigureLink:
	var link := FigureLink.new()
	link.caption.text = caption_text
	if on_press.is_valid():
		link.pressed.connect(on_press)
	return link

func _init() -> void:
	theme_type_variation = &"ButtonQuiet"
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = ThemeTokens.space(2)
	column.offset_right = -ThemeTokens.space(2)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	caption = UiKit.label("", &"caption")
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(caption)
	figure = UiKit.display_label("", &"title", 24, 28)
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(figure)
	column.minimum_size_changed.connect(func() -> void:
		custom_minimum_size = column.get_combined_minimum_size() + Vector2(ThemeTokens.space(4), ThemeTokens.space(1)))

## Shows `value` as the figure and `sentence` as its full meaning.
func show_figure(value: String, sentence: String, tone: StringName = &"") -> void:
	figure.text = value
	UiKit.set_tone(figure, tone)
	tooltip_text = sentence
	accessibility_name = sentence
