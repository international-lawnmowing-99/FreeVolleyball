class_name CareerSaves
extends RefCounted

## Career saves for the game (G1, with P1's world save): each save is the career's `.res`
## (CareerLoop.save_to) plus a small `.json` beside it naming the club, its nation and the
## date, so the load screen can list saves without opening them. Everything lives under
## `user://saves/` (AGENTS.md: saves go to user://).

const DIRECTORY := "user://saves"

## Saves `loop` (managing `club_id`) as `name`. Returns OK or the error.
static func save(loop: CareerLoop, club_id: String, name: String) -> Error:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var error := loop.save_to(_path(name, "res"))
	if error != OK:
		return error
	var club := _club(loop, club_id)
	var meta := {"name": name, "club": club_id, "club_name": club.name if club != null else club_id,
		"nation": club.nation_id if club != null else "", "day": loop.current_day(),
		"date": GameDate.describe(loop.current_day()), "season": loop.season_year,
		"next": next_line(loop, club_id) if club != null else ""}
	var file := FileAccess.open(_path(name, "json"), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(meta))
	return OK

## The next match in a line for the title's Continue tile (U10): "Match day: away at Modena"
## or "Next: Sun 5 Jul, home to Modena" ("" with none).
static func next_line(loop: CareerLoop, club_id: String) -> String:
	var next := OfficeAgenda.next_match(loop, club_id)
	if not next.has("opponent"):
		return ""
	var against := ("home to %s" if next["home"] else "away at %s") % loop._name(str(next["opponent"]))
	if next["waiting"]:
		return "Match day: %s" % against
	return "Next: %s, %s" % [Fmt.date_short(int(next["day"])), against]

## The saves there are, newest first: [{"name", "club", "club_name", "nation", "day", "date",
## "season", "next", "modified"}] ("season" and "next", the next match in a line, since U10;
## "modified" is the save file's time, for the title screen's "2 h ago").
static func list() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var dir := DirAccess.open(DIRECTORY)
	if dir == null:
		return found
	var stamped: Array = []
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var name := file_name.trim_suffix(".json")
		if not FileAccess.file_exists(_path(name, "res")):
			continue
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path(name, "json")))
		if meta is Dictionary:
			stamped.append([FileAccess.get_modified_time(_path(name, "res")), meta])
	stamped.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	for pair in stamped:
		var meta: Dictionary = pair[1]
		meta["modified"] = int(pair[0])
		found.append(meta)
	return found

## Loads the save `name`: {"loop", "club"}, or {} if it can't be read.
static func load_save(name: String) -> Dictionary:
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path(name, "json")))
	var loop := CareerLoop.load_from(_path(name, "res")) if FileAccess.file_exists(_path(name, "res")) else null
	if loop == null:
		return {}
	var club_id: String = str(meta["club"]) if meta is Dictionary else (loop.human_clubs[0] if not loop.human_clubs.is_empty() else "")
	return {"loop": loop, "club": club_id}

static func delete(name: String) -> void:
	for extension in ["res", "json"]:
		if FileAccess.file_exists(_path(name, extension)):
			DirAccess.remove_absolute(_path(name, extension))

## A save name made from a club's name: letters, digits and underscores only.
static func name_for(club_name: String) -> String:
	var cleaned := ""
	for character in club_name:
		cleaned += character if character.is_valid_identifier() or character.is_valid_int() else "_"
	return cleaned.to_lower()

static func _path(name: String, extension: String) -> String:
	return "%s/%s.%s" % [DIRECTORY, name, extension]

static func _club(loop: CareerLoop, club_id: String) -> ClubData:
	for club in loop.world.clubs:
		if club.id == club_id:
			return club
	return null
