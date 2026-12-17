class_name SlantTag
extends PanelContainer

## A short broadcast tag cut on the slant (U12, docs/ui-design.md §7.4's slant of about 15°,
## §8.8, §8.14): "Set point", "Match point", "Kill", "Ace" in a fill colour (a side's colour or
## light), with dark or light text chosen for contrast. A plain flat box with its sides sheared:
## U10's shapes can restyle it here without touching the screens that use it.

## The slant, as StyleBoxFlat.skew's horizontal shear (tan 15° is about 0.27).
const SLANT := 0.27

var label: Label

func _init(text: String = "", fill: Color = Color.WHITE) -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	label = UiKit.label(text, &"label")
	label.uppercase = true
	add_child(label)
	set_fill(fill)

func set_text(text: String) -> void:
	label.text = text
	accessibility_name = text

## Fills the tag with `fill` and picks the text colour that reads on it.
func set_fill(fill: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.skew = Vector2(SLANT, 0.0)
	box.content_margin_left = ThemeTokens.space(3)
	box.content_margin_right = ThemeTokens.space(3)
	box.content_margin_top = ThemeTokens.space(1) / 2.0
	box.content_margin_bottom = ThemeTokens.space(1) / 2.0
	add_theme_stylebox_override(&"panel", box)
	label.add_theme_color_override(&"font_color", ink_for(fill))

## Dark text on a light fill, light text on a dark one.
static func ink_for(fill: Color) -> Color:
	return ThemeTokens.color(&"surface.0") if fill.get_luminance() > 0.45 else ThemeTokens.color(&"text.primary")
