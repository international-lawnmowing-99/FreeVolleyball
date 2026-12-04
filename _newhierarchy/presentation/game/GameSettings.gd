class_name GameSettings
extends RefCounted

## The game's settings (G0): for now, autosave and how often. Kept in
## `user://settings.cfg` (AGENTS.md: everything the game writes goes to user://), apart
## from any career.

const PATH := "user://settings.cfg"
## The autosave intervals offered, in game days (0: at every stop of "continue").
const AUTOSAVE_INTERVALS := {0: "Every stop", 7: "Every week", 30: "Every month"}

var autosave: bool = true
## Game days between autosaves (one of AUTOSAVE_INTERVALS' keys).
var autosave_days: int = 7

static func load_or_default(path: String = PATH) -> GameSettings:
	var settings := GameSettings.new()
	var file := ConfigFile.new()
	if file.load(path) == OK:
		settings.autosave = bool(file.get_value("autosave", "on", settings.autosave))
		var days := int(file.get_value("autosave", "days", settings.autosave_days))
		settings.autosave_days = days if AUTOSAVE_INTERVALS.has(days) else settings.autosave_days
	return settings

func save(path: String = PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value("autosave", "on", autosave)
	file.set_value("autosave", "days", autosave_days)
	return file.save(path)

## Whether an autosave is due on `day`, the last one having been on `last_day`.
func autosave_due(day: int, last_day: int) -> bool:
	return autosave and day > last_day and day - last_day >= autosave_days

## The autosave's name for a club's career (one per club, overwritten each time).
static func autosave_name(club_name: String) -> String:
	return "%s_autosave" % CareerSaves.name_for(club_name)
