class_name CompetitionsView
extends VBoxContainer

## The competitions screen (G6, first part): every league tier of the human club's nation
## with its table so far, and the history of champions the world has recorded: the
## national teams' competitions (C5) and the club competitions (C4).

var _text: RichTextLabel

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("normal_font_size", 14)
	_text.add_theme_font_size_override("bold_font_size", 15)
	add_child(_text)

func show_career(loop: CareerLoop, nation_id: String) -> void:
	var names := {}
	for club in loop.world.clubs:
		names[club.id] = club.name
	var lines: PackedStringArray = []
	for league in loop.world.leagues_by_nation.get(nation_id, []):
		lines.append("[b]%s[/b]" % league.format.display_name)
		var table := loop.schedule.table(league.id)
		if table.is_empty() or table.all(func(row: Dictionary) -> bool: return int(row["played"]) == 0):
			lines.append("  No matches played yet.")
		for row in table:
			lines.append("  %d. %s  %d played, %d won, %d pts" % [int(row["rank"]), names.get(row["team"], row["team"]),
				int(row["played"]), int(row["wins"]), int(row["match_points"])])
		lines.append("")
	lines.append("[b]Champions[/b]")
	var entries: Array = []
	if loop.world.international_circuit != null:
		entries.append_array(loop.world.international_circuit.history.values())
	if loop.world.club_circuit != null:
		entries.append_array(loop.world.club_circuit.history.values())
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start_day"]) > int(b["start_day"]))
	if entries.is_empty():
		lines.append("  None yet: the first competitions are later in the season.")
	for entry in entries:
		var title := str(entry.get("name", competition_name(str(entry["id"]))))
		lines.append("  %d %s: %s" % [int(entry["year"]), title, names.get(entry["champion"], entry["champion"])])
	_text.text = "\n".join(lines)

## A national-team competition's name from its id (C5).
static func competition_name(id: String) -> String:
	match id:
		"vnl":
			return "Volleyball Nations League"
		"olympics":
			return "Olympic Games"
		"world_championship":
			return "World Championship"
	if id.begins_with("continental_"):
		return "%s Championship" % id.trim_prefix("continental_")
	return id.capitalize()
