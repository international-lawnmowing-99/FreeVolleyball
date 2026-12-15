class_name UiKit
extends RefCounted

## Small builders the screens use instead of per-node theme overrides (U1, docs/ui-design.md
## §11.1–11.2): a label in a type role (§7.3) and a tone (a colour token, §7.2), a screen's
## background. Only code in presentation/ui/ sets overrides, and only from tokens; U2's
## components (UiButton, DataTable, StatusBadge, …) join this folder.

## The theme type variation for each type role ("" is the plain Label: body).
const ROLE_VARIATION := {
	&"display": &"LabelDisplay", &"title": &"LabelTitle", &"heading": &"LabelHeading",
	&"body": &"", &"label": &"LabelField", &"caption": &"LabelCaption", &"numeric": &"LabelNumeric",
}
## The colour each role's variation already has.
const ROLE_TONE := {&"label": &"text.secondary", &"caption": &"text.secondary"}

## A label in `role` (a key of ROLE_VARIATION) and `tone` (a colour token; "" keeps the role's).
static func label(text: String, role: StringName = &"body", tone: StringName = &"") -> Label:
	var made := Label.new()
	made.text = text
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

## The type role nearest a font size in px (for screens moving off per-node sizes).
static func role_for_size(font_size: int) -> StringName:
	if font_size >= 34:
		return &"display"
	if font_size >= 22:
		return &"title"
	if font_size >= 17:
		return &"heading"
	if font_size >= 14:
		return &"body"
	if font_size >= 13:
		return &"label"
	return &"caption"

## A screen's background: the window surface (`surface.0`), covering its parent.
static func background() -> Panel:
	var panel := Panel.new()
	panel.theme_type_variation = &"PanelBackground"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel
