class_name GameSettings
extends RefCounted

## The game's settings (G0): autosave and how often, the UI scale and text size (U0). Kept in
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
## U0: the UI scale (multiplies the 1280×720 base) and the text size, in per cent. The
## per-platform default of §4.2 (125 % on a Deck, the system's on phones) waits for those builds.
var ui_scale: int = 100
var text_size: int = 100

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
	return settings

func save(path: String = PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value("autosave", "on", autosave)
	file.set_value("autosave", "days", autosave_days)
	file.set_value("display", "ui_scale", ui_scale)
	file.set_value("display", "text_size", text_size)
	return file.save(path)

## U0: puts the UI scale on `window` and keeps the text size for the theme (UiLayout).
func apply_display(window: Window) -> void:
	UiLayout.apply_ui_scale(window, ui_scale / 100.0)
	UiLayout.apply_text_scale(text_size / 100.0)

## Whether an autosave is due on `day`, the last one having been on `last_day`.
func autosave_due(day: int, last_day: int) -> bool:
	return autosave and day > last_day and day - last_day >= autosave_days

## The autosave's name for a club's career (one per club, overwritten each time).
static func autosave_name(club_name: String) -> String:
	return "%s_autosave" % CareerSaves.name_for(club_name)
