class_name GameSettings
extends RefCounted

## The game's settings (G0): autosave and how often, the UI scale and text size (U0), the
## height unit (U1), reduced motion and the developer overlay (U4). Kept in
## `user://settings.cfg` (AGENTS.md: everything the game writes goes to user://), apart
## from any career.

const PATH := "user://settings.cfg"
## The autosave intervals offered, in game days (0: at every stop of "continue").
const AUTOSAVE_INTERVALS := {0: "Every stop", 7: "Every week", 30: "Every month"}

## The UI scale and text size steps offered, in per cent (docs/ui-design.md §4.2).
const UI_SCALES := [75, 90, 100, 110, 125, 150, 175, 200]
const TEXT_SIZES := [90, 100, 110, 125, 150]

var autosave: bool = true
## Game days between autosaves (one of AUTOSAVE_INTERVALS' keys).
var autosave_days: int = 7
## U0: the UI scale (a base pixel is this many per cent of a physical one) and the text size,
## in per cent. U0.1: the UI scale's default follows the platform's display scale (§4.2), to
## the nearest step offered; 100 % where the platform reports none.
var ui_scale: int = default_ui_scale(UiLayout.platform_ui_scale())
var text_size: int = 100
## U1: heights in feet and inches instead of centimetres (Fmt).
var imperial_heights: bool = false
## U4: no pulses or slides (docs/ui-design.md §7.9); the match's debug overlay (§3 principle 10).
var reduced_motion: bool = false
var show_debug: bool = false

## The offered step nearest to a display scale factor (clamped to 75–200 %).
static func default_ui_scale(display_scale: float) -> int:
	var wanted := display_scale * 100.0
	var best: int = UI_SCALES[0]
	for step: int in UI_SCALES:
		if absf(step - wanted) < absf(best - wanted):
			best = step
	return best

static func load_or_default(path: String = PATH) -> GameSettings:
	var settings := GameSettings.new()
	var file := ConfigFile.new()
	if file.load(path) == OK:
		settings.autosave = bool(file.get_value("autosave", "on", settings.autosave))
		var days := int(file.get_value("autosave", "days", settings.autosave_days))
		settings.autosave_days = days if AUTOSAVE_INTERVALS.has(days) else settings.autosave_days
		var scale := int(file.get_value("display", "ui_scale", settings.ui_scale))
		settings.ui_scale = scale if UI_SCALES.has(scale) else settings.ui_scale
		var text := int(file.get_value("display", "text_size", settings.text_size))
		settings.text_size = text if TEXT_SIZES.has(text) else settings.text_size
		settings.imperial_heights = str(file.get_value("display", "heights", "cm")) == "ft"
		settings.reduced_motion = bool(file.get_value("display", "reduced_motion", false))
		settings.show_debug = bool(file.get_value("developer", "show_debug", false))
	return settings

func save(path: String = PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value("autosave", "on", autosave)
	file.set_value("autosave", "days", autosave_days)
	file.set_value("display", "ui_scale", ui_scale)
	file.set_value("display", "text_size", text_size)
	file.set_value("display", "heights", "ft" if imperial_heights else "cm")
	file.set_value("display", "reduced_motion", reduced_motion)
	file.set_value("developer", "show_debug", show_debug)
	return file.save(path)

## U0: puts the UI scale on `window` and the text size on the theme (UiLayout); U1: the
## height unit on Fmt; U4: reduced motion and the debug overlay on UiKit.
func apply_display(window: Window) -> void:
	UiLayout.apply_ui_scale(window, ui_scale / 100.0)
	UiLayout.apply_text_scale(text_size / 100.0)
	Fmt.imperial = imperial_heights
	UiKit.reduced_motion = reduced_motion
	UiKit.show_debug = show_debug

## Whether an autosave is due on `day`, the last one having been on `last_day`.
func autosave_due(day: int, last_day: int) -> bool:
	return autosave and day > last_day and day - last_day >= autosave_days

## The autosave's name for a club's career (one per club, overwritten each time).
static func autosave_name(club_name: String) -> String:
	return "%s_autosave" % CareerSaves.name_for(club_name)
