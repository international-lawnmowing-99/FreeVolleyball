class_name UiKit
extends RefCounted

## Small builders the screens use instead of per-node theme overrides (U1, docs/ui-design.md
## §11.1–11.2): a label in a type role (§7.3) and a tone (a colour token, §7.2), a screen's
## background. Only code in presentation/ui/ sets overrides, and only from tokens; the
## components (U2: UiButton, DataTable, StatusBadge, …) live beside it.

## U4: the settings every screen reads (GameSettings.apply_display sets them): no pulses or
## slides (docs/ui-design.md §7.9), and the developer overlay with engine detail (§3, 10).
static var reduced_motion := false
static var show_debug := false

## The theme type variation for each type role ("" is the plain Label: body).
const ROLE_VARIATION := {
	&"display": &"LabelDisplay", &"title": &"LabelTitle", &"heading": &"LabelHeading",
	&"body": &"", &"label": &"LabelField", &"caption": &"LabelCaption", &"numeric": &"LabelNumeric",
}
## The colour each role's variation already has.
const ROLE_TONE := {&"label": &"text.secondary", &"caption": &"text.secondary"}

## A label in `role` (a key of ROLE_VARIATION) and `tone` (a colour token; "" keeps the role's).
static func label(text: String, role: StringName = &"body", tone: StringName = &"",
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new()
	made.text = text
	made.horizontal_alignment = align
	set_role(made, role, tone)
	return made

## Puts `control` (a Label) in `role` and `tone`.
static func set_role(control: Control, role: StringName, tone: StringName = &"") -> void:
	if role == &"body" and tone == &"text.secondary":
		control.theme_type_variation = &"LabelSecondary"
		control.remove_theme_color_override(&"font_color")
		return
	control.theme_type_variation = ROLE_VARIATION.get(role, &"")
	set_tone(control, tone, ROLE_TONE.get(role, &"text.primary"))

## Colours `control`'s text with the token `tone`; "" (or the variation's own `default`)
## removes the override.
static func set_tone(control: Control, tone: StringName, default: StringName = &"text.primary") -> void:
	if tone == &"" or tone == default:
		control.remove_theme_color_override(&"font_color")
	else:
		control.add_theme_color_override(&"font_color", ThemeTokens.color(tone))

## A screen's background: the window surface (`surface.0`), covering its parent.
static func background() -> Panel:
	var panel := Panel.new()
	panel.theme_type_variation = &"PanelBackground"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel
