class_name UiButton
extends RefCounted

## Buttons (U2, docs/ui-design.md §8.1, states §7.6): Primary, Secondary, Quiet and Danger as
## the theme's type variations, a button disabled with its reason (principle 3: shown on hover
## and focus, and read out as its accessible description) and a loading state.

enum Kind { PRIMARY, SECONDARY, QUIET, DANGER }

const VARIATIONS := {
	Kind.PRIMARY: &"ButtonPrimary", Kind.SECONDARY: &"ButtonSecondary",
	Kind.QUIET: &"ButtonQuiet", Kind.DANGER: &"ButtonDanger",
}

## A button of `kind` labelled `text` (a verb phrase, already translated), calling `on_press`.
static func make(text: String, kind: Kind = Kind.SECONDARY, on_press: Callable = Callable()) -> Button:
	var button := Button.new()
	button.text = text
	set_kind(button, kind)
	if on_press.is_valid():
		button.pressed.connect(on_press)
	return button

static func primary(text: String, on_press: Callable = Callable()) -> Button:
	return make(text, Kind.PRIMARY, on_press)

static func secondary(text: String, on_press: Callable = Callable()) -> Button:
	return make(text, Kind.SECONDARY, on_press)

static func quiet(text: String, on_press: Callable = Callable()) -> Button:
	return make(text, Kind.QUIET, on_press)

static func danger(text: String, on_press: Callable = Callable()) -> Button:
	return make(text, Kind.DANGER, on_press)

static func set_kind(button: Button, kind: Kind) -> void:
	button.theme_type_variation = VARIATIONS[kind]

## An icon-only button: the tooltip and the accessible name say what it does (§8.1).
static func icon_button(icon_name: StringName, name: String, kind: Kind = Kind.QUIET, on_press: Callable = Callable()) -> Button:
	var button := make("", kind, on_press)
	button.icon = Icons.icon(icon_name)
	button.tooltip_text = name
	button.accessibility_name = name
	return button

## Disables `button` because of `reason` (the sim's own words), or enables it again for "".
## The label stays; the reason replaces the tooltip while disabled and is the accessible
## description, and the button stays focusable so a keyboard or controller can reach it.
static func disable_with_reason(button: Button, reason: String) -> void:
	if not button.has_meta(&"base_tooltip"):
		button.set_meta(&"base_tooltip", button.tooltip_text)
	button.disabled = reason != ""
	button.tooltip_text = reason if reason != "" else str(button.get_meta(&"base_tooltip"))
	button.accessibility_description = reason
	button.focus_mode = Control.FOCUS_ALL
	button.set_meta(&"disabled_reason", reason)

## Why `button` is disabled ("" when it isn't, or when no reason was given).
static func disabled_reason(button: Button) -> String:
	return str(button.get_meta(&"disabled_reason", "")) if button.disabled else ""

## The loading state (§7.6): disabled, its label followed by an ellipsis, until set back.
static func set_loading(button: Button, loading: bool) -> void:
	if loading == button.has_meta(&"loading_text"):
		return
	if loading:
		button.set_meta(&"loading_text", button.text)
		button.text += "…"
		button.disabled = true
	else:
		button.text = str(button.get_meta(&"loading_text"))
		button.remove_meta(&"loading_text")
		button.disabled = UiButton.disabled_reason(button) != ""

static func is_loading(button: Button) -> bool:
	return button.has_meta(&"loading_text")

## States a static view can't reach by input (§7.6), for the gallery and tests: "hover",
## "pressed" and "focused" draw the button as it looks in that state; "" draws it as usual.
const PREVIEW_STATES: Array[StringName] = [&"hover", &"pressed", &"focused"]

static func preview_state(button: Button, state: StringName) -> void:
	button.remove_theme_stylebox_override(&"normal")
	button.remove_theme_color_override(&"font_color")
	if state == &"":
		return
	if state == &"focused":
		var ring := button.get_theme_stylebox(&"normal").duplicate() as StyleBoxFlat
		var focus := button.get_theme_stylebox(&"focus") as StyleBoxFlat
		if ring != null and focus != null:
			ring.set_border_width_all(focus.border_width_left)
			ring.border_color = focus.border_color
			button.add_theme_stylebox_override(&"normal", ring)
		return
	button.add_theme_stylebox_override(&"normal", button.get_theme_stylebox(state))
	button.add_theme_color_override(&"font_color", button.get_theme_color(&"font_%s_color" % state))
